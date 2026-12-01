import Foundation
import AVFoundation

// MARK: - Real iOS Offline Cache Manager (Native HLS AVAssetDownloadURLSession + MP4 URLSession)

@MainActor
final class DownloadManager: NSObject, ObservableObject {
    static let shared = DownloadManager()

    @Published private(set) var records: [OfflineEpisodeRecord] = []

    private var hlsSession: AVAssetDownloadURLSession!
    private var fileSession: URLSession!
    private var activeHLSTasks: [String: AVAssetDownloadTask] = [:]
    private var activeFileTasks: [String: URLSessionDownloadTask] = [:]
    private var taskIDToRecordID: [Int: String] = [:]

    private let metadataURL: URL
    private let cacheDirectoryURL: URL

    private override init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.metadataURL = docs.appendingPathComponent("hikari_downloads.json")
        self.cacheDirectoryURL = docs.appendingPathComponent("OfflineCache", isDirectory: true)
        super.init()

        try? FileManager.default.createDirectory(at: cacheDirectoryURL, withIntermediateDirectories: true)

        let hlsConfig = URLSessionConfiguration.background(withIdentifier: "com.hikari.hls.download")
        hlsConfig.isDiscretionary = false
        hlsConfig.sessionSendsLaunchEvents = true
        self.hlsSession = AVAssetDownloadURLSession(
            configuration: hlsConfig,
            assetDownloadDelegate: self,
            delegateQueue: OperationQueue.main
        )

        let fileConfig = URLSessionConfiguration.default
        fileConfig.timeoutIntervalForResource = 3600
        self.fileSession = URLSession(configuration: fileConfig, delegate: self, delegateQueue: OperationQueue.main)

        loadRecords()
    }

    // MARK: - Public API

    func record(for animeID: Int, episodeSort: Double) -> OfflineEpisodeRecord? {
        let id = OfflineEpisodeRecord.makeID(animeID: animeID, episodeSort: episodeSort)
        return records.first { $0.id == id }
    }

    func localPlayableURL(for animeID: Int, episodeSort: Double) -> URL? {
        guard let rec = record(for: animeID, episodeSort: episodeSort),
              rec.state == .completed else { return nil }

        if let bookmark = rec.bookmarkData {
            var isStale = false
            if let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale),
               FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        if let relative = rec.localRelativePath {
            let full = cacheDirectoryURL.appendingPathComponent(relative)
            if FileManager.default.fileExists(atPath: full.path) {
                return full
            }
        }
        return nil
    }

    var totalCachedBytes: Int64 {
        records.filter { $0.state == .completed }.reduce(0) { $0 + $1.fileSizeBytes }
    }

    func startDownload(
        anime: AnimeItem,
        episode: AnimeEpisode,
        stream: ResolvedStream
    ) {
        let id = OfflineEpisodeRecord.makeID(animeID: anime.id, episodeSort: episode.sort)
        if let existing = records.first(where: { $0.id == id }),
           existing.state == .downloading || existing.state == .completed {
            return
        }

        let newRecord = OfflineEpisodeRecord(
            id: id,
            animeID: anime.id,
            animeTitle: anime.displayTitle,
            posterURL: anime.bestPosterURL,
            episodeSort: episode.sort,
            episodeTitle: episode.displayTitle,
            sourceName: stream.sourceName,
            remoteURLString: stream.streamURL.absoluteString,
            isHLS: stream.isHLS,
            localRelativePath: nil,
            bookmarkData: nil,
            state: .downloading,
            progress: 0.0,
            fileSizeBytes: 0,
            errorMessage: nil,
            createdAt: Date()
        )

        upsert(newRecord)

        if stream.isHLS {
            var options: [String: Any] = [:]
            if !stream.headers.isEmpty {
                options["AVURLAssetHTTPHeaderFieldsKey"] = stream.headers
            }
            let asset = AVURLAsset(url: stream.streamURL, options: options.isEmpty ? nil : options)
            if let task = hlsSession.makeAssetDownloadTask(
                asset: asset,
                assetTitle: "\(anime.displayTitle) - \(episode.episodeNumberText)",
                assetArtworkData: nil,
                options: nil
            ) {
                activeHLSTasks[id] = task
                taskIDToRecordID[task.taskIdentifier] = id
                task.resume()
            } else {
                updateRecord(id: id) {
                    $0.state = .failed
                    $0.errorMessage = "无法创建 HLS 缓存任务"
                }
            }
        } else {
            var req = URLRequest(url: stream.streamURL)
            for (k, v) in stream.headers { req.setValue(v, forHTTPHeaderField: k) }
            let task = fileSession.downloadTask(with: req)
            activeFileTasks[id] = task
            taskIDToRecordID[task.taskIdentifier] = id
            task.resume()
        }
    }

    func cancelDownload(id: String) {
        if let task = activeHLSTasks.removeValue(forKey: id) {
            task.cancel()
        }
        if let task = activeFileTasks.removeValue(forKey: id) {
            task.cancel()
        }
        updateRecord(id: id) {
            $0.state = .cancelled
        }
    }

    func deleteRecord(id: String) {
        cancelDownload(id: id)
        if let rec = records.first(where: { $0.id == id }) {
            if let bookmark = rec.bookmarkData {
                var isStale = false
                if let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale) {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            if let rel = rec.localRelativePath {
                let full = cacheDirectoryURL.appendingPathComponent(rel)
                try? FileManager.default.removeItem(at: full)
            }
        }
        records.removeAll { $0.id == id }
        saveRecords()
    }

    func clearAllDownloads() {
        for rec in records {
            deleteRecord(id: rec.id)
        }
    }

    // MARK: - Persistence Helpers

    private func upsert(_ record: OfflineEpisodeRecord) {
        if let idx = records.firstIndex(where: { $0.id == record.id }) {
            records[idx] = record
        } else {
            records.insert(record, at: 0)
        }
        saveRecords()
    }

    private func updateRecord(id: String, mutate: (inout OfflineEpisodeRecord) -> Void) {
        guard let idx = records.firstIndex(where: { $0.id == id }) else { return }
        mutate(&records[idx])
        saveRecords()
    }

    private func loadRecords() {
        guard let data = try? Data(contentsOf: metadataURL),
              let decoded = try? JSONDecoder().decode([OfflineEpisodeRecord].self, from: data) else {
            return
        }
        records = decoded
    }

    private func saveRecords() {
        if let data = try? JSONEncoder().encode(records) {
            try? data.write(to: metadataURL, options: .atomic)
        }
    }

    private func directorySize(at url: URL) -> Int64 {
        var total: Int64 = 0
        if let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let fileURL as URL in enumerator {
                if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    total += Int64(size)
                }
            }
        } else if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
            total = Int64(size)
        }
        return total
    }
}

