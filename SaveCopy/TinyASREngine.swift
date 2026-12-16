import Dispatch
import Foundation

struct ASRWord: Decodable, Sendable {
    let text: String
    let start: Double?
    let end: Double?
    let join: Bool?
}

struct ASRTranscriptUpdate: Sendable {
    let committedText: String
    let partialText: String
    let fullText: String
    let detectedLanguage: String?
}

enum TinyASRError: LocalizedError {
    case modelFileMissing(String)
    case loadFailed(String)
    case sessionCreationFailed

    var errorDescription: String? {
        switch self {
        case .modelFileMissing(let name):
            return "Model file not found: \(name)"
        case .loadFailed(let reason):
            return "Failed to load speech model: \(reason)"
        case .sessionCreationFailed:
            return "Failed to start speech recognition session."
        }
    }
}

private let tinyasrGCDParallelFor: @convention(c) (
    UnsafeMutableRawPointer?,
    Int,
    tinyasr_task?,
    UnsafeMutableRawPointer?
) -> Void = { _, count, task, ctx in
    guard let task, count > 0 else { return }
    nonisolated(unsafe) let taskCtx = ctx
    DispatchQueue.concurrentPerform(iterations: count) { index in
        task(taskCtx, index)
    }
}

private func performanceCoreCount() -> UInt32 {
    var count: Int32 = 0
    var size = MemoryLayout<Int32>.size
    if sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0) == 0, count > 0 {
        return UInt32(count)
    }
    return UInt32(max(1, min(4, ProcessInfo.processInfo.activeProcessorCount)))
}

