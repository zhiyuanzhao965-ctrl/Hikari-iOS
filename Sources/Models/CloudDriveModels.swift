import Foundation

// MARK: - Cloud Drive & Media Server Models (Alist / WebDAV / Emby / Jellyfin)

enum CloudServerType: String, Codable, CaseIterable, Identifiable {
    case alist = "alist"
    case webdav = "webdav"
    case emby = "emby"
    case jellyfin = "jellyfin"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .alist: return "Alist 网盘聚合"
        case .webdav: return "WebDAV"
        case .emby: return "Emby 媒体库"
        case .jellyfin: return "Jellyfin 媒体库"
        }
    }

    var iconName: String {
        switch self {
        case .alist: return "externaldrive.badge.icloud"
        case .webdav: return "server.rack"
        case .emby: return "play.tv.fill"
        case .jellyfin: return "film.stack.fill"
        }
    }
}

struct CloudServerConfig: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var type: CloudServerType
    var serverURL: String        // e.g. https://alist.example.com or https://dav.example.com/dav
    var username: String
    var password: String
    var apiToken: String         // Optional pre-issued token / Emby API key
    var rootPath: String         // Default "/"

    var normalizedBaseURL: String {
        var trimmed = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }
}

struct CloudMediaItem: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let isDirectory: Bool
    let sizeBytes: Int64
    let thumbnailURL: String?
    let directStreamURL: String?
    let headers: [String: String]

    var isVideoFile: Bool {
        if isDirectory { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        return ["mp4", "m3u8", "mov", "mkv", "m4v", "ts", "webm", "avi", "flv"].contains(ext)
    }

    var formattedSize: String {
        guard !isDirectory, sizeBytes > 0 else { return "" }
        let f = ByteCountFormatter()
        f.allowedUnits = [.useMB, .useGB]
        f.countStyle = .file
        return f.string(fromByteCount: sizeBytes)
    }
}
