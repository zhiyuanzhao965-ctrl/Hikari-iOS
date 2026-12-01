import SwiftUI

// MARK: - Apple TV Floating Glass Tab Bar Root

struct RootTabView: View {
    enum Tab: Int, CaseIterable, Identifiable {
        case discover = 0
        case search = 1
        case cloud = 2
        case library = 3
        case settings = 4

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .discover: return "探索"
            case .search: return "搜索"
            case .cloud: return "云盘"
            case .library: return "片库"
            case .settings: return "线路"
            }
        }

        var icon: String {
            switch self {
            case .discover: return "sparkles.tv.fill"
            case .search: return "magnifyingglass"
            case .cloud: return "externaldrive.badge.icloud"
            case .library: return "square.stack.fill"
            case .settings: return "slider.horizontal.3"
            }
        }
    }

    @State private var selectedTab: Tab = .discover
    @Namespace private var tabNamespace

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .discover:
                    DiscoverView()
                case .search:
                    SearchView()
                case .cloud:
                    CloudDriveView()
                case .library:
                    LibraryView()
                case .settings:
                    SourcesSettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Apple TV Floating Translucent Glass Pill Tab Bar
            floatingTabBar
        }
        .preferredColorScheme(.dark)
    }

    private var floatingTabBar: some View {
        HStack(spacing: 2) {
            ForEach(Tab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 15, weight: .semibold))
                        if isSelected {
                            Text(tab.title)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                        }
                    }
                    .foregroundStyle(isSelected ? .black : .white.opacity(0.75))
                    .padding(.horizontal, isSelected ? 15 : 12)
                    .padding(.vertical, 10)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.white)
                                .matchedGeometryEffect(id: "ACTIVE_TAB", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
        )
        .shadow(color: .black.opacity(0.55), radius: 22, y: 10)
        .padding(.bottom, 10)
    }
}
