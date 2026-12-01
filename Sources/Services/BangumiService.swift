import Foundation

// MARK: - Bangumi Public API Service

actor BangumiService {
    static let shared = BangumiService()

    private let session: URLSession
    private let userAgent = "Hikari/1.0.0 (iOS; AppleTV-Style Anime Client)"

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.waitsForConnectivity = true
        self.session = URLSession(configuration: config)
    }

    private func makeRequest(url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        return req
    }

    func fetchCalendar() async throws -> [CalendarDay] {
        guard let url = URL(string: "https://api.bgm.tv/calendar") else {
            throw URLError(.badURL)
        }
        let (data, _) = try await session.data(for: makeRequest(url: url))
        let decoded = try JSONDecoder().decode([BGMCalendarResponseItem].self, from: data)
        return decoded.map { day in
            CalendarDay(
                id: day.weekday.id,
                weekdayCN: day.weekday.cn,
                weekdayEN: day.weekday.en,
                items: day.items.map { $0.toAnimeItem() }
            )
        }
    }

    func searchAnime(keyword: String) async throws -> [AnimeItem] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://api.bgm.tv/search/subject/\(encoded)?type=2&responseGroup=large&max_results=24") else {
            return []
        }
        let (data, _) = try await session.data(for: makeRequest(url: url))
        let decoded = try JSONDecoder().decode(BGMSearchResponse.self, from: data)
        return (decoded.list ?? []).map { $0.toAnimeItem() }
    }

    func fetchSubjectDetail(id: Int) async throws -> AnimeItem {
        guard let url = URL(string: "https://api.bgm.tv/v0/subjects/\(id)") else {
            throw URLError(.badURL)
        }
        let (data, _) = try await session.data(for: makeRequest(url: url))
        let decoded = try JSONDecoder().decode(BGMSubjectDetailDTO.self, from: data)
        return decoded.toAnimeItem()
    }

    func fetchEpisodes(subjectID: Int) async throws -> [AnimeEpisode] {
        guard let url = URL(string: "https://api.bgm.tv/v0/episodes?subject_id=\(subjectID)&type=0&limit=100&offset=0") else {
            throw URLError(.badURL)
        }
        let (data, _) = try await session.data(for: makeRequest(url: url))
        let decoded = try JSONDecoder().decode(BGMEpisodesResponse.self, from: data)
        let sorted = decoded.data
            .map { $0.toEpisode() }
            .sorted { $0.sort < $1.sort }
        if sorted.isEmpty {
            return (1...12).map { idx in
                AnimeEpisode(
                    id: subjectID * 1000 + idx,
                    sort: Double(idx),
                    name: "Episode \(idx)",
                    nameCN: "第 \(String(format: "%02d", idx)) 话",
                    airDate: "",
                    duration: "24:00",
                    description: ""
                )
            }
        }
        return sorted
    }
}
