import Foundation
import Observation
import Speech
import AVFoundation

/// Strictly user-initiated on-device voice dictation controller using Apple `Speech` + `AVFAudio`.
/// Works identically in both Mac App Store (sandboxed with `com.apple.security.device.audio-input`)
/// and Summon Direct builds; never touches the microphone until the user clicks the Mic button.
@MainActor
@Observable
public final class SpeechDictationController {
    public private(set) var isListening: Bool = false
    public private(set) var errorMessage: String? = nil

    @ObservationIgnored nonisolated(unsafe) private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var recognitionTask: SFSpeechRecognitionTask?
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private var isStarting: Bool = false
    @ObservationIgnored private var prefixTextBeforeDictation: String = ""
    @ObservationIgnored private var onTranscriptUpdate: ((String) -> Void)?

    public init() {}

    deinit {
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
    }

    public func toggle(currentText: String, onTranscript: @escaping @MainActor (String) -> Void) {
        if isListening || isStarting {
            stop()
        } else {
            start(existingText: currentText, onTranscript: onTranscript)
        }
    }

    public func stop() {
        startTask?.cancel()
        startTask = nil
        isStarting = false
        isListening = false
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            audioEngine = nil
        }
        onTranscriptUpdate = nil
    }

    private func start(existingText: String, onTranscript: @escaping @MainActor (String) -> Void) {
        guard !isListening, !isStarting else { return }
        isStarting = true
        errorMessage = nil
        prefixTextBeforeDictation = existingText
        onTranscriptUpdate = onTranscript

        startTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let speechAuthorized = await Self.requestSpeechPermission()
            guard !Task.isCancelled, self.isStarting else { return }
            guard speechAuthorized else {
                self.isStarting = false
                self.startTask = nil
                self.errorMessage = "Enable Speech Recognition for Summon in System Settings → Privacy & Security."
                return
            }
            let micAuthorized = await Self.requestMicrophonePermission()
            guard !Task.isCancelled, self.isStarting else { return }
            guard micAuthorized else {
                self.isStarting = false
                self.startTask = nil
                self.errorMessage = "Enable Microphone access for Summon in System Settings → Privacy & Security."
                return
            }
            self.isStarting = false
            self.startTask = nil
            self.beginRecognitionSession()
        }
    }

    private func beginRecognitionSession() {
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable else {
            errorMessage = "Speech recognition is temporarily unavailable on this Mac."
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 && format.channelCount > 0 else {
            errorMessage = "No active microphone input detected."
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
            request?.append(buffer)
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            errorMessage = "Could not start microphone: \(error.localizedDescription)"
            return
        }

        self.audioEngine = engine
        self.recognitionRequest = request
        self.isListening = true

        self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let transcript = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let errMessage = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self, self.isListening else { return }
                if let transcript, !transcript.isEmpty {
                    let prefix = self.prefixTextBeforeDictation
                    let separator = (prefix.isEmpty || prefix.hasSuffix(" ") || prefix.hasSuffix("\n")) ? "" : " "
                    self.onTranscriptUpdate?(prefix + separator + transcript)
                }
                if isFinal {
                    self.stop()
                } else if let errMessage {
                    // Ignore benign cancellation errors when user stops dictation cleanly
                    if self.isListening {
                        self.errorMessage = errMessage
                        self.stop()
                    }
                }
            }
        }
    }

    private static func requestSpeechPermission() async -> Bool {
        let current = SFSpeechRecognizer.authorizationStatus()
        if current == .authorized { return true }
        if current == .denied || current == .restricted { return false }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private static func requestMicrophonePermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }
}
