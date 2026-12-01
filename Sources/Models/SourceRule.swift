import Foundation

// MARK: - Extensible Multi-Source Rule Schema (Standard + Kazumi Compatible)

enum SourceRuleType: String, Codable, CaseIterable, Identifiable {
    case builtInDemo = "demo_hls"
    case jsonFeed = "json_feed"
    case htmlRegex = "html_regex"
    case directStream = "direct_stream"
    case kazumi = "kazumi"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .builtInDemo: return "开放演示源 (HLS/MP4)"
        case .jsonFeed: return "JSON 接口源"
        case .htmlRegex: return "网页正则源"
        case .directStream: return "直链 / M3U8"
        case .kazumi: return "Kazumi 规则 (XPath + 嗅探)"
        }
    }
}

struct SourceRule: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var subtitle: String
    var type: SourceRuleType
    var baseURL: String
    var searchURLTemplate: String?
    var streamURLTemplate: String?
    var streamRegex: String?
    var danmakuURLTemplate: String?
    var headers: [String: String]
    var isEnabled: Bool
    var qualityLabel: String
    var kazumiRule: KazumiRule? = nil

    static func fromKazumi(_ rule: KazumiRule) -> SourceRule {
        SourceRule(
            id: "kazumi_\(rule.id)",
            name: rule.name,
            subtitle: "\(rule.baseURL) · v\(rule.version)",
            type: .kazumi,
            baseURL: rule.baseURL,
            searchURLTemplate: rule.searchURL,
            streamURLTemplate: nil,
            streamRegex: nil,
            danmakuURLTemplate: nil,
            headers: rule.userAgent.isEmpty ? [:] : ["User-Agent": rule.userAgent],
            isEnabled: rule.isEnabled,
            qualityLabel: rule.useWebview ? "Kazumi 嗅探" : "Kazumi",
            kazumiRule: rule
        )
    }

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
        "User-Agent": "Hikari/1.1 iOS"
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
