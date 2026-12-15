#if DEBUG
    import AVFoundation
    import Speech
    import XCTest

    @testable import OpenSkydive

    /// Optional real-time replay. No microphone, live display, legacy speech
    /// fallback, network provider, permission request or model installation.
    final class SpokenPracticeTests: XCTestCase {
        private struct NoPlanner: Planning {
            func next(_ request: Request) async throws -> Step {
                throw DiveError("The spoken command should use the local parser.")
            }
        }

        @MainActor func testSpokenClickStar() async throws {
            try await replayClickStar(holdToTalk: false)
        }

        @MainActor func testReleaseAtEndOfSpokenClickStar() async throws {
            try await replayClickStar(holdToTalk: true)
        }

        @MainActor func testSpokenPoliteRequestUsesExactLabel() async throws {
            try await replayClickStar(holdToTalk: false, phrase: "Could you click the Star button?")
        }

        @MainActor private func replayClickStar(holdToTalk: Bool, phrase: String = "Click Star") async throws {
            guard ProcessInfo.processInfo.environment["TEST_SPEECH"] == "1" else {
                throw XCTSkip("Set TEST_SPEECH=1 to replay synthetic speech locally.")
            }
            guard #available(macOS 26, *), SpeechTranscriber.isAvailable,
                let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
            else { throw XCTSkip("This test requires SpeechAnalyzer with US English support on macOS 26.") }

            guard
                await SpeechTranscriber.installedLocales.contains(where: {
                    $0.identifier(.bcp47) == locale.identifier(.bcp47)
                })
            else { throw XCTSkip("No local US English SpeechTranscriber asset is installed.") }
            guard
                AVSpeechSynthesisVoice.speechVoices().contains(where: {
                    $0.name == "Samantha" && $0.language == "en-US"
                })
            else { throw XCTSkip("The local Samantha voice is unavailable.") }

            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).aiff")
            defer { try? FileManager.default.removeItem(at: url) }
            let say = Process()
            say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
            say.arguments = ["-v", "Samantha", "-r", "165", "-o", url.path, phrase]
            try say.run()
            say.waitUntilExit()
            guard say.terminationStatus == 0 else { throw DiveError("Local speech synthesis failed.") }
            let audio = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
            let format = audio.processingFormat
            guard format.channelCount == 1, audio.length > 0 else { throw DiveError("Expected mono speech.") }

            func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
            var deliver: ((SpeechUpdate, TimeInterval) -> Void)?
            guard
                let source = try await StreamingTranscription.make(
                    locale: locale, format: format, report: { deliver?($0, now()) })
            else { throw XCTSkip("No compatible on-device transcriber or PCM converter.") }

            let voice = Voice()
            let board = PracticeBoard()
            var failure: String?
            var phrases = [String]()
            var endOfSpeech: TimeInterval?
            var releasedAt: TimeInterval?
            var holdsFinished = 0
            var committedAt: TimeInterval?
            var changedAt: TimeInterval?
            var action: Task<Void, Error>?
            defer {
                action?.cancel()
                voice.stop()
                deliver = nil
            }
            voice.onError = { failure = $0 }
            voice.onHoldFinished = {
                holdsFinished += 1
                XCTAssertEqual(phrases, [phrase.searchKey], "Hold finished before delivering the command.")
            }
            voice.onPhrase = { [weak voice] words, partial in
                phrases.append(words.searchKey)
                guard !partial, words.searchKey == phrase.searchKey, phrases.count == 1,
                    !holdToTalk || releasedAt != nil
                else {
                    failure = "Unexpected, early or repeated phrase: \(words)"
                    return
                }
                endOfSpeech = voice?.lastVoiceActivity
                committedAt = now()
                action = Task { @MainActor in
                    let trace = LatencyTrace(practice: true)
                    let agent = Agent(
                        desktop: board, planner: NoPlanner(), review: { _, _ in XCTFail("Unexpected Mac review") },
                        recorded: { _ in if board.starred { changedAt = now() } }, timing: trace)
                    let options = Options(pace: .fast, preferExactLabels: true)
                    _ = try await agent.run(goal: words, previous: [], options: options)
                    XCTAssertEqual(trace.finish().exactLabels, 1)
                }
            }
            let append = voice.startReplay(holdToTalk: holdToTalk) { callback in
                deliver = callback
                return source
            }

            // Supply 20 ms blocks at capture speed. Continuous listening gets
            // silence after EOF. Releasing a hold cuts input immediately.
            let frames = AVAudioFrameCount((format.sampleRate * 0.02).rounded())
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
            let started = now()
            let limit = started + Double(audio.length) / format.sampleRate + 5
            var sent = 0
            while now() < limit, failure == nil {
                if let changedAt, now() - changedAt >= 1 { break }
                if releasedAt != nil {
                    try await Task.sleep(for: .milliseconds(20))
                    continue
                }
                if audio.framePosition < audio.length {
                    try audio.read(into: buffer, frameCount: frames)
                    guard buffer.frameLength > 0 else { throw DiveError("Unexpected end of synthetic speech.") }
                } else {
                    buffer.frameLength = frames
                    try XCTUnwrap(buffer.floatChannelData?[0]).update(repeating: 0, count: Int(frames))
                }
                sent += Int(buffer.frameLength)
                let due = started + Double(sent) / format.sampleRate
                if due > now() { try await Task.sleep(for: .seconds(max(0, due - now()))) }
                try append(XCTUnwrap(SpeechBlock(buffer, time: now())))
                if holdToTalk, audio.framePosition == audio.length {
                    releasedAt = now()
                    voice.finishHold()
                }
            }
            try await action?.value
            if let failure { throw DiveError(failure) }
            XCTAssertEqual(phrases, [phrase.searchKey])
            XCTAssertEqual(holdsFinished, holdToTalk ? 1 : 0)
            XCTAssertEqual(board.revision, 1)
            XCTAssertTrue(board.starred)
            let last = try XCTUnwrap(endOfSpeech)
            let commit = try XCTUnwrap(committedAt)
            let change = try XCTUnwrap(changedAt)
            XCTAssertGreaterThanOrEqual(change, commit)
            XCTAssertGreaterThanOrEqual(commit, last)
            if holdToTalk {
                let release = try XCTUnwrap(releasedAt)
                XCTAssertGreaterThanOrEqual(release, last)
                XCTAssertGreaterThanOrEqual(commit, release)
                print(
                    "Synthetic hold Click Star, last voiced PCM to release \(Int((release - last) * 1000)) ms, release to command \(Int((commit - release) * 1000)) ms, release to starred practice state \(Int((change - release) * 1000)) ms."
                )
                return
            }
            print(
                "Synthetic \(phrase), last voiced PCM to command \(Int((commit - last) * 1000)) ms, to starred practice state \(Int((change - last) * 1000)) ms."
            )
        }
    }
#endif
