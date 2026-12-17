import Foundation
import Observation
import zlib

enum ModelDownloadState: Equatable {
    case notDownloaded
    case downloading(progress: Double, statusText: String)
    case downloaded(sizeBytes: Int64)
    case failed(String)

    var isDownloaded: Bool {
        if case .downloaded = self { return true }
        return false
    }

    var isDownloading: Bool {
        if case .downloading = self { return true }
        return false
    }
}

@MainActor
@Observable
final class TinyASRModelManager {
    private static let selectedModelKey = "SaveCopy.tinyasr.selectedModelFile"
    private static let selectedLangKey = "SaveCopy.tinyasr.selectedLanguageCode"

    let modelsDirectory: URL

    var selectedModelFile: String {
        didSet {
            UserDefaults.standard.set(selectedModelFile, forKey: Self.selectedModelKey)
            ensureValidSelectedLanguage()
        }
    }

    var selectedLanguageCode: String {
        didSet {
            UserDefaults.standard.set(selectedLanguageCode, forKey: Self.selectedLangKey)
        }
    }

    private(set) var states: [String: ModelDownloadState] = [:]
    private(set) var hasVADModel: Bool = false
    private(set) var hasParaModel: Bool = false

    @ObservationIgnored private var activeDownloadTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var activeDownloadIDs: [String: UUID] = [:]

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let dir = appSupport
            .appendingPathComponent("SaveCopy", isDirectory: true)
            .appendingPathComponent("models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.modelsDirectory = dir

        let savedModel = UserDefaults.standard.string(forKey: Self.selectedModelKey)
        if let savedModel, TinyASRModelCatalog.model(forFile: savedModel) != nil {
            self.selectedModelFile = savedModel
        } else {
            self.selectedModelFile = "fa.tzf"
        }

        let savedLang = UserDefaults.standard.string(forKey: Self.selectedLangKey)
        if let savedLang, !savedLang.isEmpty {
            self.selectedLanguageCode = savedLang
        } else {
            self.selectedLanguageCode = "fa"
        }

        ensureValidSelectedLanguage()
        refreshLocalStates()
    }

    var selectedModel: TinyASRModelInfo {
        TinyASRModelCatalog.model(forFile: selectedModelFile) ?? TinyASRModelCatalog.models[0]
    }

    var isSelectedModelReady: Bool {
        hasVADModel && (states[selectedModelFile]?.isDownloaded ?? false)
    }

    var selectedLanguageDisplayName: String {
        TinyASRModelInfo.displayName(for: selectedLanguageCode)
    }

    var vadFileURL: URL {
        modelsDirectory.appendingPathComponent(TinyASRModelCatalog.vadFileName)
    }

    var paraFileURL: URL {
        modelsDirectory.appendingPathComponent(TinyASRModelCatalog.paraFileName)
    }

    func modelFileURL(for file: String) -> URL {
        modelsDirectory.appendingPathComponent(file)
    }

    func state(for model: TinyASRModelInfo) -> ModelDownloadState {
        states[model.file] ?? .notDownloaded
    }

    func select(model: TinyASRModelInfo, languageCode: String? = nil) {
        selectedModelFile = model.file
        if let languageCode, model.langs.contains(languageCode) {
            selectedLanguageCode = languageCode
        } else if !model.langs.contains(selectedLanguageCode) {
            selectedLanguageCode = model.langs.first ?? ""
        }
    }

    func refreshLocalStates() {
        let fm = FileManager.default
        hasVADModel = fileSizeIfNonEmpty(at: vadFileURL) != nil
        hasParaModel = fileSizeIfNonEmpty(at: paraFileURL) != nil

        for model in TinyASRModelCatalog.models {
            if case .downloading = states[model.file] {
                continue
            }
            if let size = fileSizeIfNonEmpty(at: modelFileURL(for: model.file)) {
                states[model.file] = .downloaded(sizeBytes: size)
            } else {
                states[model.file] = .notDownloaded
            }
        }
        _ = fm
    }

