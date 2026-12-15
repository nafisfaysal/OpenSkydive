import CoreGraphics
import Foundation

struct Prediction: Codable {
    let x: Double
    let y: Double
    let passes: Int
    let ms: Int

    func coordinates() throws -> (Int, Int) {
        guard (0..<1).contains(x), (0..<1).contains(y), (1...6).contains(passes), ms >= 0 else {
            throw DiveError("Dexter returned an invalid point.")
        }
        return (Int((x * 1000).rounded()), Int((y * 1000).rounded()))
    }
}

protocol Targeting {
    func predict(_ label: String, on scene: Scene) async throws -> Prediction
}

struct Dexter: Targeting {
    static let shared = Dexter()
    static var installed: Bool { ModelProcess.dexter.installed }
    func shutdown() { ModelProcess.dexter.shutdown() }
    func predict(_ label: String, on scene: Scene) async throws -> Prediction {
        try Task.checkCancellation()
        guard let frame = scene.jpeg else { throw DiveError("Dexter needs a current image.") }
        let cursor = scene.cursor ?? CGPoint(x: scene.bounds.midX, y: scene.bounds.midY)
        let x = min(1, max(0, (cursor.x - scene.bounds.minX) / scene.bounds.width))
        let y = min(1, max(0, (cursor.y - scene.bounds.minY) / scene.bounds.height))

        var payload: [String: Any] = ["target": label, "frame": frame.base64EncodedString(), "cursor": [x, y]]
        if let previous = scene.previous { payload["previous"] = previous.base64EncodedString() }
        let reply = try await ModelProcess.dexter.request(payload)
        guard let decoded = try? JSONDecoder().decode(Prediction.self, from: reply) else {
            throw DiveError("Dexter couldn’t locate a target. Try a more specific label or turn off Dexter.")
        }
        _ = try decoded.coordinates()
        return decoded
    }
}

extension Agent {
    func locate(_ value: Step, direct: Command?, on scene: Scene, using dexter: Targeting) async throws -> Step {
        let first = direct?.name ?? scene.targets.first(where: { $0.id == value.target })?.label
        guard value.action.targeted, let first else { return value }
        progress("Dexter · Locating “\(String(first.prefix(48)))”")
        let p = try await dexter.predict(first, on: scene)
        try Task.checkCancellation()
        var step = value
        step.target = 0
        (step.x, step.y) = try p.coordinates()
        if let destination = direct?.destination {
            let second = try await dexter.predict(destination, on: scene)
            try Task.checkCancellation()
            (step.endX, step.endY) = try second.coordinates()
        }
        step.reason = "Dexter · \(first) · \(p.ms) ms"
        return step
    }
}
