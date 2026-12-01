import Foundation

// MARK: - Danmaku Loader & Parser (XML + JSON + Built-in Demo)

actor DanmakuService {
    static let shared = DanmakuService()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        self.session = URLSession(configuration: config)
    }

    func loadDanmaku(
        from url: URL?,
        animeTitle: String,
        episodeNumber: Int
    ) async -> [DanmakuItem] {
        if let url {
            do {
                let (data, _) = try await session.data(from: url)
                let parsed = parse(data: data)
                if !parsed.isEmpty {
                    return parsed.sorted { $0.time < $1.time }
                }
            } catch {
                // Fallback to demo danmaku below if remote source fails
            }
        }
        return makeSampleDanmaku(animeTitle: animeTitle, episodeNumber: episodeNumber)
    }

    func parse(data: Data) -> [DanmakuItem] {
        // 1. Try JSON (DandanPlay format: {"comments": [{"p": "time,mode,color,uid", "m": "text"}]})
        if let jsonItems = parseJSON(data: data), !jsonItems.isEmpty {
            return jsonItems
        }
        // 2. Try standard Bilibili / DandanPlay XML (<d p="time,mode,size,color,...">text</d>)
        return parseXML(data: data)
    }

    private func parseJSON(data: Data) -> [DanmakuItem]? {
        struct DandanResponse: Codable {
            struct Comment: Codable {
                let p: String
                let m: String
            }
            let comments: [Comment]
        }
        guard let decoded = try? JSONDecoder().decode(DandanResponse.self, from: data) else {
            return nil
        }
        return decoded.comments.compactMap { comment in
            let parts = comment.p.split(separator: ",")
            guard parts.count >= 3,
                  let time = Double(parts[0]),
                  let modeRaw = Int(parts[1]) else { return nil }
            let color = UInt32(parts[2]) ?? 0xFFFFFF
            let mode = DanmakuMode(rawValue: modeRaw) ?? .scroll
            return DanmakuItem(time: time, text: comment.m, mode: mode, colorHex: color)
        }
    }

    private func parseXML(data: Data) -> [DanmakuItem] {
        let delegate = BiliXMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.items
    }

    private func makeSampleDanmaku(animeTitle: String, episodeNumber: Int) -> [DanmakuItem] {
        let templates: [(Double, String, DanmakuMode, UInt32)] = [
            (1.2, "《\(animeTitle)》第\(episodeNumber)话 打卡！", .top, 0xFFD700),
            (2.4, "前排占座，画质太舒服了", .scroll, 0xFFFFFF),
            (3.8, "Apple TV 暗黑毛玻璃质感爱了", .scroll, 0x70A1FF),
            (5.1, "OP 响起！全体起立", .scroll, 0xFFFFFF),
            (7.0, "这光影细节拉满", .scroll, 0xFF9FF3),
            (9.4, "可以在右上角随时换源或者调弹幕透明度哦", .top, 0x7BED9F),
            (11.5, "长按屏幕可以 2 倍速快进", .scroll, 0xFFFFFF),
            (14.0, "前方高能预警！！", .scroll, 0xFF6B81),
            (16.8, "作画经费在燃烧", .scroll, 0xFFFFFF),
            (19.5, "这一段镜头调度太绝了", .scroll, 0xECCC68),
            (23.0, "支持画中画和离线缓存，通勤看番神器", .bottom, 0x70A1FF),
            (27.2, "名场面来了！", .scroll, 0xFFFFFF),
            (32.5, "哈哈哈哈哈这段笑死我了", .scroll, 0xFFFFFF),
            (38.0, "声优演技封神", .scroll, 0xFF9FF3),
            (44.5, "BGM 恰到好处", .scroll, 0x7BED9F),
            (52.0, "弹幕护体！", .scroll, 0xFFFFFF),
            (65.0, "不知不觉进度条就快没了", .scroll, 0xFFFFFF),
            (80.0, "下一集快端上来吧！", .top, 0xFFD700)
        ]
        return templates.map { (time, text, mode, color) in
            DanmakuItem(time: time, text: text, mode: mode, colorHex: color)
        }
    }
}

private final class BiliXMLParserDelegate: NSObject, XMLParserDelegate {
    var items: [DanmakuItem] = []
    private var currentP: String?
    private var currentText = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if elementName == "d" {
            currentP = attributeDict["p"]
            currentText = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentP != nil {
            currentText += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        guard elementName == "d", let p = currentP else { return }
        let parts = p.split(separator: ",")
        if parts.count >= 4,
           let time = Double(parts[0]),
           let modeRaw = Int(parts[1]) {
            let color = UInt32(parts[3]) ?? 0xFFFFFF
            let mode = DanmakuMode(rawValue: modeRaw) ?? .scroll
            let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                items.append(DanmakuItem(time: time, text: trimmed, mode: mode, colorHex: color))
            }
        }
        currentP = nil
        currentText = ""
    }
}
