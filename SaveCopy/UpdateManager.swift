import AppKit
import Foundation
import Observation

struct GitHubReleaseInfo: Equatable, Sendable {
    let version: String
    let tagName: String
    let title: String
    let releaseNotes: String
    let htmlURL: URL
    let assetDownloadURL: URL?
    let assetFileName: String?
}

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate
    case available(GitHubReleaseInfo)
    case downloading(version: String, progress: Double)
    case readyToInstall(fileURL: URL, version: String)
    case failed(String)

    var availableRelease: GitHubReleaseInfo? {
        if case .available(let info) = self { return info }
        return nil
    }
}

@MainActor
@Observable
final class UpdateManager {
    private static let repoOwner = "arshiasir"
    private static let repoName = "SaveCopy"
    private static let skippedVersionKey = "SaveCopy.updater.skippedVersion"
    private static let autoCheckKey = "SaveCopy.updater.autoCheckEnabled"

    private(set) var status: UpdateStatus = .idle

    var autoCheckEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoCheckEnabled, forKey: Self.autoCheckKey)
            if autoCheckEnabled {
                schedulePeriodicChecks()
            } else {
                periodicTimer?.invalidate()
                periodicTimer = nil
            }
        }
    }

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.0"
    }

    @ObservationIgnored private var periodicTimer: Timer?
    @ObservationIgnored private var downloadTask: Task<Void, Never>?
    @ObservationIgnored private var hasPromptedForVersion: String?

    init() {
        if UserDefaults.standard.object(forKey: Self.autoCheckKey) == nil {
            self.autoCheckEnabled = true
        } else {
            self.autoCheckEnabled = UserDefaults.standard.bool(forKey: Self.autoCheckKey)
        }

        if autoCheckEnabled {
            scheduleStartupAndPeriodicChecks()
        }
    }

    func checkForUpdates(userInitiated: Bool) {
        if case .checking = status { return }
        if case .downloading = status { return }

        status = .checking

        Task { [weak self] in
            guard let self else { return }
            do {
                let release = try await Self.fetchLatestRelease()
                let isNewer = Self.isVersion(release.version, newerThan: self.currentVersion)

                if isNewer {
                    self.status = .available(release)
                    let skipped = UserDefaults.standard.string(forKey: Self.skippedVersionKey)

                    if userInitiated || (skipped != release.version && self.hasPromptedForVersion != release.version) {
                        self.hasPromptedForVersion = release.version
                        self.presentUpdateAlert(for: release, allowSkip: !userInitiated)
                    }
                } else {
                    self.status = .upToDate
                    if userInitiated {
                        self.presentUpToDateAlert()
                    }
                }
            } catch {
                self.status = .failed(error.localizedDescription)
                if userInitiated {
                    self.presentErrorAlert(error.localizedDescription)
                }
            }
        }
    }

    func promptForAvailableUpdate() {
        if case .available(let release) = status {
            presentUpdateAlert(for: release, allowSkip: false)
        } else if case .readyToInstall(let fileURL, _) = status {
            NSWorkspace.shared.open(fileURL)
        } else {
            checkForUpdates(userInitiated: true)
        }
    }

    func downloadAndOpenUpdate(_ release: GitHubReleaseInfo) {
        guard let assetURL = release.assetDownloadURL, let fileName = release.assetFileName else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        downloadTask?.cancel()
        status = .downloading(version: release.version, progress: 0)

        downloadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let destination = downloadsDir.appendingPathComponent(fileName)

                let data = try await ReleaseAssetDownloader.download(from: assetURL) { [weak self] fraction in
                    Task { @MainActor [weak self] in
                        self?.status = .downloading(version: release.version, progress: fraction)
                    }
                }
                try Task.checkCancellation()

                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try data.write(to: destination, options: .atomic)

                self.status = .readyToInstall(fileURL: destination, version: release.version)
                NSWorkspace.shared.open(destination)
            } catch is CancellationError {
                self.status = .available(release)
            } catch {
                self.status = .available(release)
                self.presentErrorAlert("Failed to download update: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Scheduling

    private func scheduleStartupAndPeriodicChecks() {
        // Check once shortly after app launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.autoCheckEnabled else { return }
            self.checkForUpdates(userInitiated: false)
        }
        schedulePeriodicChecks()
    }

    private func schedulePeriodicChecks() {
        periodicTimer?.invalidate()
        // Re-check every 12 hours while SaveCopy stays running in the menu bar.
        let timer = Timer(timeInterval: 12 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.autoCheckEnabled else { return }
                self.checkForUpdates(userInitiated: false)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        periodicTimer = timer
    }

    // MARK: - Native Alerts

    private func presentUpdateAlert(for release: GitHubReleaseInfo, allowSkip: Bool) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "SaveCopy v\(release.version) is Available"

        var info = "You are currently running v\(currentVersion).\nWould you like to download the new version now?"
        let notes = release.releaseNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            let trimmedNotes = notes.count > 420 ? String(notes.prefix(420)) + "…" : notes
            info += "\n\nWhat's new:\n\(trimmedNotes)"
        }
        alert.informativeText = info

        if release.assetDownloadURL != nil {
            alert.addButton(withTitle: "Download & Open")
        } else {
            alert.addButton(withTitle: "Open Download Page")
        }
        alert.addButton(withTitle: "View on GitHub")
        alert.addButton(withTitle: allowSkip ? "Skip This Version" : "Later")

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            downloadAndOpenUpdate(release)
        case .alertSecondButtonReturn:
            NSWorkspace.shared.open(release.htmlURL)
        case .alertThirdButtonReturn:
            if allowSkip {
                UserDefaults.standard.set(release.version, forKey: Self.skippedVersionKey)
            }
        default:
            break
        }
    }

    private func presentUpToDateAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "SaveCopy is Up to Date"
        alert.informativeText = "You are running the latest version (v\(currentVersion))."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func presentErrorAlert(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Update Check Failed"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    // MARK: - GitHub API & SemVer Comparison

    private struct RawGitHubAsset: Decodable {
        let name: String
        let browser_download_url: String
    }

    private struct RawGitHubRelease: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let draft: Bool?
        let prerelease: Bool?
        let assets: [RawGitHubAsset]?
    }

    private nonisolated static func fetchLatestRelease() async throws -> GitHubReleaseInfo {
        let url = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SaveCopy-macOS", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(
                domain: "SaveCopyUpdater",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "GitHub API returned HTTP \(http.statusCode)."]
            )
        }

        let decoded = try JSONDecoder().decode(RawGitHubRelease.self, from: data)
        let cleanVersion = normalizeVersion(decoded.tag_name)
        let htmlURL = URL(string: decoded.html_url)
            ?? URL(string: "https://github.com/\(repoOwner)/\(repoName)/releases/latest")!

        // Prefer .dmg asset, fallback to .zip asset.
        let assets = decoded.assets ?? []
        let preferredAsset = assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") })
            ?? assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })

        return GitHubReleaseInfo(
            version: cleanVersion,
            tagName: decoded.tag_name,
            title: decoded.name ?? decoded.tag_name,
            releaseNotes: decoded.body ?? "",
            htmlURL: htmlURL,
            assetDownloadURL: preferredAsset.flatMap { URL(string: $0.browser_download_url) },
            assetFileName: preferredAsset?.name
        )
    }

    private nonisolated static func normalizeVersion(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("v") {
            s.removeFirst()
        }
        return s
    }

    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = versionComponents(candidate)
        let b = versionComponents(current)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let lhs = i < a.count ? a[i] : 0
            let rhs = i < b.count ? b[i] : 0
            if lhs != rhs {
                return lhs > rhs
            }
        }
        return false
    }

    private nonisolated static func versionComponents(_ version: String) -> [Int] {
        normalizeVersion(version)
            .split(separator: "-")
            .first
            .map { part in
                part.split(separator: ".").map { Int($0) ?? 0 }
            } ?? []
    }
}

// MARK: - Progress Downloader for Release DMG/ZIP

private final class ReleaseAssetDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private var continuation: CheckedContinuation<Data, Error>?
    private let onProgress: @Sendable (Double) -> Void
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private let lock = NSLock()
    private var finished = false

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
        super.init()
    }

    static func download(from url: URL, onProgress: @escaping @Sendable (Double) -> Void) async throws -> Data {
        let downloader = ReleaseAssetDownloader(onProgress: onProgress)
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
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        self.session = session
        let task = session.downloadTask(with: url)
        self.task = task
        lock.unlock()
        task.resume()
    }

    private func cancel() {
        lock.lock()
        let task = self.task
        let session = self.session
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
        task = nil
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
        onProgress(min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            complete(with: .failure(NSError(
                domain: "SaveCopyUpdater",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(http.statusCode))."]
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
