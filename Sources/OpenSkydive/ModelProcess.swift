import CoreGraphics
import Foundation

/// Keep the MLX model warm in a private child. Its only interface is one JSON
/// line in / one JSON line out. It has no endpoint and receives no API key.
final class ModelProcess: @unchecked Sendable {
    enum Model: String { case dexter, qwen }
    let kind: Model
    init(_ kind: Model) { self.kind = kind }
    static let dexter = ModelProcess(.dexter)
    static let qwen = ModelProcess(.qwen)
    static var home: URL {
        #if DEBUG
            return URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent(".runtime")
        #else
            let base = Bundle.main.bundleURL.deletingLastPathComponent()
            let sibling = base.appendingPathComponent("OpenSkydive/.runtime")
            return FileManager.default.fileExists(atPath: sibling.path)
                ? sibling : base.deletingLastPathComponent().appendingPathComponent(".runtime")
        #endif
    }
    var bridge: URL {
        #if DEBUG
            return Self.home.deletingLastPathComponent().appendingPathComponent("Resources/\(kind.rawValue)_bridge.py")
        #else
            return Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/\(kind.rawValue)_bridge.py")
        #endif
    }
    var python: URL {
        Self.home.appendingPathComponent(kind == .dexter ? "dexter/server/.venv/bin/python" : "qwen/bin/python")
    }
    var installed: Bool {
        let checkpoint =
            kind == .qwen
            ? "hub/models--mlx-community--Qwen3-4B-Instruct-2507-4bit/snapshots/50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b/model.safetensors"
            : "hub/models--SteelmanLabs--Dexter-1-0.8B/snapshots/145b45ae6225c1623f0da38c93705b7cb0a6a4c6/pretrained_model/model.safetensors"
        return FileManager.default.isExecutableFile(atPath: python.path)
            && FileManager.default.fileExists(atPath: Self.home.appendingPathComponent(checkpoint).path)
            && FileManager.default.fileExists(atPath: bridge.path)
    }
    private let queue = DispatchQueue(label: "org.openskydive.mlx", qos: .userInitiated)
    private let lock = NSLock()
    private var child: Process?
    private var writer: FileHandle?
    private var reader: FileHandle?
    private var requests = ModelRequests()
    private var idle: DispatchWorkItem?

    private func start() throws {
        if child?.isRunning == true { return }
        guard installed else {
            throw DiveError("Run scripts/setup-\(kind.rawValue).command in the source folder first.")
        }
        let process = Process()
        process.executableURL = python
        process.arguments = ["-I", "-u", bridge.path, Self.home.path]
        let allow = ["HOME", "USER", "TMPDIR", "LANG", "LC_ALL"]
        process.environment = ProcessInfo.processInfo.environment.filter { allow.contains($0.key) }
            .merging(["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HF_HOME": Self.home.path]) { _, b in b }
        process.currentDirectoryURL = Self.home
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        writer = input.fileHandleForWriting
        reader = output.fileHandleForReading
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        child = process
    }

    private func terminateLocked() {
        if let child, child.isRunning { child.terminate() }
        child = nil
        writer = nil
        reader = nil
    }
    func shutdown() {
        lock.withLock {
            requests.cancelAll()
            terminateLocked()
        }
    }

    /// The private worker builds its own synthetic input and returns only a status.
    func warm() async throws {
        let reply = try await request(Self.warmCommand)
        guard Self.isReady(reply) else { throw DiveError("The local model did not finish warming up.") }
    }

    static let warmCommand = ["op": "warm"]
    static func isReady(_ reply: Data) -> Bool {
        (try? JSONDecoder().decode([String: Bool].self, from: reply)) == ["ready": true]
    }

    func request(_ payload: [String: Any]) async throws -> Data {
        try Task.checkCancellation()
        let id = lock.withLock { requests.enqueue() }
        defer { lock.withLock { requests.finish(id) } }
        let result: Result<Data, Error> = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.async {
                    continuation.resume(
                        returning: Result {
                            var bytes = try JSONSerialization.data(withJSONObject: payload)
                            bytes.append(10)
                            return try self.exchange(bytes, id: id)
                        })
                }
            }
        } onCancel: {
            self.lock.withLock {
                if self.requests.cancel(id) { self.terminateLocked() }
            }
        }
        try Task.checkCancellation()
        guard lock.withLock({ requests.pending(id) }) else { throw CancellationError() }
        return try result.get()
    }

    private func exchange(_ data: Data, id: UUID) throws -> Data {
        idle?.cancel()
        defer {
            lock.withLock { requests.endExchange(id) }
            // The serial queue is idle here. Expiry must not invalidate a request
            // that has just been enqueued behind this timer.
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.lock.withLock { self.terminateLocked() }
            }
            idle = work
            queue.asyncAfter(deadline: .now() + 180, execute: work)
        }
        let (input, output) = try lock.withLock { () throws -> (FileHandle, FileHandle) in
            try requests.beginExchange(id)
            try start()
            guard let writer, let reader else { throw DiveError("Could not start the local model.") }
            return (writer, reader)
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 150) { [weak self] in
            guard let self else { return }
            self.lock.withLock { if self.requests.active == id { self.terminateLocked() } }
        }
        do {
            try input.write(contentsOf: data)
            var reply = Data()
            while reply.last != 10, reply.count < 32768 {
                let part = output.availableData
                if part.isEmpty {
                    throw DiveError("The local model stopped. Check the installed Python and MLX runtime.")
                }
                reply.append(part)
            }
            return reply
        } catch {
            lock.withLock { terminateLocked() }
            throw error
        }
    }
}

/// All access runs under the worker's lock. Cancellation must only terminate the
/// child for the exchange that owns its pipes, never a later inference request.
struct ModelRequests {
    private var live: Set<UUID> = []
    private(set) var active: UUID?

    mutating func enqueue() -> UUID {
        let id = UUID()
        live.insert(id)
        return id
    }

    func pending(_ id: UUID) -> Bool { live.contains(id) }

    mutating func beginExchange(_ id: UUID) throws {
        guard live.contains(id) else { throw CancellationError() }
        active = id
    }

    mutating func endExchange(_ id: UUID) {
        if active == id { active = nil }
    }

    mutating func finish(_ id: UUID) { live.remove(id) }

    mutating func cancel(_ id: UUID) -> Bool {
        live.remove(id) != nil && active == id
    }

    mutating func cancelAll() {
        live.removeAll()
    }
}
