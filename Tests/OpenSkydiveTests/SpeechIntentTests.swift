import XCTest

@testable import OpenSkydive

final class SpeechIntentTests: XCTestCase {
    @MainActor private func englishSession(strict: Bool) -> Session {
        // Scope the test values to synchronous initialization. Never write
        // persistent preferences or leave overrides during asynchronous work.
        let defaults = UserDefaults.standard
        let domain = UserDefaults.argumentDomain
        let saved = defaults.volatileDomain(forName: domain)
        var fixture = saved
        fixture["locale"] = "en-US"
        fixture["requireCanopy"] = strict
        defaults.removeVolatileDomain(forName: domain)
        defaults.setVolatileDomain(fixture, forName: domain)
        defer {
            defaults.removeVolatileDomain(forName: domain)
            defaults.setVolatileDomain(saved, forName: domain)
        }
        return Session()
    }

    private func classify(
        _ text: String, locale: String = "en-US", holding: Bool = false, strict: Bool = false, history: Bool = false
    ) -> SpeechIntent {
        SpeechIntent.classify(text, locale: locale, holding: holding, requireCanopy: strict, hasHistory: history)
    }

    func testMentionsChatterAndFragmentsDoNotBecomeRequests() {
        for text in [
            "", "oh, thanks", "okay", "Can you?", "Could you please", "Click", "Canopy", "Canopy,",
            "Canopy is on my Mac", "Canopy's voice", "We should open Notes", "I said click Star",
            "He told Canopy, click Star", "Do not click Star", "“Click Star”", "That's great, thanks!",
        ] {
            XCTAssertEqual(classify(text, history: true), .ignore, text)
        }
    }

    func testEnglishRequestsAndContextualFollowUpsPreserveWording() {
        for text in [
            "Click Star", "Please open Notes", "Double-click File", "Wait then click Color", "Please clear",
            "Can you please mark this note as a favorite?", "Could you change it to red?", "What’s on my screen?",
            "Show me where to star this note", "I want you to draw a clock", "Make it bigger", "Undo that",
            "And now click Color", "Okay, can you put this at the top?", "Type “Canopy, stop”",
        ] {
            XCTAssertEqual(classify(text, locale: "en_GB"), .request(text), text)
        }
        XCTAssertEqual(classify("The other one"), .ignore)
        XCTAssertEqual(classify("The other one", history: true), .request("The other one"))
    }

    func testAddressIsWholeLeadingWordOnlyAndDoesNotCarryToNextRequest() {
        for text in ["Click Star", "Please Canopy, click Star", "CanopyClick Star", "CANOPY", "Canopy's task"] {
            XCTAssertEqual(classify(text, strict: true), .ignore)
        }
        let text = "Type “Canopy, Stop!”"
        XCTAssertEqual(classify("  CANOPY, \(text)  ", strict: true), .request(text))
        XCTAssertEqual(classify("Canopy click Star"), .request("click Star"))
        XCTAssertEqual(classify("Click Star", strict: true, history: true), .ignore)
        XCTAssertEqual(classify("Stop!", strict: true), .stop)
        XCTAssertEqual(classify("Canopy, stop now", strict: true), .stop)
        XCTAssertEqual(classify("Cancel", strict: true), .stop)
    }

    func testHoldAndOtherLanguagesBypassEnglishHeuristics() {
        XCTAssertEqual(classify("Custom request", holding: true, strict: true), .request("Custom request"))
        XCTAssertEqual(classify("Cancel", holding: true, strict: true), .stop)
        XCTAssertEqual(classify("Otwórz Notatki", locale: "pl-PL"), .request("Otwórz Notatki"))
        XCTAssertEqual(classify("Otwórz Notatki", locale: "pl-PL", strict: true), .ignore)
        XCTAssertEqual(classify("Canopy, Otwórz Notatki", locale: "pl-PL", strict: true), .request("Otwórz Notatki"))
    }

