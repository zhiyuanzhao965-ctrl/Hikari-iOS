import Foundation

// MARK: - Cloud Drive & Media Server Service (Alist v3 + WebDAV + Emby / Jellyfin)

actor CloudDriveService {
    static let shared = CloudDriveService()

    private let session: URLSession
    private var alistTokenCache: [UUID: String] = [:]
    private var embyAuthCache: [UUID: (token: String, userID: String)] = [:]

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        self.session = URLSession(configuration: config)
    }

    func listItems(server: CloudServerConfig, path: String) async throws -> [CloudMediaItem] {
        switch server.type {
        case .alist:
            return try await listAlist(server: server, path: path)
        case .webdav:
            return try await listWebDAV(server: server, path: path)
        case .emby, .jellyfin:
            return try await listEmbyOrJellyfin(server: server, parentID: path)
        }
    }

    func resolvePlayableURL(server: CloudServerConfig, item: CloudMediaItem) async throws -> (url: URL, headers: [String: String]) {
        if let direct = item.directStreamURL, let url = URL(string: direct) {
            return (url, item.headers)
        }
        if server.type == .alist {
            let token = try await getAlistToken(server: server)
            guard let url = URL(string: "\(server.normalizedBaseURL)/api/fs/get") else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !token.isEmpty { req.setValue(token, forHTTPHeaderField: "Authorization") }
            req.httpBody = try JSONSerialization.data(withJSONObject: ["path": item.path, "password": ""])

            struct AlistGetResp: Codable {
                struct DataObj: Codable {
                    let raw_url: String?
                }
                let data: DataObj?
            }
            let (data, _) = try await session.data(for: req)
            let decoded = try JSONDecoder().decode(AlistGetResp.self, from: data)
            guard let raw = decoded.data?.raw_url, let mediaURL = URL(string: raw) else {
                throw URLError(.resourceUnavailable)
            }
            return (mediaURL, [:])
        }
        throw URLError(.resourceUnavailable)
    }

    // MARK: - Alist v3 API

    private func getAlistToken(server: CloudServerConfig) async throws -> String {
        if !server.apiToken.isEmpty { return server.apiToken }
        if let cached = alistTokenCache[server.id] { return cached }
        guard !server.username.isEmpty else { return "" }

        guard let url = URL(string: "\(server.normalizedBaseURL)/api/auth/login") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "username": server.username,
            "password": server.password
        ])

        struct LoginResp: Codable {
            struct DataObj: Codable { let token: String? }
            let data: DataObj?
        }
        let (data, _) = try await session.data(for: req)
        let decoded = try JSONDecoder().decode(LoginResp.self, from: data)
        let token = decoded.data?.token ?? ""
        if !token.isEmpty {
            alistTokenCache[server.id] = token
        }
        return token
    }

    private func listAlist(server: CloudServerConfig, path: String) async throws -> [CloudMediaItem] {
        let token = try await getAlistToken(server: server)
        guard let url = URL(string: "\(server.normalizedBaseURL)/api/fs/list") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { req.setValue(token, forHTTPHeaderField: "Authorization") }
        let normalizedPath = path.isEmpty ? "/" : path
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "path": normalizedPath,
            "password": "",
            "page": 1,
            "per_page": 200,
            "refresh": false
        ])

        struct AlistListResp: Codable {
            struct Item: Codable {
                let name: String
                let size: Int64?
                let is_dir: Bool
                let thumb: String?
                let raw_url: String?
            }
            struct DataObj: Codable {
                let content: [Item]?
            }
            let code: Int
            let message: String?
            let data: DataObj?
        }

        let (data, _) = try await session.data(for: req)
        let decoded = try JSONDecoder().decode(AlistListResp.self, from: data)
        let items = decoded.data?.content ?? []

        return items.map { item in
            let fullPath = normalizedPath.hasSuffix("/") ? "\(normalizedPath)\(item.name)" : "\(normalizedPath)/\(item.name)"
            return CloudMediaItem(
                id: fullPath,
                name: item.name,
                path: fullPath,
                isDirectory: item.is_dir,
                sizeBytes: item.size ?? 0,
                thumbnailURL: item.thumb?.isEmpty == false ? item.thumb : nil,
                directStreamURL: item.raw_url?.isEmpty == false ? item.raw_url : nil,
                headers: [:]
            )
        }
        .sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    // MARK: - WebDAV (PROPFIND Depth: 1)

    private func listWebDAV(server: CloudServerConfig, path: String) async throws -> [CloudMediaItem] {
        let base = server.normalizedBaseURL
        let cleanPath = path.isEmpty || path == "/" ? "" : (path.hasPrefix("/") ? path : "/\(path)")
        let encodedPath = cleanPath.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanPath
        guard let url = URL(string: "\(base)\(encodedPath)") else {
            throw URLError(.badURL)
        }

        var req = URLRequest(url: url)
        req.httpMethod = "PROPFIND"
        req.setValue("1", forHTTPHeaderField: "Depth")
        req.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")

        var authHeaders: [String: String] = [:]
        if !server.username.isEmpty {
            let cred = "\(server.username):\(server.password)"
            if let b64 = cred.data(using: .utf8)?.base64EncodedString() {
                let headerVal = "Basic \(b64)"
                req.setValue(headerVal, forHTTPHeaderField: "Authorization")
                authHeaders["Authorization"] = headerVal
            }
        }

        let (data, _) = try await session.data(for: req)
        let parser = WebDAVXMLParser(baseURL: url, authHeaders: authHeaders)
        return parser.parse(data: data)
    }

    // MARK: - Emby / Jellyfin API

    private func authenticateEmby(server: CloudServerConfig) async throws -> (token: String, userID: String) {
        if let cached = embyAuthCache[server.id] { return cached }
        guard let url = URL(string: "\(server.normalizedBaseURL)/Users/AuthenticateByName") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(
            "MediaBrowser Client=\"Hikari\", Device=\"iPhone\", DeviceId=\"hikari-ios\", Version=\"1.1.0\"",
            forHTTPHeaderField: "X-Emby-Authorization"
        )
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "Username": server.username,
            "Pw": server.password
        ])

        struct EmbyAuthResp: Codable {
            struct User: Codable { let Id: String }
            let AccessToken: String
            let User: User
        }
        let (data, _) = try await session.data(for: req)
        let decoded = try JSONDecoder().decode(EmbyAuthResp.self, from: data)
        let pair = (token: decoded.AccessToken, userID: decoded.User.Id)
        embyAuthCache[server.id] = pair
        return pair
    }

    private func listEmbyOrJellyfin(server: CloudServerConfig, parentID: String) async throws -> [CloudMediaItem] {
        let auth = try await authenticateEmby(server: server)
        let isRoot = parentID.isEmpty || parentID == "/"
        let endpoint = isRoot
            ? "\(server.normalizedBaseURL)/Users/\(auth.userID)/Views"
            : "\(server.normalizedBaseURL)/Users/\(auth.userID)/Items?ParentId=\(parentID)&SortBy=SortName&SortOrder=Ascending&Fields=PrimaryImageAspectRatio"

        guard let url = URL(string: endpoint) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.setValue(auth.token, forHTTPHeaderField: "X-Emby-Token")

        struct EmbyItemsResp: Codable {
            struct Item: Codable {
                let Id: String
                let Name: String
                let IsFolder: Bool?
                let TypeName: String?

                enum CodingKeys: String, CodingKey {
                    case Id, Name, IsFolder
                    case TypeName = "Type"
                }
            }
            let Items: [Item]
        }

        let (data, _) = try await session.data(for: req)
        let decoded = try JSONDecoder().decode(EmbyItemsResp.self, from: data)

        return decoded.Items.map { item in
            let isDir = item.IsFolder ?? (item.TypeName != "Episode" && item.TypeName != "Movie" && item.TypeName != "Video")
            let thumb = "\(server.normalizedBaseURL)/Items/\(item.Id)/Images/Primary?maxHeight=480&api_key=\(auth.token)"
            let streamURL = isDir ? nil : "\(server.normalizedBaseURL)/Videos/\(item.Id)/stream?static=true&api_key=\(auth.token)"
            return CloudMediaItem(
                id: item.Id,
                name: item.Name,
                path: item.Id,
                isDirectory: isDir,
                sizeBytes: 0,
                thumbnailURL: thumb,
                directStreamURL: streamURL,
                headers: ["X-Emby-Token": auth.token]
            )
        }
    }
}

