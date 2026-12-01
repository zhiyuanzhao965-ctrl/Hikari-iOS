import SwiftUI

// MARK: - Danmaku Models

enum DanmakuMode: Int, Codable, Hashable {
    case scroll = 1
    case bottom = 4
    case top = 5
}

struct DanmakuItem: Identifiable, Hashable {
    let id: UUID
    let time: Double         // Timestamp in seconds
    let text: String
    let mode: DanmakuMode
    let colorHex: UInt32
    let fontSizeScale: Double

    init(
        id: UUID = UUID(),
        time: Double,
        text: String,
        mode: DanmakuMode = .scroll,
        colorHex: UInt32 = 0xFFFFFF,
        fontSizeScale: Double = 1.0
    ) {
        self.id = id
        self.time = time
        self.text = text
        self.mode = mode
        self.colorHex = colorHex
        self.fontSizeScale = fontSizeScale
    }

    var swiftUIColor: Color {
        let r = Double((colorHex >> 16) & 0xFF) / 255.0
        let g = Double((colorHex >> 8) & 0xFF) / 255.0
        let b = Double(colorHex & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

struct DanmakuSettings: Codable, Equatable {
    var isEnabled: Bool = true
    var opacity: Double = 0.88
    var fontSize: Double = 18.0
    var speedSeconds: Double = 7.5      // Duration for a scroll danmaku to cross screen
    var displayAreaFraction: Double = 0.55 // Fraction of screen height (0.25 ... 1.0)
    var showTopBottom: Bool = true
    var customDanmakuBaseURL: String = "" // Optional user-provided danmaku API base URL
}
