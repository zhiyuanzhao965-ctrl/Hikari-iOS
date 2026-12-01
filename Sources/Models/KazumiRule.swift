import Foundation

// MARK: - Kazumi-Compatible Rule Schema & Repository Models

struct KazumiRule: Identifiable, Codable, Hashable {
    var id: String { "\(name)_\(baseURL)" }
    var api: String
    var type: String
    var name: String
    var version: String
    var muliSources: Bool
    var useWebview: Bool
    var useNativePlayer: Bool
    var usePost: Bool
    var userAgent: String
    var baseURL: String
    var searchURL: String
    var searchList: String
    var searchName: String
    var searchResult: String
    var chapterRoads: String
    var chapterResult: String
    var isEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case api, type, name, version, muliSources, useWebview, useNativePlayer
        case usePost, userAgent, baseURL, searchURL, searchList, searchName
        case searchResult, chapterRoads, chapterResult, isEnabled
    }

    init(
        api: String = "1",
        type: String = "anime",
        name: String,
        version: String = "1.0",
        muliSources: Bool = true,
        useWebview: Bool = true,
        useNativePlayer: Bool = true,
        usePost: Bool = false,
        userAgent: String = "",
        baseURL: String,
        searchURL: String,
        searchList: String,
        searchName: String,
        searchResult: String,
        chapterRoads: String,
        chapterResult: String,
        isEnabled: Bool = true
    ) {
        self.api = api
        self.type = type
        self.name = name
        self.version = version
        self.muliSources = muliSources
        self.useWebview = useWebview
        self.useNativePlayer = useNativePlayer
        self.usePost = usePost
        self.userAgent = userAgent
        self.baseURL = baseURL
        self.searchURL = searchURL
        self.searchList = searchList
        self.searchName = searchName
        self.searchResult = searchResult
        self.chapterRoads = chapterRoads
        self.chapterResult = chapterResult
        self.isEnabled = isEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        api = (try? c.decode(String.self, forKey: .api)) ?? "1"
        type = (try? c.decode(String.self, forKey: .type)) ?? "anime"
        name = try c.decode(String.self, forKey: .name)
        version = (try? c.decode(String.self, forKey: .version)) ?? "1.0"
        muliSources = (try? c.decode(Bool.self, forKey: .muliSources)) ?? true
        useWebview = (try? c.decode(Bool.self, forKey: .useWebview)) ?? true
        useNativePlayer = (try? c.decode(Bool.self, forKey: .useNativePlayer)) ?? true
        usePost = (try? c.decode(Bool.self, forKey: .usePost)) ?? false
        userAgent = (try? c.decode(String.self, forKey: .userAgent)) ?? ""
        baseURL = try c.decode(String.self, forKey: .baseURL)
        searchURL = try c.decode(String.self, forKey: .searchURL)
        searchList = try c.decode(String.self, forKey: .searchList)
        searchName = try c.decode(String.self, forKey: .searchName)
        searchResult = try c.decode(String.self, forKey: .searchResult)
        chapterRoads = try c.decode(String.self, forKey: .chapterRoads)
        chapterResult = try c.decode(String.self, forKey: .chapterResult)
        isEnabled = (try? c.decode(Bool.self, forKey: .isEnabled)) ?? true
    }

    static let sampleTemplate: String = """
    {
      "api": "1",
      "type": "anime",
      "name": "示例 Kazumi 规则",
      "version": "1.0",
      "muliSources": true,
      "useWebview": true,
      "useNativePlayer": true,
      "usePost": false,
      "userAgent": "",
      "baseURL": "https://example.com",
      "searchURL": "https://example.com/search?q=@keyword",
      "searchList": "//div[@class='result-item']",
      "searchName": ".//a[@class='title']",
      "searchResult": ".//a[@class='title']/@href",
      "chapterRoads": "//ul[@class='episode-list']",
      "chapterResult": ".//li/a"
    }
    """
}

struct RuleRepositoryConfig: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var indexURL: String
    var autoSyncOnLaunch: Bool = true
    var lastSyncedAt: Date? = nil
    var lastRuleCount: Int = 0
}

struct KazumiSearchHit: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let detailURL: String
}

struct KazumiRoad: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let episodes: [KazumiEpisodeLink]
}

struct KazumiEpisodeLink: Identifiable, Hashable {
    let id = UUID()
    let index: Int
    let title: String
    let pageURL: String
}
