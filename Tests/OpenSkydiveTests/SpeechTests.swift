#if DEBUG
    import AVFoundation
    import XCTest

    @testable import OpenSkydive

    @MainActor
    final class SimulatedSpeech: SpeechSource {
        let name = "Synthetic"
        var finalized = 0
        var turns = 0
        var cancelled = false
        var ended = false
        var report: ((SpeechUpdate, TimeInterval) -> Void)?
        var feed: ((SpeechBlock) throws -> Void)?
        var time: TimeInterval = 10

        func connect(to voice: Voice, hold: Bool = false) {
            feed = voice.startReplay(holdToTalk: hold) { callback in
                self.report = callback
                return self
            }
        }
        func sound(ms: Int, amplitude: Float = 0.1) throws {
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
            let count = ms * 16
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)))
            buffer.frameLength = AVAudioFrameCount(count)
            let samples = try XCTUnwrap(buffer.floatChannelData?[0])
            samples.update(repeating: amplitude, count: count)
            time += Double(ms) / 1000
            let block = try XCTUnwrap(SpeechBlock(buffer, time: time))
            // Re-use the original input immediately, as a tap may do.
            samples.update(repeating: 0, count: count)
            try feed?(block)
        }
        func silence(_ ms: Int) throws { try sound(ms: ms, amplitude: 0) }
        func words(_ text: String, final: Bool) { report?(.words(text, final: final), time) }
        func append(_ block: SpeechBlock) throws {}
        func finalizeRange() { finalized += 1 }
        func clearTurn() { turns += 1 }
        func finish() { ended = true }
        func cancel() { cancelled = true }
    }

    final class SpeechTests: XCTestCase {
        func testRussianNavigationRequiresACompleteCommand() {
            for (phrase, direction) in [
                ("Прокрути вниз.", "down"), ("листай вверх!", "up"),
                ("пролистай влево", "left"), ("прокрути вправо", "right"),
            ] {
                XCTAssertEqual(Command.parse(phrase), Command.parse("scroll " + direction))
                XCTAssertNotNil(Command.parse(phrase))
            }
            for phrase in ["не листай вниз", "листай вниз?", "листай вниз и нажми", "«листай вниз»"] {
                XCTAssertNil(Command.parse(phrase))
            }
            XCTAssertTrue(SpeechBoundary.stops("Стоп!"))
            XCTAssertTrue(SpeechBoundary.stops("Остановись."))
            XCTAssertFalse(SpeechBoundary.stops("Напечатай стоп"))
            XCTAssertFalse(SpeechBoundary.stops("Не остановись"))
        }

        func testPolicyAllowsOnlyCompleteCommandsToUseShortPause() {
            XCTAssertEqual(SpeechBoundary.delay(for: "Click Star"), 0.32)
            XCTAssertEqual(SpeechBoundary.delay(for: "Circle Color then click Star"), 0.48)
            XCTAssertEqual(SpeechBoundary.delay(for: "What do these buttons do?"), 0.65)
            XCTAssertEqual(SpeechBoundary.delay(for: "Type hello then wait"), 0.95)
            XCTAssertNil(SpeechBoundary.delay(for: "Click Star then"))
            XCTAssertNil(SpeechBoundary.delay(for: "Click"))
            XCTAssertNil(SpeechBoundary.delay(for: "Type \"hello"))
            XCTAssertFalse(SpeechBoundary.stops("Type stop now"))
            XCTAssertTrue(SpeechBoundary.stops("Stop, OpenSkydive!"))
        }

        func testRevisionsReplaceDraftAndCannotReplayClearedAudio() {
            var ranges = SpeechRanges()
            XCTAssertEqual(ranges.replace(start: 0, end: 1, text: "Click", final: true)?.0, "Click")
            XCTAssertEqual(ranges.replace(start: 1, end: 2, text: " Star", final: false)?.1, false)
            let next = ranges.replace(start: 1, end: 3, text: " Color", final: true)
            XCTAssertEqual(next?.0, "Click Color")
            XCTAssertEqual(next?.1, true)
            ranges.clear()
            XCTAssertNil(ranges.replace(start: 0, end: 3, text: "Click Color", final: true))
            XCTAssertEqual(ranges.replace(start: 3.2, end: 4, text: "Wait", final: true)?.0, "Wait")
        }

        @MainActor func testAcousticOnsetAndEndWithSyntheticPCM() async throws {
            let voice = Voice()
            let input = SimulatedSpeech()
            input.connect(to: voice)
            var events = [String]()
            voice.onSpeechBegan = { events.append("began") }
            voice.onSpeechEnded = { events.append("ended") }
            try input.sound(ms: 20)
            try input.silence(500)
            XCTAssertTrue(events.isEmpty)
            try input.sound(ms: 40)
            XCTAssertEqual(events, ["began"])
            XCTAssertEqual(try XCTUnwrap(voice.onsetTime), 10.52, accuracy: 0.001)
            try input.silence(120)
            XCTAssertEqual(events, ["began", "ended"])
            XCTAssertEqual(try XCTUnwrap(voice.lastVoiceActivity), 10.56, accuracy: 0.001)
            voice.stop()
        }

        @MainActor func testStillTalkingPreventsCommitAndRevisionsDispatchExactlyOnce() async throws {
            let voice = Voice()
            let input = SimulatedSpeech()
            input.connect(to: voice)
            var values = [String]()
            voice.onPhrase = { value, early in
                XCTAssertFalse(early)
                values.append(value)
            }
            try input.sound(ms: 300)
            input.words("Circle Color then click", final: false)
            try input.sound(ms: 1500)
            XCTAssertEqual(input.finalized, 0)
            XCTAssertTrue(values.isEmpty)
            input.words("Circle Color then click Star", final: false)
            try input.silence(500)
            XCTAssertEqual(input.finalized, 1)
            XCTAssertTrue(values.isEmpty)
            input.words("Circle Color then click Title", final: true)
            try input.silence(150)
            try input.silence(1000)
            XCTAssertEqual(values, ["Circle Color then click Title"])
            XCTAssertEqual(input.turns, 1)
            try input.sound(ms: 200)
            input.words("Click Color", final: true)
            try input.silence(340)
            XCTAssertEqual(values, ["Circle Color then click Title", "Click Color"])
            XCTAssertFalse(input.cancelled)
            voice.stop()
        }

        @MainActor func testNewSpeechBlocksOldFinalUntilCorrection() async throws {
            let voice = Voice()
            let input = SimulatedSpeech()
            input.connect(to: voice)
            var values = [String]()
            voice.onPhrase = { value, _ in values.append(value) }
            try input.sound(ms: 500)
            input.words("Click Star", final: false)
            try input.silence(350)
            try input.sound(ms: 300)
            input.words("Click Star", final: true)
            try input.silence(350)
            XCTAssertTrue(values.isEmpty)
            input.words("Click Color", final: true)
            try input.silence(120)
            XCTAssertEqual(values, ["Click Color"])
            voice.stop()
        }

        @MainActor func testHoldDrainsLastAudioBeforeCommit() async throws {
            let voice = Voice()
            let input = SimulatedSpeech()
            var events = [String]()
            voice.onSpeechEnded = { events.append("end") }
            voice.onPhrase = { value, _ in events.append(value) }
            voice.onHoldFinished = { events.append("finished") }
            input.connect(to: voice, hold: true)
            try input.sound(ms: 600)
            input.words("Click Star", final: true)
            try input.silence(1300)
            XCTAssertEqual(events, ["end"])
            try input.sound(ms: 400)
            voice.finishHold()
            XCTAssertTrue(input.ended)
            XCTAssertEqual(events, ["end", "end"])
            input.words("Click Star then click Color", final: true)
            input.report?(.drained, input.time)
            input.report?(.drained, input.time)
            XCTAssertEqual(events, ["end", "end", "Click Star then click Color", "finished"])
            XCTAssertTrue(input.cancelled)
        }

        @MainActor func testPartialStopImmediatelyDiscardsLateAudioAndCallbacks() async throws {
            let voice = Voice()
            let input = SimulatedSpeech()
            input.connect(to: voice)
            var stops = 0
            voice.onStop = { stops += 1 }
            voice.onPhrase = { _, _ in XCTFail("Cancelled work must never dispatch") }
            input.words("Stop now", final: false)
            input.words("Click Star", final: true)
            try input.silence(1700)
            XCTAssertTrue(input.cancelled)
            XCTAssertEqual(stops, 1)
        }

        func testLaterFinalizationCanCoverEarlierProvisionalRanges() {
            var ranges = SpeechRanges()
            XCTAssertEqual(ranges.replace(start: 0, end: 1, text: "Click", final: false)?.1, false)
            let result = ranges.replace(start: 1, end: 2, text: " Title", final: true, finalizedThrough: 2)
            XCTAssertEqual(result?.0, "Click Title")
            XCTAssertEqual(result?.1, true)
        }

        @MainActor func testUnconfirmedHoldFailsClosedAndRejectsLateWords() async throws {
            let voice = Voice()
            let input = SimulatedSpeech()
            input.connect(to: voice, hold: true)
            var errors = 0
            voice.onError = { _ in errors += 1 }
            voice.onHoldFinished = { XCTFail("Failure should terminate the session once") }
            voice.onPhrase = { _, _ in XCTFail("Cannot commit partial text") }
            try input.sound(ms: 200)
            input.words("Type Sunday", final: false)
            voice.finishHold()
            input.report?(.drained, input.time)
            input.words("Type Sunday", final: true)
            input.report?(.drained, input.time)
            XCTAssertEqual(errors, 1)
            XCTAssertTrue(input.cancelled)
        }

        @MainActor func testIncompleteChainNeverBecomesAClickOnPause() async throws {
            let voice = Voice()
            let input = SimulatedSpeech()
            input.connect(to: voice)
            var errors = 0
            voice.onError = { _ in errors += 1 }
            voice.onPhrase = { _, _ in XCTFail("An unfinished command must not execute") }
            try input.sound(ms: 600)
            input.words("Click Star then", final: true)
            try input.silence(1500)
            XCTAssertEqual(errors, 0)
            try input.silence(1700)
            XCTAssertEqual(errors, 1)
            XCTAssertTrue(input.cancelled)
        }

        @MainActor func testSupersededRecognizerCannotInterruptCurrentTurn() async throws {
            let voice = Voice()
            let stale = SimulatedSpeech()
            stale.connect(to: voice)
            let active = SimulatedSpeech()
            active.connect(to: voice)
            XCTAssertTrue(stale.cancelled)
            voice.onStop = { XCTFail("Stale stop was delivered") }
            voice.onSpeechBegan = { XCTFail("Stale audio was delivered") }
            voice.onError = { _ in XCTFail("Stale error was delivered") }
            try stale.sound(ms: 200)
            stale.words("Stop", final: false)
            stale.report?(.failed("old"), stale.time)
            XCTAssertFalse(active.cancelled)
            voice.stop()
        }

        @MainActor func testPracticeInterruptionAndVoiceLatencyUseAudioTimestamps() async throws {
            let session = Session()
            session.switchTarget()
            session.warmModels = false
            let input = SimulatedSpeech()
            input.connect(to: session.voice)
            input.time = ProcessInfo.processInfo.systemUptime - 1
            try input.sound(ms: 200)
            input.words("Wait then click Star", final: true)
            try input.silence(500)
            XCTAssertTrue(session.busy)
            try await sleepMS(30)
            input.time = ProcessInfo.processInfo.systemUptime - 0.06
            try input.sound(ms: 60)
            XCTAssertFalse(session.busy)
            XCTAssertTrue(try XCTUnwrap(session.lastTiming).interrupted)
            XCTAssertGreaterThan(try XCTUnwrap(session.lastInterruption), 0.035)
            input.words("Circle Color", final: true)
            try input.silence(350)
            for _ in 0..<120 where session.busy { try await sleepMS(10) }
            let report = try XCTUnwrap(session.lastTiming)
            XCTAssertNotNil(report.voiceToDispatch)
            XCTAssertNotNil(report.performed)
            XCTAssertEqual(session.board.highlight?.start?.label, "Color")
            XCTAssertFalse(session.board.starred)
            session.stop()
        }
    }
#endif