    func downloadModel(_ model: TinyASRModelInfo, selectAfterDownload: Bool = true) {
        if activeDownloadTasks[model.file] != nil { return }

        if selectAfterDownload {
            select(model: model)
        }

        let downloadID = UUID()
        activeDownloadIDs[model.file] = downloadID
        states[model.file] = .downloading(progress: 0.0, statusText: "Preparing download...")

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.activeDownloadIDs[model.file] == downloadID {
                    self.activeDownloadIDs[model.file] = nil
                }
                self.activeDownloadTasks[model.file] = nil
            }

            do {
                // 1. Ensure shared Silero VAD model (~1 MB) is downloaded once.
                if !self.hasVADModel {
                    self.states[model.file] = .downloading(progress: 0.02, statusText: "Downloading VAD...")
                    try await self.downloadAndDecompress(
                        from: TinyASRModelCatalog.vadDownloadURL,
                        to: self.vadFileURL,
                        onProgress: { [weak self] frac in
                            Task { @MainActor [weak self] in
                                guard let self, self.activeDownloadIDs[model.file] == downloadID else { return }
                                self.states[model.file] = .downloading(
                                    progress: 0.02 + frac * 0.06,
                                    statusText: "Downloading VAD..."
                                )
                            }
                        }
                    )
                    self.hasVADModel = true
                }

                // 2. Ensure optional paragraphing model (~700 KB) is downloaded once (best-effort).
                if !self.hasParaModel {
                    try? await self.downloadAndDecompress(
                        from: TinyASRModelCatalog.paraDownloadURL,
                        to: self.paraFileURL,
                        onProgress: { _ in }
                    )
                    self.hasParaModel = self.fileSizeIfNonEmpty(at: self.paraFileURL) != nil
                }

                try Task.checkCancellation()

                // 3. Download & decompress the language model (.tzf.gz -> .tzf).
                self.states[model.file] = .downloading(progress: 0.08, statusText: "Downloading \(model.sizeLabel)...")
                try await self.downloadAndDecompress(
                    from: model.downloadURL,
                    to: self.modelFileURL(for: model.file),
                    onProgress: { [weak self] frac in
                        Task { @MainActor [weak self] in
                            guard let self, self.activeDownloadIDs[model.file] == downloadID else { return }
                            let pct = Int((frac * 100).rounded())
                            self.states[model.file] = .downloading(
                                progress: 0.08 + frac * 0.84,
                                statusText: "Downloading \(pct)%..."
                            )
                        }
                    },
                    onDecompressing: { [weak self] in
                        Task { @MainActor [weak self] in
                            guard let self, self.activeDownloadIDs[model.file] == downloadID else { return }
                            self.states[model.file] = .downloading(
                                progress: 0.94,
                                statusText: "Unpacking offline model..."
                            )
                        }
                    }
                )

                // Invalidate downloadID before setting final .downloaded state so no late progress task can overwrite it.
                self.activeDownloadIDs[model.file] = nil
                let finalSize = self.fileSizeIfNonEmpty(at: self.modelFileURL(for: model.file)) ?? 0
                self.states[model.file] = .downloaded(sizeBytes: finalSize)
            } catch is CancellationError {
                self.activeDownloadIDs[model.file] = nil
                self.states[model.file] = .notDownloaded
            } catch {
                self.activeDownloadIDs[model.file] = nil
                self.states[model.file] = .failed(error.localizedDescription)
            }
        }

        activeDownloadTasks[model.file] = task
    }

    func cancelDownload(for model: TinyASRModelInfo) {
        activeDownloadIDs[model.file] = nil
        activeDownloadTasks[model.file]?.cancel()
        activeDownloadTasks[model.file] = nil
        if case .downloading = states[model.file] {
            states[model.file] = .notDownloaded
        }
    }

    func deleteModel(_ model: TinyASRModelInfo) {
        cancelDownload(for: model)
        try? FileManager.default.removeItem(at: modelFileURL(for: model.file))
        states[model.file] = .notDownloaded
    }

    private func ensureValidSelectedLanguage() {
        let model = selectedModel
        if !model.langs.contains(selectedLanguageCode) {
            selectedLanguageCode = model.langs.first ?? ""
        }
    }

    private func fileSizeIfNonEmpty(at url: URL) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber,
              size.int64Value > 0 else {
            return nil
        }
        return size.int64Value
    }

    private nonisolated func downloadAndDecompress(
        from remoteURL: URL,
        to destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void,
        onDecompressing: (@Sendable () -> Void)? = nil
    ) async throws {
        let compressedData = try await URLSessionDownloader.downloadData(from: remoteURL, onProgress: onProgress)
        try Task.checkCancellation()

        onDecompressing?()
        try await Task.detached(priority: .userInitiated) {
            let rawData = try GzipDecompressor.decompressIfNeeded(compressedData)
            try Task.checkCancellation()

            let tempURL = destinationURL.appendingPathExtension("tmp")
            try rawData.write(to: tempURL, options: .atomic)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: tempURL, to: destinationURL)
        }.value
    }
}

