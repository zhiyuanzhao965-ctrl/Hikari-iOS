import SwiftUI

// MARK: - Apple TV Cinematic Design System

enum AppleTVTheme {
    /// Deep cinema obsidian background
    static let background = Color(red: 0.035, green: 0.039, blue: 0.059)
    static let elevatedSurface = Color(red: 0.075, green: 0.082, blue: 0.115)
    static let cardSurface = Color(red: 0.10, green: 0.11, blue: 0.15)
    static let accent = Color(red: 0.44, green: 0.56, blue: 0.99)
    static let accentGlow = Color(red: 0.58, green: 0.42, blue: 0.98)
    static let gold = Color(red: 0.98, green: 0.78, blue: 0.28)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.68)
    static let textTertiary = Color.white.opacity(0.42)
    static let hairline = Color.white.opacity(0.14)

    static let heroGradient = LinearGradient(
        stops: [
            .init(color: .clear, location: 0.0),
            .init(color: background.opacity(0.25), location: 0.45),
            .init(color: background.opacity(0.85), location: 0.78),
            .init(color: background, location: 1.0)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    static let accentGradient = LinearGradient(
        colors: [accent, accentGlow],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Glass Surface Modifiers

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
            )
    }
}

struct GlassPillModifier: ViewModifier {
    var isActive: Bool = false

    func body(content: Content) -> some View {
        content
            .background {
                if isActive {
                    Capsule().fill(Color.white)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay(
                Capsule()
                    .strokeBorder(
                        Color.white.opacity(isActive ? 0.0 : 0.18),
                        lineWidth: 0.8
                    )
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }

    func glassPill(isActive: Bool = false) -> some View {
        modifier(GlassPillModifier(isActive: isActive))
    }
}

// MARK: - Cinematic Async Poster Image

struct CinematicPosterView: View {
    let urlString: String?
    var cornerRadius: CGFloat = 14
    var aspectRatio: CGFloat? = nil

    var body: some View {
        Group {
            if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeInOut(duration: 0.28))) { phase in
                    switch phase {
                    case .empty:
                        placeholder
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        placeholder
                            .overlay(
                                Image(systemName: "film")
                                    .font(.title3)
                                    .foregroundStyle(AppleTVTheme.textTertiary)
                            )
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6)
        )
    }

    private var placeholder: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [AppleTVTheme.elevatedSurface, AppleTVTheme.cardSurface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }
}

// MARK: - Rating Badge

struct ScoreBadge: View {
    let score: Double

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "star.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(AppleTVTheme.gold)
            Text(String(format: "%.1f", score))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.6))
    }
}

// MARK: - Section Header

struct CinemaSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(AppleTVTheme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(AppleTVTheme.textSecondary)
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppleTVTheme.textSecondary)
                }
            }
        }
        .padding(.horizontal, 20)
    }
}
