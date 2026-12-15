import SwiftUI

/// Practice uses the same parser, planner, validation and cancellation logic as
/// the Mac adapter. It has no reference to the real input or capture adapters.
@MainActor
final class PracticeBoard: ObservableObject, Desktop {
    let practice = true
    static let example = "Click Title then type Sunday ideas then click Star"
    @Published var title = "Untitled"
    @Published var selected = false
    @Published var starred = false
    @Published var blue = false
    @Published var highlight: Intent?
    @Published var pointer: CGPoint?
    var revision: UInt64 = 0

    static let size = CGSize(width: 464, height: 134)
    static let targets = [
        Target(id: 1, label: "Title", bounds: CGRect(x: 18, y: 19, width: 290, height: 52), role: .field),
        Target(id: 2, label: "Star", bounds: CGRect(x: 354, y: 16, width: 92, height: 34), role: .button),
        Target(id: 3, label: "Color", bounds: CGRect(x: 354, y: 59, width: 92, height: 34), role: .button),
    ]
    func reset() {
        revision += 1
        title = "Untitled"
        selected = false
        starred = false
        blue = false
        highlight = nil
        pointer = nil
    }
    func click(_ id: Int) {
        revision += 1
        highlight = nil
        pointer = nil
        selected = id == 1
        if id == 2 { starred.toggle() }
        if id == 3 { blue.toggle() }
    }

    func observe(labels: Bool, image: Bool) async throws -> Scene {
        var scene = Scene(
            app: "Practice notepad", bundle: "org.example.notepad", pid: 0,
            bounds: CGRect(origin: .zero, size: Self.size), targets: Self.targets, serial: revision)
        scene.targets += [
            Target(
                id: 4, label: "\(title)\(selected ? " (selected)" : "")",
                bounds: CGRect(x: 18, y: 42, width: 270, height: 30), role: .text),
            Target(
                id: 5, label: starred ? "Starred" : "Unstarred", bounds: CGRect(x: 18, y: 95, width: 105, height: 23),
                role: .text),
            Target(
                id: 6, label: blue ? "Blue" : "Peach", bounds: CGRect(x: 145, y: 95, width: 80, height: 23), role: .text
            ),
        ]
        if image {
            // Match the screen feed, which excludes our own annotations.
            let renderer = ImageRenderer(content: PracticeCanvas(board: self, showAnnotations: false))
            renderer.scale = 2
            guard let cg = renderer.cgImage else { throw DiveError("Couldn’t render the practice board.") }
            scene.jpeg = try Pixels.jpeg(cg)
        }
        return scene
    }

    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws {
        guard revision == scene.serial else { throw DiveError("The practice note changed. Try again.") }
        if intent.action.marker {
            highlight = intent.action == .clear ? nil : intent
            pointer = nil
            return
        }
        if let focus = intent.focus {
            pointer = focus
            try await sleepMS(pace.motion)
            try Task.checkCancellation()
            guard revision == scene.serial else { throw DiveError("The note changed. Try again.") }
        }
        switch intent.action {
        case .move: break
        case .click, .doubleClick:
            guard let point = intent.focus, let target = Self.targets.first(where: { $0.bounds.contains(point) }) else {
                throw DiveError("Try clicking Title, Star or Color.")
            }
            click(target.id)
        case .type:
            guard selected else { throw DiveError("Click Title before typing on the practice note.") }
            title = String(intent.text.prefix(60))
            selected = false
            revision += 1
        case .key where ["command+a", "cmd+a"].contains(intent.text.lowercased()): click(1)
        default:
            throw DiveError(
                "Practice supports Title, Star, Color, typing and annotations. Switch to Mac for other operations.")
        }
    }
    func close() { pointer = nil }
}

struct PracticeCanvas: View {
    @ObservedObject var board: PracticeBoard
    var showAnnotations = true
    var body: some View {
        let color = board.blue ? Color(red: 0.73, green: 0.85, blue: 1) : Color(red: 1, green: 0.87, blue: 0.72)
        let ink = Color(red: 0.15, green: 0.13, blue: 0.18)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 15).fill(color)
            Button {
                board.click(1)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Title").font(.system(size: 12, weight: .medium))
                    Text(board.title).font(.system(size: 23, weight: .semibold, design: .rounded)).lineLimit(1)
                }.frame(width: 290, height: 52, alignment: .leading).padding(5)
                    .background(.white.opacity(board.selected ? 0.6 : 0), in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
            }.offset(x: 13, y: 14)
            ForEach([2, 3], id: \.self) { id in
                let t = PracticeBoard.targets[id - 1]
                Button {
                    board.click(id)
                } label: {
                    Label(t.label, systemImage: id == 2 ? (board.starred ? "star.fill" : "star") : "paintpalette")
                        .font(.system(size: 13, weight: .semibold)).frame(
                            width: t.bounds.width, height: t.bounds.height
                        )
                        .background(.white.opacity(0.55), in: Capsule())
                }.offset(x: t.bounds.minX, y: t.bounds.minY)
            }
            HStack(spacing: 16) {
                Label(board.starred ? "Starred" : "Unstarred", systemImage: board.starred ? "star.fill" : "star")
                Text(board.blue ? "Blue" : "Peach")
            }.font(.system(size: 12, weight: .medium)).opacity(0.74).offset(x: 19, y: 99)
            if showAnnotations, let h = board.highlight {
                let screen = CGRect(origin: .zero, size: PracticeBoard.size)
                MarkLayer(
                    marks: [Mark(intent: h, screen: screen, color: Theme.mint)],
                    reserved: PracticeBoard.targets.map(\.bounds) + [CGRect(x: 18, y: 95, width: 207, height: 23)]
                ).frame(width: screen.width, height: screen.height)
            }
            if let p = board.pointer {
                Image(systemName: "cursorarrow").font(.system(size: 21, weight: .bold)).foregroundStyle(.indigo)
                    .position(x: p.x + 6, y: p.y + 9).allowsHitTesting(false)
            }
        }.frame(width: PracticeBoard.size.width, height: PracticeBoard.size.height)
            .foregroundStyle(ink).buttonStyle(.plain)
    }
}
