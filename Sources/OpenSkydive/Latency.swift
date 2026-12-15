import Foundation

/// One ephemeral, monotonic trace. No text, audio, coordinates or display data.
struct LatencyReport {
    enum Phase: String, CaseIterable {
        case observe, plan, target, review, perform, settle
    }
    let practice: Bool
    let endpoint: TimeInterval?
    var steps = [[Phase: TimeInterval]]()
    var proposal: TimeInterval?
    var dispatch: TimeInterval?
    var performed: TimeInterval?
    var total: TimeInterval = 0
    var interrupted = false
    var reusedPlan = false
    var exactLabels = 0

    var voiceToDispatch: TimeInterval? {
        guard let endpoint, let dispatch else { return nil }
        return endpoint + dispatch
    }
    var reviewTime: TimeInterval { steps.reduce(0) { $0 + ($1[.review] ?? 0) } }

    static func ms(_ seconds: TimeInterval) -> String {
        String(format: "%.1f ms", seconds * 1000)
    }
    var lines: [String] {
        var lines = [String]()
        if let voiceToDispatch { lines.append("Speech end → dispatch   " + Self.ms(voiceToDispatch)) }
        if let endpoint { lines.append("Speech end → accepted   " + Self.ms(endpoint)) }
        if let proposal { lines.append("Accepted → proposal   " + Self.ms(proposal)) }
        if let dispatch { lines.append("Accepted → dispatch   " + Self.ms(dispatch)) }
        if let performed { lines.append("Accepted → action returned   " + Self.ms(performed)) }
        lines.append("Accepted → " + (interrupted ? "stop" : "end") + "   " + Self.ms(total))
        if reviewTime > 0 { lines.append("Includes approval wait   " + Self.ms(reviewTime)) }
        if reusedPlan { lines.append("Reused a local draft") }
        if exactLabels > 0 { lines.append("Exact label matches   \(exactLabels)") }
        for (i, step) in steps.enumerated() {
            let parts = Phase.allCases.compactMap { phase in
                step[phase].map { phase.rawValue + " " + Self.ms($0) }
            }
            lines.append("Step \(i+1)   " + parts.joined(separator: " · "))
        }
        return lines
    }
}

@MainActor
final class LatencyTrace {
    private let now: () -> TimeInterval
    private let accepted: TimeInterval
    private var last: TimeInterval
    private var phase: LatencyReport.Phase?
    private(set) var report: LatencyReport

    init(
        practice: Bool, voiceEnd: TimeInterval? = nil,
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.now = now
        let start = now()
        accepted = start
        last = start
        report = LatencyReport(practice: practice, endpoint: voiceEnd.map { max(0, start - $0) })
    }

    private func tick() {
        let time = now()
        if let phase {
            report.steps[report.steps.count - 1][phase, default: 0] += time - last
        }
        last = time
    }
    func enter(_ next: LatencyReport.Phase) {
        tick()
        if next == .observe { report.steps.append([:]) }
        phase = next
    }
    func matchedLabel() { report.exactLabels += 1 }
    func reused() { report.reusedPlan = true }
    func proposed() {
        if report.proposal == nil { report.proposal = now() - accepted }
    }
    func dispatched() {
        if report.dispatch == nil { report.dispatch = now() - accepted }
    }
    func performed() {
        if report.performed == nil { report.performed = now() - accepted }
    }
    func finish(interrupted: Bool = false) -> LatencyReport {
        tick()
        phase = nil
        report.total = last - accepted
        report.interrupted = interrupted
        return report
    }
}
