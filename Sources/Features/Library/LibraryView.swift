import SwiftUI

// MARK: - Library View (Favorites + Watch History + Offline Downloads)

struct LibraryView: View {
    enum Segment: String, CaseIterable, Identifiable {
        case favorites = "追番"
        case downloads = "离线缓存"
        case history = "观看历史"
        var id: String { rawValue }
    }

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    @State private var segment: Segment = .favorites
    @State private var selectedAnime: AnimeItem? = nil
    @State private var offlinePlayTarget: OfflineEpisodeRecord? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                AppleTVTheme.background.ignoresSafeArea()

                VStack(spacing: 16) {
                    // Glass Segmented Pills
                    HStack(spacing: 8) {
                        ForEach(Segment.allCases) { seg in
                            let isSelected = seg == segment
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    segment = seg
                                }
                            } label: {
                                Text(seg.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isSelected ? .black : .white.opacity(0.8))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .glassPill(isActive: isSelected)
                            }
                        }
                    }
                    .padding(.horizontal, 20)

                    ScrollView(showsIndicators: false) {
                        Group {
                            switch segment {
                            case .favorites:
                                favoritesContent
                            case .downloads:
                                downloadsContent
                            case .history:
                                historyContent
                            }
                        }
                        .padding(.horizontal, 20)

                        Spacer(minLength: 100)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle("片库")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(item: $selectedAnime) { anime in
                AnimeDetailView(anime: anime)
            }
            .fullScreenCover(item: $offlinePlayTarget) { rec in
                let anime = AnimeItem(
                    id: rec.animeID,
                    name: rec.animeTitle,
                    nameCN: rec.animeTitle,
                    summary: "",
                    airDate: "",
                    score: 0,
                    rank: nil,
                    totalEpisodes: 1,
                    posterURL: rec.posterURL,
                    largePosterURL: rec.posterURL,
                    tags: []
                )
                let ep = AnimeEpisode(
                    id: rec.animeID * 1000 + Int(rec.episodeSort),
                    sort: rec.episodeSort,
                    name: rec.episodeTitle,
                    nameCN: rec.episodeTitle,
                    airDate: "",
                    duration: "",
                    description: ""
                )
                PlayerView(anime: anime, episodes: [ep], initialEpisode: ep, startPosition: 0)
            }
        }
    }

    // MARK: - Favorites Grid

    @ViewBuilder
    private var favoritesContent: some View {
        if library.favorites.isEmpty {
            emptyState(icon: "heart", title: "还没有追番", subtitle: "在探索或详情页点击「追番」即可加入片库")
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 14)], spacing: 18) {
                ForEach(library.favorites) { anime in
                    Button {
                        selectedAnime = anime
                    } label: {
                        AnimePosterCard(anime: anime, width: 108, height: 154)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Offline Downloads List

    @ViewBuilder
    private var downloadsContent: some View {
        VStack(spacing: 14) {
            // Storage Summary Card
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("已占用缓存空间")
                        .font(.caption)
                        .foregroundStyle(AppleTVTheme.textSecondary)
                    Text(formattedBytes(downloads.totalCachedBytes))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                Spacer()
                if !downloads.records.isEmpty {
                    Button("清空全部") {
                        downloads.clearAllDownloads()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .glassPill()
                }
            }
            .padding(16)
            .glassCard(cornerRadius: 16)

            if downloads.records.isEmpty {
                emptyState(icon: "icloud.and.arrow.down", title: "暂无离线缓存", subtitle: "进入任意番剧详情页，点击分集右侧云图标即可离线缓存")
            } else {
                ForEach(downloads.records) { rec in
                    HStack(spacing: 12) {
                        CinematicPosterView(urlString: rec.posterURL, cornerRadius: 10)
                            .frame(width: 56, height: 78)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(rec.animeTitle)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("第 \(Int(rec.episodeSort)) 话 · \(rec.episodeTitle)")
                                .font(.caption)
                                .foregroundStyle(AppleTVTheme.textSecondary)
                                .lineLimit(1)

                            if rec.state == .downloading {
                                ProgressView(value: rec.progress)
                                    .tint(AppleTVTheme.accent)
                                Text("缓存中 \(Int(rec.progress * 100))% · \(rec.isHLS ? "HLS" : "MP4")")
                                    .font(.caption2)
                                    .foregroundStyle(AppleTVTheme.accent)
                            } else if rec.state == .completed {
                                Text("已缓存 · \(rec.formattedSize)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.green)
                            } else {
                                Text(rec.errorMessage ?? "已取消 / 失败")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()

                        if rec.state == .completed {
                            Button {
                                offlinePlayTarget = rec
                            } label: {
                                Image(systemName: "play.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }
                        }

                        Button {
                            downloads.deleteRecord(id: rec.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.6))
                                .padding(8)
                        }
                    }
                    .padding(12)
                    .glassCard(cornerRadius: 16)
                }
            }
        }
    }

    // MARK: - Watch History

    @ViewBuilder
    private var historyContent: some View {
        if library.watchHistory.isEmpty {
            emptyState(icon: "clock", title: "暂无观看历史", subtitle: "开始播放后会自动记录进度与上次使用的线路")
        } else {
            VStack(spacing: 12) {
                HStack {
                    Spacer()
                    Button("清空历史") {
                        library.clearHistory()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppleTVTheme.textSecondary)
                }

                ForEach(library.watchHistory) { entry in
                    Button {
                        selectedAnime = entry.anime
                    } label: {
                        HStack(spacing: 12) {
                            CinematicPosterView(urlString: entry.anime.bestPosterURL, cornerRadius: 10)
                                .frame(width: 56, height: 78)

                            VStack(alignment: .leading, spacing: 5) {
                                Text(entry.anime.displayTitle)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("看到第 \(Int(entry.episodeSort)) 话 · \(entry.sourceName)")
                                    .font(.caption)
                                    .foregroundStyle(AppleTVTheme.textSecondary)
                                ProgressView(value: entry.progress)
                                    .tint(.white)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(AppleTVTheme.textTertiary)
                        }
                        .padding(12)
                        .glassCard(cornerRadius: 16)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 38))
                .foregroundStyle(AppleTVTheme.textTertiary)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(AppleTVTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    private func formattedBytes(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useMB, .useGB]
        f.countStyle = .file
        return f.string(fromByteCount: bytes)
    }
}
