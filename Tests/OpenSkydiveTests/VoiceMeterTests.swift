import AVFoundation
import Combine
import XCTest

@testable import OpenSkydive

final class VoiceMeterTests: XCTestCase {
    @MainActor func testSilenceRangeAndRollingWindow() async throws {
        let meter = VoiceMeter()
        let silence = [CGFloat](repeating: 0, count: 16)
        XCTAssertEqual(meter.samples, silence)
        meter.record(1, at: 0)
        XCTAssertEqual(meter.samples, silence)
        meter.start()
        let levels: [Float] = [0, 0.0001, .nan, .infinity, -1, 0.01, 0.1, 2]
        for (index, level) in levels.enumerated() {
            meter.record(level, at: Double(index))
        }
        XCTAssertEqual(meter.samples.count, 16)
        XCTAssertTrue(meter.samples.allSatisfy { $0.isFinite && (0...1).contains($0) })
        XCTAssertTrue(meter.samples.prefix(13).allSatisfy { $0 == 0 })
        XCTAssertGreaterThan(meter.samples[13], 0)
        XCTAssertGreaterThan(meter.samples[14], meter.samples[13])
        XCTAssertEqual(meter.samples.last, 1)
        for t in 8...23 { meter.record(0, at: Double(t)) }
        XCTAssertEqual(meter.samples, silence)
    }

    @MainActor func testThrottlingRetainsShortPeaksAndPublishesOncePerUpdate() async {
        let meter = VoiceMeter()
        meter.start()
        var updates = 0
        let observation = meter.$samples.dropFirst().sink { _ in updates += 1 }
        defer { observation.cancel() }
        meter.record(0.01, at: 0)
        meter.record(0.8, at: 0.01)
        meter.record(0.03, at: 0.049)
        XCTAssertEqual(updates, 1)
        meter.record(0, at: 0.05)
        XCTAssertEqual(updates, 2)
        XCTAssertEqual(meter.samples.last, 1)
        for i in 51..<1000 {
            meter.record(i.isMultiple(of: 137) ? 0.5 : 0.02, at: Double(i) / 1000)
        }
        XCTAssertLessThanOrEqual(updates, 20)
        XCTAssertEqual(meter.samples.count, 16)
    }

    @MainActor func testStopAndRestartForgetPublishedAndPendingPeaks() async {
        let meter = VoiceMeter()
        meter.start()
        meter.record(0.1, at: 1)
        meter.record(1, at: 1.01)
        meter.stop()
        meter.record(1, at: 2)
        XCTAssertTrue(meter.samples.allSatisfy { $0 == 0 })
        meter.start()
        meter.record(0, at: 2.01)
        XCTAssertTrue(meter.samples.allSatisfy { $0 == 0 })
        meter.record(1, at: 2.2)
        XCTAssertEqual(meter.samples.last, 1)
        meter.start()
        XCTAssertTrue(meter.samples.allSatisfy { $0 == 0 })
    }

    #if DEBUG
        @MainActor func testSyntheticReplayRetainsOneLoudWindowWithoutTriggeringSpeech() async throws {
            let voice = Voice()
            let source = MeterReplay()
            voice.onSpeechBegan = { XCTFail("A ten millisecond peak cannot start a turn") }
            let feed = voice.startReplay(holdToTalk: true) { _ in source }
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
            let pcm = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600))
            pcm.frameLength = 1600
            let channel = try XCTUnwrap(pcm.floatChannelData?[0])
            channel.update(repeating: 0, count: 1600)
            (channel + 160).update(repeating: 0.5, count: 160)
            let block = try XCTUnwrap(SpeechBlock(pcm, time: 1))
            try feed(block)
            XCTAssertEqual(voice.meter.samples.last, 1)
            XCTAssertEqual(source.blocks, 1)
            voice.finishHold()
            try feed(block)
            XCTAssertEqual(source.blocks, 1)
            XCTAssertTrue(voice.meter.samples.allSatisfy { $0 == 0 })
            voice.stop()
            try feed(block)
            XCTAssertTrue(voice.meter.samples.allSatisfy { $0 == 0 })
        }
    #endif
}

#if DEBUG
    @MainActor
    private final class MeterReplay: SpeechSource {
        let name = "Synthetic meter"
        private(set) var blocks = 0
        func append(_ block: SpeechBlock) throws { blocks += 1 }
        func finalizeRange() {}
        func clearTurn() {}
        func finish() {}
        func cancel() {}
    }
#endif
