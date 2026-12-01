import SwiftUI

// MARK: - High-Performance SwiftUI Canvas Danmaku Renderer

struct DanmakuCanvasView: View {
    let items: [DanmakuItem]
    let currentTime: Double
    let settings: DanmakuSettings

    var body: some View {
        if !settings.isEnabled {
            EmptyView()
        } else {
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }

                let lineHeight = settings.fontSize * 1.45
                let usableHeight = max(lineHeight * 2, size.height * settings.displayAreaFraction)
                let scrollTracks = max(2, Int(usableHeight / lineHeight))
                let fixedTracks = max(2, Int((size.height * 0.35) / lineHeight))
                let scrollDuration = max(3.0, settings.speedSeconds)
                let fixedDuration = 4.2

                for (index, item) in items.enumerated() {
                    let elapsed = currentTime - item.time
                    guard elapsed >= 0 else { continue }

                    switch item.mode {
                    case .scroll:
                        guard elapsed <= scrollDuration else { continue }
                        let progress = elapsed / scrollDuration
                        let estimatedWidth = CGFloat(item.text.count) * settings.fontSize * 0.92 + 40
                        let x = size.width - CGFloat(progress) * (size.width + estimatedWidth)
                        let track = index % scrollTracks
                        let y = 14 + CGFloat(track) * lineHeight
                        drawDanmakuText(item, at: CGPoint(x: x, y: y), in: &context)

                    case .top:
                        guard settings.showTopBottom, elapsed <= fixedDuration else { continue }
                        let track = index % fixedTracks
                        let y = 14 + CGFloat(track) * lineHeight
                        drawCenteredDanmakuText(item, y: y, width: size.width, in: &context)

                    case .bottom:
                        guard settings.showTopBottom, elapsed <= fixedDuration else { continue }
                        let track = index % fixedTracks
                        let y = size.height - 32 - CGFloat(track) * lineHeight
                        drawCenteredDanmakuText(item, y: y, width: size.width, in: &context)
                    }
                }
            }
            .opacity(settings.opacity)
            .allowsHitTesting(false)
        }
    }

    private func drawDanmakuText(_ item: DanmakuItem, at point: CGPoint, in context: inout GraphicsContext) {
        let font = Font.system(size: settings.fontSize * item.fontSizeScale, weight: .semibold, design: .rounded)
        let shadowText = Text(item.text).font(font).foregroundStyle(Color.black.opacity(0.75))
        let mainText = Text(item.text).font(font).foregroundStyle(item.swiftUIColor)

        context.draw(shadowText, at: CGPoint(x: point.x + 1.2, y: point.y + 1.2), anchor: .topLeading)
        context.draw(mainText, at: point, anchor: .topLeading)
    }

    private func drawCenteredDanmakuText(_ item: DanmakuItem, y: CGFloat, width: CGFloat, in context: inout GraphicsContext) {
        let font = Font.system(size: settings.fontSize * item.fontSizeScale, weight: .bold, design: .rounded)
        let shadowText = Text(item.text).font(font).foregroundStyle(Color.black.opacity(0.8))
        let mainText = Text(item.text).font(font).foregroundStyle(item.swiftUIColor)

        context.draw(shadowText, at: CGPoint(x: width / 2 + 1.2, y: y + 1.2), anchor: .top)
        context.draw(mainText, at: CGPoint(x: width / 2, y: y), anchor: .top)
    }
}
