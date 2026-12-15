import AVFoundation
import Foundation
import Speech

/// Only a non-mutating leading annotation may run on a partial transcript.
/// A correction can never trigger a speculative click or keystroke.
struct SpeechSegment {
    private(set) var preview: String?
    mutating func early(_ value: String) -> String? {
        guard preview == nil, let r = value.range(of: " then ", options: .caseInsensitive) else { return nil }
        let first = String(value[..<r.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
        guard let commands = Command.parse(first), commands.count == 1, commands[0].step.action.marker else {
            return nil
        }
        preview = first
        return first
    }
    func final(_ value: String) -> String {
        if let preview, let r = value.range(of: " then ", options: .caseInsensitive),
            String(value[..<r.lowerBound]).searchKey == preview.searchKey
        {
            return String(value[r.upperBound...]).trimmed
        }
        return value.trimmed
    }
}

@MainActor
final class Voice {
    private var engine: AVAudioEngine?
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var timer: Task<Void, Never>?
    private var generation = UUID()
    private var segment = SpeechSegment()
    private var partial = ""
    var onText: (String) -> Void = { _ in }
    var onPhrase: (String, Bool) -> Void = { _, _ in }
    var onStop: () -> Void = {}
    var onError: (String) -> Void = { _ in }
    var onReady: () -> Void = {}
    var locale = "en-US"

    func start() {
        stop()
        let id = generation
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .audio)
            guard id == generation else { return }
            guard allowed else {
                onError("Enable Microphone for OpenSkydive under Privacy & Security.")
                return
            }
            let speech = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
            guard id == generation else { return }
            guard speech == .authorized else {
                onError("Allow Speech Recognition in Privacy & Security to use voice.")
                return
            }
            beginSegment()
        }
    }

    private func beginSegment() {
        let id = generation
        guard let speech = SFSpeechRecognizer(locale: Locale(identifier: locale)), speech.isAvailable,
            speech.supportsOnDeviceRecognition
        else {
            onError("On-device speech is unavailable for this language. Try another language or type your request.")
            return
        }
        let audio = AVAudioEngine()
        let input = audio.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            onError("Connect a microphone to continue.")
            return
        }
        let buffer = SFSpeechAudioBufferRecognitionRequest()
        buffer.shouldReportPartialResults = true
        buffer.requiresOnDeviceRecognition = true
        buffer.taskHint = .dictation
        buffer.contextualStrings = ["OpenSkydive", "TextEdit", "command", "circle", "double click", "scroll down"]
        recognizer = speech
        request = buffer
        engine = audio
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak buffer] data, _ in buffer?.append(data) }
        recognition = speech.recognitionTask(with: buffer) { [weak self] result, error in
            let transcript = result?.bestTranscription.formattedString
            let final = result?.isFinal ?? false
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                if let transcript, !transcript.trimmed.isEmpty {
                    self.receive(transcript, final: final)
                } else if error != nil || final {
                    self.stop()
                    self.onError("Listening ended. Tap the microphone to start again.")
                }
            }
        }
        do {
            audio.prepare()
            try audio.start()
            onReady()
        } catch {
            stop()
            onError("Couldn’t start the microphone. Check the audio input.")
        }
    }

    private func receive(_ value: String, final: Bool) {
        let text = value.trimmed
        if ["stop", "stop now", "cancel", "stop openskydive"].contains(text.searchKey) {
            stop()
            onStop()
            return
        }
        if text == partial && !final { return }
        partial = text
        onText(text)
        if let early = segment.early(text) { onPhrase(early, true) }
        timer?.cancel()
        let id = generation
        timer = Task {
            if !final { try? await sleepMS(950) }
            guard !Task.isCancelled, id == generation else { return }
            let command = segment.final(text)
            self.stop()
            let nextID = self.generation
            onText("")
            if !command.isEmpty { onPhrase(command, false) }
            // Avoid re-using a recognizer's cumulative transcript for a new turn.
            Task { @MainActor in
                try? await sleepMS(150)
                guard nextID == self.generation else { return }
                self.beginSegment()
            }
        }
    }

    func stop() {
        generation = UUID()
        timer?.cancel()
        timer = nil
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognition?.cancel()
        recognition = nil
        engine = nil
        request = nil
        recognizer = nil
        partial = ""
        segment = SpeechSegment()
    }
}
