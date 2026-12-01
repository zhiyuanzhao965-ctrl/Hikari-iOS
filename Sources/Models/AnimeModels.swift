import Foundation

// MARK: - Core Anime Models (Bangumi API Compatible)

struct AnimeItem: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let nameCN: String
    let summary: String
    let airDate: String
    let score: Double
    let rank: Int?
    let totalEpisodes: Int
    let posterURL: String?
    let largePosterURL: String?
    let tags: [String]

    var displayTitle: String {
        nameCN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? name : nameCN
    }

    var subtitleTitle: String? {
        let cn = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return (!cn.isEmpty && cn != name) ? name : nil
    }

    var bestPosterURL: String? {
        largePosterURL ?? posterURL
    }
}

struct AnimeEpisode: Identifiable, Codable, Hashable {
    let id: Int
    let sort: Double
    let name: String
    let nameCN: String
    let airDate: String
    let duration: String
    let description: String

    var episodeNumberText: String {
        if sort.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%02d", Int(sort))
        }
        return String(format: "%.1f", sort)
    }

    var displayTitle: String {
        let cn = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cn.isEmpty { return cn }
        let raw = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.isEmpty { return raw }
        return "第 \(episodeNumberText) 话"
    }
}

struct CalendarDay: Identifiable, Hashable {
    let id: Int // 1 = Mon ... 7 = Sun
    let weekdayCN: String
    let weekdayEN: String
    let items: [AnimeItem]
}

// MARK: - Watch History

struct WatchHistoryEntry: Identifiable, Codable, Hashable {
    var id: Int { anime.id }
    let anime: AnimeItem
    var episodeSort: Double
    var episodeTitle: String
    var sourceID: String
    var sourceName: String
    var positionSeconds: Double
    var durationSeconds: Double
    var updatedAt: Date

    var progress: Double {
        guard durationSeconds > 1 else { return 0 }
        return min(max(positionSeconds / durationSeconds, 0), 1)
    }
}

// MARK: - Bangumi Raw API DTOs

struct BGMCacheImages: Codable {
    let large: String?
    let common: String?
    let medium: String?
    let small: String?
    let grid: String?
}

struct BGMRating: Codable {
    let score: Double?
    let total: Int?
}

struct BGMCalendarResponseItem: Codable {
    struct WeekdayInfo: Codable {
        let id: Int
        let en: String
        let cn: String
        let ja: String
    }

    struct Subject: Codable {
        let id: Int
        let name: String
        let name_cn: String?
        let summary: String?
        let air_date: String?
        let rating: BGMRating?
        let rank: Int?
        let eps: Int?
        let eps_count: Int?
        let images: BGMCacheImages?

        func toAnimeItem() -> AnimeItem {
            AnimeItem(
                id: id,
                name: name,
                nameCN: name_cn ?? "",
                summary: summary ?? "",
                airDate: air_date ?? "",
                score: rating?.score ?? 0,
                rank: rank,
                totalEpisodes: eps ?? eps_count ?? 12,
                posterURL: images?.common ?? images?.medium,
                largePosterURL: images?.large ?? images?.common,
                tags: []
            )
        }
    }

    let weekday: WeekdayInfo
    let items: [Subject]
}

struct BGMSearchResponse: Codable {
    let results: Int?
    let list: [BGMCalendarResponseItem.Subject]?
}

struct BGMSubjectDetailDTO: Codable {
    struct TagDTO: Codable {
        let name: String
        let count: Int
    }

    let id: Int
    let name: String
    let name_cn: String?
    let summary: String?
    let date: String?
    let eps: Int?
    let total_episodes: Int?
    let rating: BGMRating?
    let images: BGMCacheImages?
    let tags: [TagDTO]?

    func toAnimeItem() -> AnimeItem {
        AnimeItem(
            id: id,
            name: name,
            nameCN: name_cn ?? "",
            summary: summary ?? "",
            airDate: date ?? "",
            score: rating?.score ?? 0,
            rank: nil,
            totalEpisodes: total_episodes ?? eps ?? 12,
            posterURL: images?.common ?? images?.medium,
            largePosterURL: images?.large ?? images?.common,
            tags: (tags ?? []).prefix(6).map(\.name)
        )
    }
}

struct BGMEpisodesResponse: Codable {
    struct EpisodeDTO: Codable {
        let id: Int
        let sort: Double
        let name: String?
        let name_cn: String?
        let airdate: String?
        let duration: String?
        let desc: String?

        func toEpisode() -> AnimeEpisode {
            AnimeEpisode(
                id: id,
                sort: sort,
                name: name ?? "",
                nameCN: name_cn ?? "",
                airDate: airdate ?? "",
                duration: duration ?? "",
                description: desc ?? ""
            )
        }
    }

    let data: [EpisodeDTO]
}
