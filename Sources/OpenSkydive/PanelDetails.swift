import SwiftUI

struct ShortcutKey: View {
    private let value: String
    init(_ value: String) { self.value = value }
    var body: some View {
        Text(value).font(Theme.shortcut).foregroundStyle(Theme.dim)
            .padding(.horizontal, 6).frame(height: 21)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line, lineWidth: 0.75))
    }
}

struct ReviewCard: View {
    @ObservedObject var s: Session
    let approval: Approval

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: "checkmark.shield").font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Text("Review before allowing").font(Theme.heading)
                Spacer()
                Text(approval.app).font(Theme.control).foregroundStyle(Theme.dim)
                    .lineLimit(1).truncationMode(.middle).help(approval.app)
            }
            ViewThatFits(in: .vertical) {
                detail
                ScrollView { detail }.frame(height: 132)
            }.frame(maxHeight: 132)
            Divider()
            HStack(spacing: 9) {
                Text("Check the target and effect.").font(Theme.detail).foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Cancel") { s.stop() }.buttonStyle(Pill())
                Button("Allow once") { s.approve(approval.id) }.buttonStyle(Pill(primary: true))
            }
        }
        .padding(15)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 18))
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(approval.intent.summary).font(.system(size: 16, weight: .medium)).textSelection(.enabled)
            if !approval.intent.reason.isEmpty {
                Text(approval.intent.reason).foregroundStyle(Theme.dim).textSelection(.enabled)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}

struct SessionHistory: View {
    @ObservedObject var s: Session

    var body: some View {
        VStack(spacing: 13) {
            if s.activity.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 26)).foregroundStyle(Theme.accent)
                    Text("No activity yet").font(Theme.heading)
                    Text("Your requests, actions and timings will appear here.").foregroundStyle(Theme.dim)
                }.frame(maxWidth: .infinity).padding(.vertical, 30)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 15) {
                        if let timing = s.lastTiming {
                            TimingCard(report: timing, interruption: s.lastInterruption)
                        }
                        ForEach(s.activity.reversed()) { row in
                            HStack(alignment: .firstTextBaseline, spacing: 11) {
                                Image(systemName: row.symbol).foregroundStyle(Theme.accent).frame(width: 20)
                                Text(row.value).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                            }.padding(.horizontal, 5)
                        }
                    }.padding(.vertical, 2)
                }.frame(height: 316)
            }
            HStack {
                Label("Stored for this session", systemImage: "lock").font(Theme.detail).foregroundStyle(Theme.dim)
                Spacer()
                Button("Clear session") {
                    s.resetConversation()
                    s.drawer = .none
                }.buttonStyle(Pill())
            }
        }
    }
}

private struct TimingCard: View {
    let report: LatencyReport
    let interruption: TimeInterval?
    @State private var expanded = false

    private func metric(_ label: String, _ seconds: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(Theme.detail).foregroundStyle(Theme.dim)
            Text(seconds < 1 ? LatencyReport.ms(seconds) : String(format: "%.2f s", seconds))
                .font(.system(size: 19, weight: .medium, design: .rounded)).monospacedDigit()
                .contentTransition(.identity)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(report.practice ? "Latest task · Practice" : "Latest task · Mac", systemImage: "timer")
                    .foregroundStyle(Theme.accent).font(Theme.control)
                Spacer()
                if report.interrupted { Text("Stopped").font(Theme.detail).foregroundStyle(Theme.dim) }
            }
            HStack(alignment: .top, spacing: 12) {
                if let endpoint = report.endpoint { metric("Speech to accept", endpoint) }
                if let dispatch = report.dispatch { metric("Accept to dispatch", dispatch) }
                if report.endpoint == nil, report.reviewTime > 0 { metric("Approval wait", report.reviewTime) }
                metric("Total after accept", report.total)
            }
            Divider()
            DisclosureGroup("Timing details", isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(report.lines.joined(separator: "\n")).monospacedDigit().textSelection(.enabled).lineSpacing(3)
                    if let interruption {
                        Text("Last interruption → cancelled   " + LatencyReport.ms(interruption)).monospacedDigit()
                    }
                    Text("Dispatch starts an action. The app may update later.").foregroundStyle(Theme.dim)
                }.font(Theme.detail).padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading)
            }.font(Theme.control)
        }.padding(15).background(Theme.well, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct Examples: View {
    @ObservedObject var s: Session
    private var suggestions: [(String, String)] {
        if s.practice {
            return [
                ("text.cursor", PracticeBoard.example), ("circle", "Circle Color"),
                ("star", "Click Star"), ("pencil", "Click Title then type \"New idea\""),
            ]
        }
        return [
            ("circle", "Circle File"), ("doc.badge.plus", "Open TextEdit then press command+n"),
            ("magnifyingglass", "Press command+f then type \"budget\""),
            ("display", "Explain what’s on my screen"), ("arrow.down", "Scroll down"),
        ]
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(spacing: 0) {
                ForEach(suggestions.indices, id: \.self) { i in
                    let (symbol, example) = suggestions[i]
                    if i != 0 { Divider().padding(.leading, 32) }
                    Button {
                        s.example(example)
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: symbol).frame(width: 20).foregroundStyle(Theme.accent)
                            Text(example)
                            Spacer()
                            Image(systemName: "arrow.up.left").foregroundStyle(Theme.dim)
                        }.padding(.vertical, 11).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 14).padding(.vertical, 3)
                .background(Theme.well, in: RoundedRectangle(cornerRadius: 16))
            Text("Select an example to edit it. Use “then” to chain steps and quotes for literal text.")
                .font(Theme.detail).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Show or hide")
                    ShortcutKey(s.shortcut.rawValue)
                    Spacer()
                    Text("Microphone")
                    ShortcutKey("⌘D")
                }
                GridRow {
                    Text("Hold to talk")
                    ShortcutKey("⌃⌥V")
                    Spacer()
                    Text("Stop")
                    ShortcutKey("Esc × 2")
                }
            }.font(Theme.control).padding(.horizontal, 7)
        }
    }
}
