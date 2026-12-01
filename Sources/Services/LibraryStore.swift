import Foundation

// MARK: - Persistent App Store (Favorites, History, Sources, Kazumi Repos, Cloud Drives, Danmaku)

@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published var favorites: [AnimeItem] = []
    @Published var watchHistory: [WatchHistoryEntry] = []
    @Published var sources: [SourceRule] = []
    @Published var ruleRepositories: [RuleRepositoryConfig] = []
    @Published var cloudServers: [CloudServerConfig] = []
    @Published var selectedSourceID: String = SourceEngine.defaultSources.first?.id ?? ""
    @Published var danmakuSettings: DanmakuSettings = DanmakuSettings()
    @Published var isSyncingRepos: Bool = false

    private let defaults = UserDefaults.standard
    private let favoritesKey = "hikari.favorites.v1"
    private let historyKey = "hikari.history.v1"
    private let sourcesKey = "hikari.sources.v1"
    private let reposKey = "hikari.repos.v1"
    private let cloudServersKey = "hikari.cloudServers.v1"
    private let selectedSourceKey = "hikari.selectedSource.v1"
    private let danmakuSettingsKey = "hikari.danmakuSettings.v1"

    private init() {
        loadAll()
    }

    var enabledSources: [SourceRule] {
        sources.filter(\.isEnabled)
    }

    var activeSource: SourceRule? {
        enabledSources.first(where: { $0.id == selectedSourceID }) ?? enabledSources.first
    }

    // MARK: - Favorites

    func isFavorite(_ animeID: Int) -> Bool {
        favorites.contains { $0.id == animeID }
    }

    func toggleFavorite(_ anime: AnimeItem) {
        if let idx = favorites.firstIndex(where: { $0.id == anime.id }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(anime, at: 0)
        }
        save(favorites, forKey: favoritesKey)
    }

    // MARK: - Watch History

    func recordProgress(
        anime: AnimeItem,
        episode: AnimeEpisode,
        source: SourceRule,
        positionSeconds: Double,
        durationSeconds: Double
    ) {
        let entry = WatchHistoryEntry(
            anime: anime,
            episodeSort: episode.sort,
            episodeTitle: episode.displayTitle,
            sourceID: source.id,
            sourceName: source.name,
            positionSeconds: positionSeconds,
            durationSeconds: durationSeconds,
            updatedAt: Date()
        )
        watchHistory.removeAll { $0.anime.id == anime.id }
        watchHistory.insert(entry, at: 0)
        if watchHistory.count > 60 {
            watchHistory = Array(watchHistory.prefix(60))
        }
        save(watchHistory, forKey: historyKey)
    }

    func historyEntry(for animeID: Int) -> WatchHistoryEntry? {
        watchHistory.first { $0.anime.id == animeID }
    }

    func clearHistory() {
        watchHistory.removeAll()
        save(watchHistory, forKey: historyKey)
    }

    // MARK: - Sources & Kazumi Rules

    func selectSource(_ sourceID: String) {
        selectedSourceID = sourceID
        defaults.set(sourceID, forKey: selectedSourceKey)
    }

    func addOrUpdateSource(_ rule: SourceRule) {
        if let idx = sources.firstIndex(where: { $0.id == rule.id }) {
            sources[idx] = rule
        } else {
            sources.insert(rule, at: 0)
        }
        save(sources, forKey: sourcesKey)
    }

    func importSourceJSON(_ jsonString: String) async throws -> Int {
        // 1. Try Kazumi rule format (JSON / Array / Base64 / kazumi://) first
        if let kazumiRules = try? await KazumiEngine.shared.decodeRules(from: jsonString),
           !kazumiRules.isEmpty {
            for kRule in kazumiRules {
                addOrUpdateSource(SourceRule.fromKazumi(kRule))
            }
            return kazumiRules.count
        }

        // 2. Fallback to Hikari SourceRule JSON
        guard let data = jsonString.data(using: .utf8) else {
            throw URLError(.cannotDecodeContentData)
        }
        if let list = try? JSONDecoder().decode([SourceRule].self, from: data) {
            for rule in list { addOrUpdateSource(rule) }
            return list.count
        }
        let single = try JSONDecoder().decode(SourceRule.self, from: data)
        addOrUpdateSource(single)
        return 1
    }

    func toggleSourceEnabled(id: String) {
        guard let idx = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[idx].isEnabled.toggle()
        save(sources, forKey: sourcesKey)
    }

    func deleteSource(id: String) {
        sources.removeAll { $0.id == id }
        if selectedSourceID == id {
            selectedSourceID = enabledSources.first?.id ?? ""
            defaults.set(selectedSourceID, forKey: selectedSourceKey)
        }
        save(sources, forKey: sourcesKey)
    }

    func resetDefaultSources() {
        sources = SourceEngine.defaultSources
        selectedSourceID = sources.first?.id ?? ""
        save(sources, forKey: sourcesKey)
        defaults.set(selectedSourceID, forKey: selectedSourceKey)
    }

    // MARK: - Kazumi Rule Repositories (Auto-Sync on Launch)

    func addRepository(name: String, indexURL: String, autoSync: Bool = true) {
        let config = RuleRepositoryConfig(
            name: name.isEmpty ? "Kazumi 规则仓库" : name,
            indexURL: indexURL.trimmingCharacters(in: .whitespacesAndNewlines),
            autoSyncOnLaunch: autoSync
        )
        ruleRepositories.append(config)
        save(ruleRepositories, forKey: reposKey)
    }

    func deleteRepository(id: UUID) {
        ruleRepositories.removeAll { $0.id == id }
        save(ruleRepositories, forKey: reposKey)
    }

    func syncRepository(_ repo: RuleRepositoryConfig) async throws -> Int {
        let fetched = try await KazumiEngine.shared.syncRepository(indexURLString: repo.indexURL)
        for kRule in fetched {
            addOrUpdateSource(SourceRule.fromKazumi(kRule))
        }
        if let idx = ruleRepositories.firstIndex(where: { $0.id == repo.id }) {
            ruleRepositories[idx].lastSyncedAt = Date()
            ruleRepositories[idx].lastRuleCount = fetched.count
            save(ruleRepositories, forKey: reposKey)
        }
        return fetched.count
    }

    func autoSyncRepositoriesOnLaunch() async {
        let targets = ruleRepositories.filter(\.autoSyncOnLaunch)
        guard !targets.isEmpty else { return }
        isSyncingRepos = true
        for repo in targets {
            _ = try? await syncRepository(repo)
        }
        isSyncingRepos = false
    }

    // MARK: - Cloud Drive Servers (Alist / WebDAV / Emby / Jellyfin)

    func addCloudServer(_ config: CloudServerConfig) {
        cloudServers.append(config)
        save(cloudServers, forKey: cloudServersKey)
    }

    func deleteCloudServer(id: UUID) {
        cloudServers.removeAll { $0.id == id }
        save(cloudServers, forKey: cloudServersKey)
    }

    // MARK: - Danmaku Settings

    func saveDanmakuSettings() {
        save(danmakuSettings, forKey: danmakuSettingsKey)
    }

    // MARK: - Storage

    private func loadAll() {
        favorites = load([AnimeItem].self, forKey: favoritesKey) ?? []
        watchHistory = load([WatchHistoryEntry].self, forKey: historyKey) ?? []
        ruleRepositories = load([RuleRepositoryConfig].self, forKey: reposKey) ?? []
        cloudServers = load([CloudServerConfig].self, forKey: cloudServersKey) ?? []
        let savedSources = load([SourceRule].self, forKey: sourcesKey)
        if let savedSources, !savedSources.isEmpty {
            sources = savedSources
        } else {
            sources = SourceEngine.defaultSources
        }
        selectedSourceID = defaults.string(forKey: selectedSourceKey) ?? sources.first?.id ?? ""
        danmakuSettings = load(DanmakuSettings.self, forKey: danmakuSettingsKey) ?? DanmakuSettings()
    }

    private func save<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
