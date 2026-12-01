import Foundation

// MARK: - Kazumi Rule Repository & Execution Engine

actor KazumiEngine {
    static let shared = KazumiEngine()

    private let session: URLSession
    private var roadsCache: [String: [KazumiRoad]] = [:]

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 14
        self.session = URLSession(configuration: config)
    }

    // MARK: - Rule Decoding (JSON / Array / Base64 / kazumi://)

    func decodeRules(from rawInput: String) throws -> [KazumiRule] {
        var cleaned = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("kazumi://") {
            cleaned = String(cleaned.dropFirst("kazumi://".count))
        }

        // Try raw JSON first
        if let data = cleaned.data(using: .utf8) {
            if let list = try? JSONDecoder().decode([KazumiRule].self, from: data) {
                return list
            }
            if let single = try? JSONDecoder().decode(KazumiRule.self, from: data) {
                return [single]
            }
        }

        // Try Base64 decoding (standard Kazumi share string)
        if let b64Data = Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters) {
            if let list = try? JSONDecoder().decode([KazumiRule].self, from: b64Data) {
                return list
            }
            if let single = try? JSONDecoder().decode(KazumiRule.self, from: b64Data) {
                return [single]
            }
        }

        throw URLError(.cannotDecodeContentData)
    }

    // MARK: - Sync Kazumi-Compatible Rule Repository (index.json)

    func syncRepository(indexURLString: String) async throws -> [KazumiRule] {
        guard let indexURL = URL(string: indexURLString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw URLError(.badURL)
        }
        let (data, _) = try await session.data(from: indexURL)

        // Case 1: Direct array of full KazumiRule JSON objects
        if let fullRules = try? JSONDecoder().decode([KazumiRule].self, from: data), !fullRules.isEmpty {
            return fullRules
        }

        // Case 2: Kazumi repository index.json format: [{"name": "...", "version": "...", "url": "..."}]
        struct IndexEntry: Codable {
            let name: String
            let version: String?
            let url: String?
            let file: String?
        }

        let entries = try JSONDecoder().decode([IndexEntry].self, from: data)
        let baseDirURL = indexURL.deletingLastPathComponent()

        var fetchedRules: [KazumiRule] = []
        for entry in entries.prefix(40) {
            let ruleURL: URL?
            if let explicit = entry.url ?? entry.file, let u = URL(string: explicit, relativeTo: baseDirURL) {
                ruleURL = u
            } else {
                let encodedName = entry.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? entry.name
                ruleURL = baseDirURL.appendingPathComponent("\(encodedName).json")
            }
            guard let targetURL = ruleURL else { continue }
            if let (rData, _) = try? await session.data(from: targetURL),
               let rule = try? JSONDecoder().decode(KazumiRule.self, from: rData) {
                fetchedRules.append(rule)
            }
        }
        return fetchedRules
    }

    // MARK: - Search & Resolve Episode Stream

    func search(keyword: String, rule: KazumiRule) async throws -> [KazumiSearchHit] {
        let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? keyword
        let urlStr = rule.searchURL.replacingOccurrences(of: "@keyword", with: encoded)
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.httpMethod = rule.usePost ? "POST" : "GET"
        let ua = rule.userAgent.isEmpty
            ? "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
            : rule.userAgent
        req.setValue(ua, forHTTPHeaderField: "User-Agent")

        let (data, _) = try await session.data(for: req)
        let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)

        let rawHits = await WebKitSnifferService.shared.evaluateSearchXPath(
            html: html,
            listXPath: rule.searchList,
            nameXPath: rule.searchName,
            resultXPath: rule.searchResult
        )

        return rawHits.map { hit in
            KazumiSearchHit(
                name: hit.name,
                detailURL: resolveAbsoluteURL(hit.href, baseURL: rule.baseURL)
            )
        }
    }

    func fetchRoads(detailURL: String, rule: KazumiRule) async throws -> [KazumiRoad] {
        guard let url = URL(string: detailURL) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        let ua = rule.userAgent.isEmpty
            ? "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
            : rule.userAgent
        req.setValue(ua, forHTTPHeaderField: "User-Agent")

        let (data, _) = try await session.data(for: req)
        let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)

        let rawRoads = await WebKitSnifferService.shared.evaluateRoadsXPath(
            html: html,
            roadsXPath: rule.chapterRoads,
            chapterXPath: rule.chapterResult
        )

        return rawRoads.enumerated().map { roadIdx, eps in
            let links = eps.enumerated().map { epIdx, ep in
                KazumiEpisodeLink(
                    index: epIdx + 1,
                    title: ep.title,
                    pageURL: resolveAbsoluteURL(ep.href, baseURL: rule.baseURL)
                )
            }
            return KazumiRoad(name: "线路 \(roadIdx + 1)", episodes: links)
        }
    }

    func resolveStream(
        for anime: AnimeItem,
        episode: AnimeEpisode,
        rule: KazumiRule
    ) async throws -> ResolvedStream {
        let cacheKey = "\(rule.id)_\(anime.id)"
        let roads: [KazumiRoad]
        if let cached = roadsCache[cacheKey], !cached.isEmpty {
            roads = cached
        } else {
            let hits = try await search(keyword: anime.displayTitle, rule: rule)
            guard let bestHit = hits.first else {
                throw URLError(.resourceUnavailable)
            }
            roads = try await fetchRoads(detailURL: bestHit.detailURL, rule: rule)
            if !roads.isEmpty {
                roadsCache[cacheKey] = roads
            }
        }

        let epIndex = max(0, Int(episode.sort) - 1)
        guard let firstRoad = roads.first(where: { !$0.episodes.isEmpty }) else {
            throw URLError(.resourceUnavailable)
        }
        let targetLink = epIndex < firstRoad.episodes.count
            ? firstRoad.episodes[epIndex]
            : firstRoad.episodes[firstRoad.episodes.count - 1]

        guard let pageURL = URL(string: targetLink.pageURL) else {
            throw URLError(.badURL)
        }

        // Sniff playable video URL via hidden WKWebView
        guard let mediaURL = await WebKitSnifferService.shared.sniffVideoURL(
            pageURL: pageURL,
            userAgent: rule.userAgent.isEmpty ? nil : rule.userAgent
        ) else {
            throw URLError(.cannotFindHost)
        }

        var headers: [String: String] = ["Referer": rule.baseURL]
        if !rule.userAgent.isEmpty {
            headers["User-Agent"] = rule.userAgent
        }
        let isHLS = mediaURL.absoluteString.lowercased().contains(".m3u8")

        return ResolvedStream(
            id: "kazumi_\(rule.id)_\(anime.id)_\(Int(episode.sort))",
            sourceID: rule.id,
            sourceName: rule.name,
            qualityLabel: isHLS ? "Kazumi HLS" : "Kazumi MP4",
            streamURL: mediaURL,
            headers: headers,
            isHLS: isHLS,
            danmakuURL: nil
        )
    }

    private func resolveAbsoluteURL(_ raw: String, baseURL: String) -> String {
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            return raw
        }
        if raw.hasPrefix("//") {
            return "https:\(raw)"
        }
        if let base = URL(string: baseURL), let resolved = URL(string: raw, relativeTo: base) {
            return resolved.absoluteString
        }
        return raw
    }
}