// MARK: - AVAssetDownloadDelegate (Native HLS Offline Caching)

extension DownloadManager: AVAssetDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        assetDownloadTask: AVAssetDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        Task { @MainActor in
            guard let id = taskIDToRecordID[assetDownloadTask.taskIdentifier] else { return }
            let bookmark = try? location.bookmarkData()
            let size = directorySize(at: location)
            updateRecord(id: id) {
                $0.bookmarkData = bookmark
                $0.fileSizeBytes = size
                $0.progress = 1.0
                $0.state = .completed
                $0.errorMessage = nil
            }
            activeHLSTasks.removeValue(forKey: id)
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        assetDownloadTask: AVAssetDownloadTask,
        didLoad timeRange: CMTimeRange,
        totalTimeRangesLoaded loadedTimeRanges: [NSValue],
        timeRangeExpectedToLoad: CMTimeRange
    ) {
        let totalExpected = CMTimeGetSeconds(timeRangeExpectedToLoad.duration)
        guard totalExpected > 0 else { return }
        let loaded = loadedTimeRanges.reduce(0.0) { acc, val in
            acc + CMTimeGetSeconds(val.timeRangeValue.duration)
        }
        let fraction = min(max(loaded / totalExpected, 0.0), 1.0)
        Task { @MainActor in
            guard let id = taskIDToRecordID[assetDownloadTask.taskIdentifier] else { return }
            updateRecord(id: id) {
                $0.progress = fraction
                $0.state = .downloading
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        Task { @MainActor in
            guard let id = taskIDToRecordID[task.taskIdentifier] else { return }
            let nsErr = error as NSError
            if nsErr.code == NSURLErrorCancelled {
                updateRecord(id: id) { $0.state = .cancelled }
            } else {
                updateRecord(id: id) {
                    $0.state = .failed
                    $0.errorMessage = error.localizedDescription
                }
            }
            activeHLSTasks.removeValue(forKey: id)
            activeFileTasks.removeValue(forKey: id)
        }
    }
}

// MARK: - URLSessionDownloadDelegate (Direct MP4 Offline Caching)

extension DownloadManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0.0), 1.0)
        Task { @MainActor in
            guard let id = taskIDToRecordID[downloadTask.taskIdentifier] else { return }
            updateRecord(id: id) {
                $0.progress = fraction
                $0.fileSizeBytes = totalBytesWritten
                $0.state = .downloading
            }
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskID = downloadTask.taskIdentifier
        let tempCopy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        try? FileManager.default.copyItem(at: location, to: tempCopy)

        Task { @MainActor in
            guard let id = taskIDToRecordID[taskID] else {
                try? FileManager.default.removeItem(at: tempCopy)
                return
            }
            let fileName = "\(id).mp4"
            let dest = cacheDirectoryURL.appendingPathComponent(fileName)
            try? FileManager.default.removeItem(at: dest)
            do {
                try FileManager.default.moveItem(at: tempCopy, to: dest)
                let size = directorySize(at: dest)
                updateRecord(id: id) {
                    $0.localRelativePath = fileName
                    $0.fileSizeBytes = size
                    $0.progress = 1.0
                    $0.state = .completed
                    $0.errorMessage = nil
                }
            } catch {
                updateRecord(id: id) {
                    $0.state = .failed
                    $0.errorMessage = error.localizedDescription
                }
            }
            activeFileTasks.removeValue(forKey: id)
        }
    }
}
