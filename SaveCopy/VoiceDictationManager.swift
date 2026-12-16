import AppKit
import AVFoundation
import Foundation
import Observation

enum DictationPhase: Equatable {
    case idle
    case loadingModel
    case listening
    case finalizing
    case error(String)

    var isActive: Bool {
        switch self {
        case .loadingModel, .listening, .finalizing:
            return true
        case .idle, .error:
            return false
        }
    }
}

@MainActor
@Observable
final class VoiceDictationManager {
    let modelManager: TinyASRModelManager
    let engine = TinyASREngine()

    private(set) var phase: DictationPhase = .idle
    private(set) var committedText: String = ""
    private(set) var partialText: String = ""
    private(set) var liveTranscript: String = ""
    private(set) var audioLevel: Float = 0.0
    private(set) var levelHistory: [Float] = Array(repeating: 0.08, count: 24)
    private(set) var recordingDuration: TimeInterval = 0

    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var durationTimer: Timer?
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var sessionGeneration: Int = 0

    init(modelManager: TinyASRModelManager) {
        self.modelManager = modelManager
    }

    var isListening: Bool {
        phase == .listening
    }

    var isRTL: Bool {
        TinyASRModelInfo.isRTL(code: modelManager.selectedLanguageCode)
    }

    func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    func startDictation() async -> Bool {
        guard !phase.isActive else { return false }

        sessionGeneration += 1
        let expectedGen = sessionGeneration

        committedText = ""
        partialText = ""
        liveTranscript = ""
        audioLevel = 0
        levelHistory = Array(repeating: 0.08, count: 24)
        recordingDuration = 0

        guard modelManager.isSelectedModelReady else {
            phase = .error("Selected language model is not downloaded yet.")
            return false
        }

        // Request Microphone permission if needed.
        let micGranted = await requestMicrophonePermission()
        guard expectedGen == sessionGeneration else { return false }
        guard micGranted else {
            phase = .error("Microphone permission is required. Enable it in System Settings → Privacy & Security → Microphone.")
            return false
        }

        phase = .loadingModel

        let modelURL = modelManager.modelFileURL(for: modelManager.selectedModelFile)
        let vadURL = modelManager.vadFileURL
        let paraURL = modelManager.hasParaModel ? modelManager.paraFileURL : nil
        let langCode = modelManager.selectedLanguageCode

        do {
            try await engine.prepareAndStartSession(
                modelURL: modelURL,
                vadURL: vadURL,
                paraURL: paraURL,
                languageCode: langCode
            )
            guard expectedGen == sessionGeneration else {
                engine.cancelSession()
                return false
            }

            try startAudioCapture(generation: expectedGen)
            startedAt = Date()
            startDurationTimer()
            phase = .listening
            return true
        } catch {
            stopAudioCapture()
            engine.cancelSession()
            phase = .error(error.localizedDescription)
            return false
        }
    }

    func finishDictation() async -> String {
        guard phase == .listening || phase == .loadingModel else {
            return liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        stopDurationTimer()
        stopAudioCapture()
        phase = .finalizing

        let finalUpdate = await engine.finishSession()
        committedText = finalUpdate.committedText
        partialText = ""
        liveTranscript = finalUpdate.fullText
        audioLevel = 0
        phase = .idle

        return finalUpdate.fullText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func cancelDictation() {
        sessionGeneration += 1
        stopDurationTimer()
        stopAudioCapture()
        engine.cancelSession()
        committedText = ""
        partialText = ""
        liveTranscript = ""
        audioLevel = 0
        recordingDuration = 0
        phase = .idle
    }

    func clearError() {
        if case .error = phase {
            phase = .idle
        }
    }

    // MARK: - Microphone & Audio Conversion (16 kHz Mono Float32)

    private func requestMicrophonePermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    private func startAudioCapture(generation: Int) throws {
        stopAudioCapture()

        let audioEngine = AVAudioEngine()
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw NSError(
                domain: "SaveCopyAudio",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "No active microphone input device found."]
            )
        }

        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        ) else {
            throw NSError(
                domain: "SaveCopyAudio",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "Unable to create 16 kHz audio format."]
            )
        }

        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw NSError(
                domain: "SaveCopyAudio",
                code: -3,
                userInfo: [NSLocalizedDescriptionKey: "Unable to initialize audio resampler."]
            )
        }

        let ratio = targetFormat.sampleRate / inputFormat.sampleRate
        let asrEngine = self.engine

        inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
            let outputFrameCapacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * ratio)) + 16
            guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outputFrameCapacity) else {
                return
            }

            var provided = false
            var convertError: NSError?
            let status = converter.convert(to: converted, error: &convertError) { _, outStatus in
                if provided {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                provided = true
                outStatus.pointee = .haveData
                return buffer
            }

            guard status != .error,
                  convertError == nil,
                  converted.frameLength > 0,
                  let channelData = converted.floatChannelData?[0] else {
                return
            }

            let count = Int(converted.frameLength)
            let samples = Array(UnsafeBufferPointer(start: channelData, count: count))

            // Compute normalized RMS level for the live waveform indicator.
            var sumSq: Float = 0
            for s in samples {
                sumSq += s * s
            }
            let rms = sqrt(sumSq / Float(max(count, 1)))
            let normalizedLevel = min(1.0, max(0.0, rms * 6.5))

            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == generation, self.phase == .listening else { return }
                let smoothed = self.audioLevel * 0.45 + normalizedLevel * 0.55
                self.audioLevel = smoothed
                self.levelHistory.removeFirst()
                self.levelHistory.append(max(0.08, smoothed))
            }

            asrEngine.pushAudio(samples) { update in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == generation else { return }
                    self.committedText = update.committedText
                    self.partialText = update.partialText
                    self.liveTranscript = update.fullText
                }
            }
        }

        audioEngine.prepare()
        try audioEngine.start()
        self.audioEngine = audioEngine
    }

    private func stopAudioCapture() {
        if let audioEngine {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
            self.audioEngine = nil
        }
    }

    private func startDurationTimer() {
        stopDurationTimer()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let startedAt = self.startedAt else { return }
                self.recordingDuration = Date().timeIntervalSince(startedAt)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        durationTimer = timer
    }

    private func stopDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
    }
}