// MARK: - Minimal WebDAV PROPFIND XML Parser

private final class WebDAVXMLParser: NSObject, XMLParserDelegate {
    private let baseURL: URL
    private let authHeaders: [String: String]

    private var items: [CloudMediaItem] = []
    private var currentElement = ""
    private var currentHref = ""
    private var currentDisplayName = ""
    private var currentIsCollection = false
    private var currentLength: Int64 = 0
    private var inResponse = false

    init(baseURL: URL, authHeaders: [String: String]) {
        self.baseURL = baseURL
        self.authHeaders = authHeaders
    }

    func parse(data: Data) -> [CloudMediaItem] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()

        let requestedPath = baseURL.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return items.filter { item in
            let itemPath = item.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return itemPath != requestedPath
        }
        .sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let local = elementName.components(separatedBy: ":").last?.lowercased() ?? elementName.lowercased()
        currentElement = local
        if local == "response" {
            inResponse = true
            currentHref = ""
            currentDisplayName = ""
            currentIsCollection = false
            currentLength = 0
        } else if local == "collection" && inResponse {
            currentIsCollection = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inResponse else { return }
        switch currentElement {
        case "href":
            currentHref += string
        case "displayname":
            currentDisplayName += string
        case "getcontentlength":
            if let v = Int64(string.trimmingCharacters(in: .whitespacesAndNewlines)) {
                currentLength = v
            }
        default:
            break
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let local = elementName.components(separatedBy: ":").last?.lowercased() ?? elementName.lowercased()
        if local == "response" && inResponse {
            inResponse = false
            let trimmedHref = currentHref.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedHref.isEmpty,
                  let resolvedURL = URL(string: trimmedHref, relativeTo: baseURL)?.absoluteURL else { return }
            let decodedName = currentDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackName = resolvedURL.lastPathComponent.removingPercentEncoding ?? resolvedURL.lastPathComponent
            let name = decodedName.isEmpty ? fallbackName : decodedName
            let item = CloudMediaItem(
                id: resolvedURL.absoluteString,
                name: name,
                path: resolvedURL.path,
                isDirectory: currentIsCollection,
                sizeBytes: currentLength,
                thumbnailURL: nil,
                directStreamURL: currentIsCollection ? nil : resolvedURL.absoluteString,
                headers: authHeaders
            )
            items.append(item)
        }
    }
}