    func testAddressedRequestsUseCommandTimingAndProtectDictation() {
        XCTAssertEqual(SpeechBoundary.delay(for: "Canopy, click Star"), 0.32)
        XCTAssertEqual(SpeechBoundary.delay(for: "CANOPY click Star then click Color"), 0.48)
        XCTAssertEqual(SpeechBoundary.delay(for: "Canopy, type “Canopy, stop!”"), 0.95)
        XCTAssertEqual(SpeechBoundary.delay(for: "Canopy, click Title then type Sunday ideas"), 0.95)
        XCTAssertEqual(SpeechBoundary.delay(for: "Canopy, note Sunday ideas"), 0.95)
        XCTAssertEqual(SpeechBoundary.delay(for: "Canopy, what is this?"), 0.65)
        XCTAssertEqual(SpeechBoundary.delay(for: "Canopy"), 0.65)
        XCTAssertEqual(SpeechBoundary.delay(for: "I said Canopy, click Star"), 0.65)
        XCTAssertNil(SpeechBoundary.delay(for: "Canopy, click"))
        XCTAssertNil(SpeechBoundary.delay(for: "Canopy, click Star then"))
        XCTAssertNil(SpeechBoundary.delay(for: "Canopy, type “Sunday"))
    }

    @MainActor func testIgnoredRevisionsNeverEnterHistoryOrReachCloudSetup() async {
        let session = englishSession(strict: false)
        session.switchTarget()
        session.engine = .openAI
        session.warmModels = false
        session.prepareWhileSpeaking = true
        session.voice.onReady()
        defer { session.stop(silent: true) }
        session.voice.onText("Canopy, show me where to star this note")
        XCTAssertEqual(session.transcript, "show me where to star this note")
        let correction = "She said Canopy, show me where to star this note"
        session.voice.onText(correction)
        XCTAssertTrue(session.transcript.isEmpty)
        session.voice.onSpeechEnded()
        session.voice.onPhrase(correction, false)
        XCTAssertEqual(session.drawer, .none)
        XCTAssertTrue(session.prompt.isEmpty)
        XCTAssertTrue(session.activity.isEmpty)
        XCTAssertNil(session.lastTiming)
        XCTAssertFalse(session.busy)
    }

    @MainActor func testStrictListeningInterruptsImmediatelyAndKeepsTypingIndependent() async throws {
        let session = englishSession(strict: true)
        defer { session.stop(silent: true) }
        session.switchTarget()
        session.warmModels = false
        session.voice.onReady()
        session.voice.onText("Click Star")
        XCTAssertTrue(session.transcript.isEmpty)
        session.voice.onPhrase("Click Star", false)
        XCTAssertTrue(session.activity.isEmpty)
        session.voice.onPhrase("Canopy, Wait then click Star", false)
        for _ in 0..<50 where !session.performingStep { try await sleepMS(5) }
        XCTAssertTrue(session.performingStep)
        XCTAssertEqual(session.activity.first?.value, "Wait then click Star")
        session.voice.onSpeechBegan()
        XCTAssertFalse(session.busy)
        XCTAssertFalse(session.performingStep)
        session.voice.onPhrase("I was just talking", false)
        XCTAssertFalse(session.board.starred)
        XCTAssertEqual(session.activity.count, 1)
        session.voice.onText("Canopy, stop")
        XCTAssertFalse(session.listening)
        session.prompt = "Click Color"
        session.submit()
        for _ in 0..<120 where session.busy { try await sleepMS(10) }
        XCTAssertTrue(session.board.blue)
        XCTAssertFalse(session.performingStep)
        XCTAssertFalse(session.board.starred)
    }

    #if DEBUG
        @MainActor func testConversationAndAddressedCommandThroughOneContinuousStream() async throws {
            let session = englishSession(strict: true)
            session.switchTarget()
            session.warmModels = false
            let input = SimulatedSpeech()
            input.connect(to: session.voice)
            defer { session.stop(silent: true) }

            for phrase in ["I told her to click Star", "Click Star", "Canopy, thanks for that"] {
                try input.sound(ms: 200)
                input.words(phrase, final: true)
                try input.silence(700)
                XCTAssertTrue(session.listening)
                XCTAssertFalse(session.busy)
                XCTAssertTrue(session.activity.isEmpty)
            }
            try input.sound(ms: 200)
            input.words("Canopy, click Color", final: false)
            XCTAssertEqual(session.transcript, "click Color")
            input.words("Canopy, click Star", final: true)
            try input.silence(300)
            XCTAssertFalse(session.busy)
            try input.silence(40)
            XCTAssertTrue(session.busy)
            for _ in 0..<120 where session.busy { try await sleepMS(10) }
            XCTAssertEqual(session.board.revision, 2)
            XCTAssertTrue(session.board.starred)
            XCTAssertFalse(session.board.blue)
            XCTAssertEqual(input.turns, 4)
            XCTAssertTrue(session.listening)
            try input.sound(ms: 180)
            input.words("Stop", final: false)
            XCTAssertFalse(session.listening)
            XCTAssertTrue(input.cancelled)
        }
    #endif
}
