import Foundation

// MARK: - Multi-Source Resolution Engine

actor SourceEngine {
    static let shared = SourceEngine()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        self.session = URLSession(configuration: config)
    }

    /// Default built-in open test sources so playback, source switching, danmaku, and HLS/MP4 caching work out-of-the-box.
    static let defaultSources: [SourceRule] = [
        SourceRule(
            id: "demo-hls-apple",
            name: "Hikari 演示线路 A",
            subtitle: "Apple 官方自适应 HLS 流（支持原生 HLS 离线缓存）",
            type: .builtInDemo,
            baseURL: "https://devstreaming-cdn.apple.com",
            searchURLTemplate: nil,
            streamURLTemplate: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8",
            streamRegex: nil,
            danmakuURLTemplate: nil,
            headers: [:],
            isEnabled: true,
            qualityLabel: "1080P HLS"
        ),
        SourceRule(
            id: "demo-hls-mux",
            name: "Hikari 演示线路 B",
            subtitle: "Mux 开放 HLS 测试线路（用于体验播放中无缝换源）",
            type: .builtInDemo,
            baseURL: "https://test-streams.mux.dev",
            searchURLTemplate: nil,
            streamURLTemplate: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8",
            streamRegex: nil,
            danmakuURLTemplate: nil,
            headers: [:],
            isEnabled: true,
            qualityLabel: "720P HLS"
        ),
        SourceRule(
            id: "demo-mp4-open",
            name: "Hikari 演示线路 C (MP4)",
            subtitle: "开放 MP4 直链（用于体验 MP4 直链缓存与极速起播）",
            type: .builtInDemo,
            baseURL: "https://commondatastorage.googleapis.com",
            searchURLTemplate: nil,
            streamURLTemplate: "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4",
            streamRegex: nil,
            danmakuURLTemplate: nil,
            headers: [:],
            isEnabled: true,
            qualityLabel: "1080P MP4"
        )
    ]

    func resolveStream(
        for anime: AnimeItem,
        episode: AnimeEpisode,
        rule: SourceRule
    ) async throws -> ResolvedStream {
        let epInt = max(1, Int(episode.sort))
        let keywordEncoded = anime.displayTitle.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""

        func interpolate(_ template: String) -> String {
            template
                .replacingOccurrences(of: "{bangumi_id}", with: "\(anime.id)")
                .replacingOccurrences(of: "{episode}", with: "\(epInt)")
                .replacingOccurrences(of: "{episode_pad}", with: String(format: "%02d", epInt))
                .replacingOccurrences(of: "{keyword}", with: keywordEncoded)
        }

        let danmakuURL: URL? = rule.danmakuURLTemplate.flatMap { URL(string: interpolate($0)) }

        switch rule.type {
        case .builtInDemo, .directStream:
            guard let template = rule.streamURLTemplate,
                  let url = URL(string: interpolate(template)) else {
                throw URLError(.badURL)
            }
            let isHLS = url.pathExtension.lowercased() == "m3u8" || url.absoluteString.lowercased().contains(".m3u8")
            return ResolvedStream(
                id: "\(rule.id)_\(anime.id)_\(epInt)",
                sourceID: rule.id,
                sourceName: rule.name,
                qualityLabel: rule.qualityLabel,
                streamURL: url,
                headers: rule.headers,
                isHLS: isHLS,
                danmakuURL: danmakuURL
            )

        case .jsonFeed:
            guard let template = rule.streamURLTemplate ?? rule.searchURLTemplate,
                  let apiURL = URL(string: interpolate(template)) else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: apiURL)
            for (k, v) in rule.headers { req.setValue(v, forHTTPHeaderField: k) }
            let (data, _) = try await session.data(for: req)

            struct GenericFeedResponse: Codable {
                let url: String?
                let stream_url: String?
                let danmaku: String?
                let quality: String?
            }

            let decoded = try JSONDecoder().decode(GenericFeedResponse.self, from: data)
            guard let rawURL = decoded.url ?? decoded.stream_url,
                  let streamURL = URL(string: rawURL) else {
                throw URLError(.cannotParseResponse)
            }
            let resolvedDanmaku = decoded.danmaku.flatMap { URL(string: $0) } ?? danmakuURL
            let isHLS = streamURL.absoluteString.lowercased().contains(".m3u8")
            return ResolvedStream(
                id: "\(rule.id)_\(anime.id)_\(epInt)",
                sourceID: rule.id,
                sourceName: rule.name,
                qualityLabel: decoded.quality ?? rule.qualityLabel,
                streamURL: streamURL,
                headers: rule.headers,
                isHLS: isHLS,
                danmakuURL: resolvedDanmaku
            )

        case .htmlRegex:
            guard let template = rule.streamURLTemplate ?? rule.searchURLTemplate,
                  let pageURL = URL(string: interpolate(template)) else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: pageURL)
            for (k, v) in rule.headers { req.setValue(v, forHTTPHeaderField: k) }
            let (data, _) = try await session.data(for: req)
            guard let html = String(data: data, encoding: .utf8) else {
                throw URLError(.cannotDecodeContentData)
            }
            let pattern = rule.streamRegex ?? #"(https?://[^\s"'<>]+?\.(?:m3u8|mp4)[^\s"'<>]*)"#
            let regex = try NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            let range = NSRange(html.startIndex..., in: html)
            guard let match = regex.firstMatch(in: html, options: [], range: range) else {
                throw URLError(.resourceUnavailable)
            }
            let captureRange = match.numberOfRanges > 1 ? match.range(at: 1) : match.range(at: 0)
            guard let swiftRange = Range(captureRange, in: html),
                  let streamURL = URL(string: String(html[swiftRange])) else {
                throw URLError(.badURL)
            }
            let isHLS = streamURL.absoluteString.lowercased().contains(".m3u8")
            return ResolvedStream(
                id: "\(rule.id)_\(anime.id)_\(epInt)",
                sourceID: rule.id,
                sourceName: rule.name,
                qualityLabel: rule.qualityLabel,
                streamURL: streamURL,
                headers: rule.headers,
                isHLS: isHLS,
                danmakuURL: danmakuURL
            )

        case .kazumi:
            guard let kRule = rule.kazumiRule else {
                throw URLError(.badURL)
            }
            return try await KazumiEngine.shared.resolveStream(for: anime, episode: episode, rule: kRule)
        }
    }
}
