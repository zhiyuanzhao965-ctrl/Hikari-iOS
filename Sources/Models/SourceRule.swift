import Foundation

// MARK: - Extensible Multi-Source Rule Schema

enum SourceRuleType: String, Codable, CaseIterable, Identifiable {
    case builtInDemo = "demo_hls"
    case jsonFeed = "json_feed"
    case htmlRegex = "html_regex"
    case directStream = "direct_stream"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .builtInDemo: return "开放演示源 (HLS/MP4)"
        case .jsonFeed: return "JSON 接口源"
        case .htmlRegex: return "网页正则源"
        case .directStream: return "直链 / M3U8"
        }
    }
}

struct SourceRule: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var subtitle: String
    var type: SourceRuleType
    var baseURL: String
    var searchURLTemplate: String?       // e.g. "https://example.com/api/search?q={keyword}"
    var streamURLTemplate: String?       // e.g. "https://example.com/hls/{id}/{ep}.m3u8"
    var streamRegex: String?             // Optional regex to extract m3u8/mp4 from HTML
    var danmakuURLTemplate: String?      // Optional XML/JSON danmaku endpoint
    var headers: [String: String]
    var isEnabled: Bool
    var qualityLabel: String

    static let sampleJSONTemplate: String = """
    {
      "id": "custom-source-01",
      "name": "我的自定义源",
      "subtitle": "HLS 高清线路",
      "type": "direct_stream",
      "baseURL": "https://example.com",
      "streamURLTemplate": "https://example.com/anime/{bangumi_id}/ep{episode}.m3u8",
      "danmakuURLTemplate": "https://example.com/danmaku/{bangumi_id}/{episode}.xml",
      "headers": {
        "User-Agent": "Hikari/1.0 iOS"
      },
      "isEnabled": true,
      "qualityLabel": "1080P HLS"
    }
    """
}

struct ResolvedStream: Identifiable, Hashable {
    let id: String
    let sourceID: String
    let sourceName: String
    let qualityLabel: String
    let streamURL: URL
    let headers: [String: String]
    let isHLS: Bool
    let danmakuURL: URL?
}
