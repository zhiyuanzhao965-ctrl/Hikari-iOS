import Foundation

// MARK: - Offline Cache / Download Models

enum DownloadState: String, Codable, Hashable {
    case queued
    case downloading
    case completed
    case failed
    case cancelled
}

struct OfflineEpisodeRecord: Identifiable, Codable, Hashable {
    let id: String                     // "\(animeID)_ep_\(episodeSort)"
    let animeID: Int
    let animeTitle: String
    let posterURL: String?
    let episodeSort: Double
    let episodeTitle: String
    let sourceName: String
    let remoteURLString: String
    let isHLS: Bool
    var localRelativePath: String?     // Relative to Documents/ or Library/ (stored as bookmark or path)
    var bookmarkData: Data?            // Security/AVAssetDownload bookmark for HLS .movpkg
    var state: DownloadState
    var progress: Double               // 0.0 ... 1.0
    var fileSizeBytes: Int64
    var errorMessage: String?
    var createdAt: Date

    var formattedSize: String {
        guard fileSizeBytes > 0 else { return isHLS ? "HLS 缓存" : "--" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: fileSizeBytes)
    }

    static func makeID(animeID: Int, episodeSort: Double) -> String {
        "\(animeID)_ep_\(String(format: "%.1f", episodeSort))"
    }
}