/// Thread-safe native wrapper around `libtinyasr.a`.
/// All C API calls are serialized on an internal high-QoS dispatch queue.
final class TinyASREngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.arshiakhani.SaveCopy.tinyasr", qos: .userInitiated)

    private var modelsPtr: OpaquePointer?
    private var loadedModelPath: String?
    private var loadedVADPath: String?
    private var loadedParaPath: String?

    private var sessionPtr: OpaquePointer?
    private var committedWords: [ASRWord] = []
    private var partialWords: [ASRWord] = []
    private var currentLanguage: String?

    deinit {
        let s = sessionPtr
        let m = modelsPtr
        sessionPtr = nil
        modelsPtr = nil
        if let s { tinyasr_session_free(s) }
        if let m { tinyasr_free(m) }
    }

    func prepareAndStartSession(
        modelURL: URL,
        vadURL: URL,
        paraURL: URL?,
        languageCode: String
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: TinyASRError.sessionCreationFailed)
                    return
                }
                do {
                    try self.ensureLoadedOnQueue(modelURL: modelURL, vadURL: vadURL, paraURL: paraURL)
                    try self.startSessionOnQueue(languageCode: languageCode)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func pushAudio(_ samples: [Float], onUpdate: @escaping @Sendable (ASRTranscriptUpdate) -> Void) {
        guard !samples.isEmpty else { return }
        queue.async { [weak self] in
            guard let self, let session = self.sessionPtr else { return }
            let jsonPtr = samples.withUnsafeBufferPointer { buf -> UnsafePointer<CChar>? in
                guard let base = buf.baseAddress else { return nil }
                return tinyasr_session_push(session, base, buf.count)
            }
            guard let jsonPtr else { return }
            let jsonString = String(cString: jsonPtr)
            if self.applyEventsJSON(jsonString) {
                onUpdate(self.makeUpdate())
            }
        }
    }

    func finishSession() async -> ASRTranscriptUpdate {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: ASRTranscriptUpdate(committedText: "", partialText: "", fullText: "", detectedLanguage: nil))
                    return
                }
                if let session = self.sessionPtr {
                    if let jsonPtr = tinyasr_session_finish(session) {
                        let jsonString = String(cString: jsonPtr)
                        _ = self.applyEventsJSON(jsonString)
                    }
                    tinyasr_session_free(session)
                    self.sessionPtr = nil
                }
                self.partialWords = []
                let update = self.makeUpdate()
                continuation.resume(returning: update)
            }
        }
    }

    func cancelSession() {
        queue.async { [weak self] in
            guard let self else { return }
            if let session = self.sessionPtr {
                tinyasr_session_free(session)
                self.sessionPtr = nil
            }
            self.committedWords = []
            self.partialWords = []
            self.currentLanguage = nil
        }
    }

    func unloadModel() {
        queue.async { [weak self] in
            guard let self else { return }
            if let session = self.sessionPtr {
                tinyasr_session_free(session)
                self.sessionPtr = nil
            }
            if let models = self.modelsPtr {
                tinyasr_free(models)
                self.modelsPtr = nil
            }
            self.loadedModelPath = nil
            self.loadedVADPath = nil
            self.loadedParaPath = nil
        }
    }

    // MARK: - Queue-isolated helpers

    private func ensureLoadedOnQueue(modelURL: URL, vadURL: URL, paraURL: URL?) throws {
        let modelPath = modelURL.path
        let vadPath = vadURL.path
        let paraPath = (paraURL != nil && FileManager.default.fileExists(atPath: paraURL!.path)) ? paraURL!.path : nil

        if modelsPtr != nil,
           loadedModelPath == modelPath,
           loadedVADPath == vadPath,
           loadedParaPath == paraPath {
            return
        }

        if let session = sessionPtr {
            tinyasr_session_free(session)
            sessionPtr = nil
        }
        if let models = modelsPtr {
            tinyasr_free(models)
            modelsPtr = nil
            loadedModelPath = nil
            loadedVADPath = nil
            loadedParaPath = nil
        }

        guard FileManager.default.fileExists(atPath: modelPath) else {
            throw TinyASRError.modelFileMissing(modelURL.lastPathComponent)
        }
        guard FileManager.default.fileExists(atPath: vadPath) else {
            throw TinyASRError.modelFileMissing(vadURL.lastPathComponent)
        }

        let asrData = try Data(contentsOf: modelURL, options: .mappedIfSafe)
        let vadData = try Data(contentsOf: vadURL, options: .mappedIfSafe)

        var errBuf = [CChar](repeating: 0, count: 512)
        let loaded: OpaquePointer? = asrData.withUnsafeBytes { asrRaw in
            vadData.withUnsafeBytes { vadRaw in
                guard let asrPtr = asrRaw.bindMemory(to: UInt8.self).baseAddress,
                      let vadPtr = vadRaw.bindMemory(to: UInt8.self).baseAddress else {
                    return nil
                }
                return tinyasr_load(asrPtr, asrData.count, vadPtr, vadData.count, &errBuf, errBuf.count)
            }
        }

        guard let loaded else {
            let reason = String(cString: errBuf)
            throw TinyASRError.loadFailed(reason.isEmpty ? "Unknown error" : reason)
        }

        // Configure Apple Silicon performance-core parallelism via GCD.
        let threads = performanceCoreCount()
        tinyasr_set_parallel_for(loaded, tinyasrGCDParallelFor, nil, threads)

        // Optional paragraphing model.
        if let paraPath, let paraData = try? Data(contentsOf: URL(fileURLWithPath: paraPath), options: .mappedIfSafe) {
            var paraErr = [CChar](repeating: 0, count: 256)
            _ = paraData.withUnsafeBytes { raw in
                guard let ptr = raw.bindMemory(to: UInt8.self).baseAddress else { return Int32(0) }
                return tinyasr_set_para(loaded, ptr, paraData.count, &paraErr, paraErr.count)
            }
        }

        self.modelsPtr = loaded
        self.loadedModelPath = modelPath
        self.loadedVADPath = vadPath
        self.loadedParaPath = paraPath
    }

    private func startSessionOnQueue(languageCode: String) throws {
        if let existing = sessionPtr {
            tinyasr_session_free(existing)
            sessionPtr = nil
        }

        guard let modelsPtr else {
            throw TinyASRError.sessionCreationFailed
        }

        committedWords = []
        partialWords = []
        currentLanguage = languageCode.isEmpty ? nil : languageCode

        let session: OpaquePointer?
        if languageCode.isEmpty {
            session = tinyasr_session_new(modelsPtr, nil, nil, nil, 0, 0)
        } else {
            session = languageCode.withCString { langC in
                tinyasr_session_new(modelsPtr, langC, langC, nil, 0, 0)
            }
        }

        guard let session else {
            throw TinyASRError.sessionCreationFailed
        }
        self.sessionPtr = session
    }

    private struct RawEvent: Decodable {
        let type: String
        let words: [ASRWord]?
        let open: [ASRWord]?
        let tail: [ASRWord]?
        let lang: String?
    }

    private func applyEventsJSON(_ jsonString: String) -> Bool {
        guard let data = jsonString.data(using: .utf8),
              let events = try? JSONDecoder().decode([RawEvent].self, from: data),
              !events.isEmpty else {
            return false
        }

        var changed = false
        for event in events {
            switch event.type {
            case "commit":
                if let words = event.words, !words.isEmpty {
                    committedWords.append(contentsOf: words)
                    partialWords = []
                    changed = true
                }
            case "replace":
                if let words = event.words {
                    committedWords = words
                    partialWords = []
                    changed = true
                }
            case "partial":
                partialWords = (event.open ?? []) + (event.tail ?? [])
                changed = true
            case "language":
                if let lang = event.lang {
                    currentLanguage = lang
                    changed = true
                }
            default:
                break
            }
        }
        return changed
    }

    private func makeUpdate() -> ASRTranscriptUpdate {
        let committed = Self.renderWords(committedWords)
        let partial = Self.renderWords(partialWords)
        let full = Self.renderWords(committedWords + partialWords)
        return ASRTranscriptUpdate(
            committedText: committed,
            partialText: partial,
            fullText: full,
            detectedLanguage: currentLanguage
        )
    }

    static func renderWords(_ words: [ASRWord]) -> String {
        var result = ""
        for word in words {
            if word.text == "\n" || word.text == "\n\n" {
                result += word.text
                continue
            }
            if !result.isEmpty && !result.hasSuffix("\n") && !(word.join ?? false) {
                result += " "
            }
            result += word.text
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