// MARK: - Progress-reporting URLSession Downloader

private final class URLSessionDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private var continuation: CheckedContinuation<Data, Error>?
    private let onProgress: @Sendable (Double) -> Void
    private var session: URLSession?
    private var downloadTask: URLSessionDownloadTask?
    private let lock = NSLock()
    private var finished = false

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
        super.init()
    }

    static func downloadData(
        from url: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Data {
        let downloader = URLSessionDownloader(onProgress: onProgress)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                downloader.start(url: url, continuation: continuation)
            }
        } onCancel: {
            downloader.cancel()
        }
    }

    private func start(url: URL, continuation: CheckedContinuation<Data, Error>) {
        lock.lock()
        self.continuation = continuation
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 600
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        self.session = session
        let task = session.downloadTask(with: url)
        self.downloadTask = task
        lock.unlock()
        task.resume()
    }

    private func cancel() {
        lock.lock()
        let task = downloadTask
        let session = session
        lock.unlock()
        task?.cancel()
        session?.invalidateAndCancel()
        complete(with: .failure(CancellationError()))
    }

    private func complete(with result: Result<Data, Error>) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let cont = continuation
        continuation = nil
        let sess = session
        session = nil
        downloadTask = nil
        lock.unlock()

        sess?.finishTasksAndInvalidate()
        cont?.resume(with: result)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        onProgress(fraction)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            complete(with: .failure(NSError(
                domain: "TinyASRDownload",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(http.statusCode))"]
            )))
            return
        }
        do {
            let data = try Data(contentsOf: location)
            complete(with: .success(data))
        } catch {
            complete(with: .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            let nsErr = error as NSError
            if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
                complete(with: .failure(CancellationError()))
            } else {
                complete(with: .failure(error))
            }
        }
    }
}

// MARK: - Gzip Decompressor (zlib)

private enum GzipDecompressor {
    static func decompressIfNeeded(_ data: Data) throws -> Data {
        guard data.count >= 2 else { return data }
        // Check gzip magic header 0x1f 0x8b
        if data[data.startIndex] != 0x1f || data[data.index(after: data.startIndex)] != 0x8b {
            return data
        }

        var stream = z_stream()
        let initStatus = inflateInit2_(&stream, MAX_WBITS + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initStatus == Z_OK else {
            throw NSError(
                domain: "TinyASRGzip",
                code: Int(initStatus),
                userInfo: [NSLocalizedDescriptionKey: "Failed to initialize gzip decompressor"]
            )
        }
        defer { inflateEnd(&stream) }

        var output = Data()
        output.reserveCapacity(data.count * 2)
        let chunkSize = 256 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        try data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.bindMemory(to: Bytef.self).baseAddress else { return }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(data.count)

            while true {
                let status: Int32 = buffer.withUnsafeMutableBytes { outBuf in
                    stream.next_out = outBuf.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    return inflate(&stream, Z_NO_FLUSH)
                }

                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    output.append(buffer, count: produced)
                }

                if status == Z_STREAM_END {
                    break
                }
                if status != Z_OK {
                    throw NSError(
                        domain: "TinyASRGzip",
                        code: Int(status),
                        userInfo: [NSLocalizedDescriptionKey: "Corrupted gzip model archive (zlib error \(status))"]
                    )
                }
            }
        }

        return output
    }
}
