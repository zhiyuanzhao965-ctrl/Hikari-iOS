import SwiftUI

// MARK: - Apple TV Style Anime Detail View (Source Switcher + Episodes + Offline Cache)

struct AnimeDetailView: View {
    let anime: AnimeItem

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    @State private var detail: AnimeItem? = nil
    @State private var episodes: [AnimeEpisode] = []
    @State private var isLoading = true
    @State private var expandSummary = false
    @State private var activeSource: SourceRule? = nil

    @State private var playPayload: PlayPayload? = nil
    @State private var cacheToast: String? = nil

    struct PlayPayload: Identifiable {
        let id = UUID()
        let episode: AnimeEpisode
        let startPosition: Double
    }

    private var displayedAnime: AnimeItem {
        detail ?? anime
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppleTVTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    // 1. Cinematic Hero Backdrop
                    heroHeader

                    VStack(alignment: .leading, spacing: 22) {
                        // 2. Primary Action Bar
                        actionButtonsRow

                        // 3. Synopsis
                        if !displayedAnime.summary.isEmpty {
                            synopsisSection
                        }

                        // 4. Multi-Source Switcher Pills
                        sourceSwitcherSection

                        // 5. Episodes & Offline Cache List
                        episodesSection
                    }
                    .padding(.horizontal, 20)

                    Spacer(minLength: 90)
                }
            }
            .ignoresSafeArea(edges: .top)

            if let toast = cacheToast {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassPill()
                    .padding(.top, 60)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .fullScreenCover(item: $playPayload) { payload in
            PlayerView(
                anime: displayedAnime,
                episodes: episodes.isEmpty ? [payload.episode] : episodes,
                initialEpisode: payload.episode,
                initialSource: activeSource ?? library.activeSource,
                startPosition: payload.startPosition
            )
        }
        .task {
            activeSource = library.activeSource
            await loadDetailsAndEpisodes()
        }
    }

    // MARK: - Hero Header

    private var heroHeader: some View {
        ZStack(alignment: .bottomLeading) {
            CinematicPosterView(urlString: displayedAnime.bestPosterURL, cornerRadius: 0)
                .frame(height: 430)
                .overlay(AppleTVTheme.heroGradient)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    if displayedAnime.score > 0 {
                        ScoreBadge(score: displayedAnime.score)
                    }
                    if !displayedAnime.airDate.isEmpty {
                        Text(displayedAnime.airDate)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.8))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .glassPill()
                    }
                    Text("\(max(episodes.count, displayedAnime.totalEpisodes)) 话")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .glassPill()
                }

                Text(displayedAnime.displayTitle)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 2)

                if let sub = displayedAnime.subtitleTitle {
                    Text(sub)
                        .font(.subheadline)
                        .foregroundStyle(AppleTVTheme.textSecondary)
                }

                if !displayedAnime.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(displayedAnime.tags, id: \.self) { tag in
                                Text(tag)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Primary Buttons

    private var actionButtonsRow: some View {
        let history = library.historyEntry(for: displayedAnime.id)
        let resumeEpisode: AnimeEpisode? = {
            if let history, let found = episodes.first(where: { $0.sort == history.episodeSort }) {
                return found
            }
            return episodes.first
        }()

        return HStack(spacing: 12) {
            Button {
                if let ep = resumeEpisode {
                    let pos = (history?.episodeSort == ep.sort) ? (history?.positionSeconds ?? 0) : 0
                    playPayload = PlayPayload(episode: ep, startPosition: pos)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                    Text(history != nil ? "继续第 \(Int(history!.episodeSort)) 话" : "立即播放")
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.white, in: Capsule())
            }
            .disabled(resumeEpisode == nil)

            Button {
                library.toggleFavorite(displayedAnime)
            } label: {
                Image(systemName: library.isFavorite(displayedAnime.id) ? "heart.fill" : "heart")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(library.isFavorite(displayedAnime.id) ? .pink : .white)
                    .frame(width: 50, height: 50)
                    .glassPill()
            }
        }
    }

    // MARK: - Synopsis

    private var synopsisSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(displayedAnime.summary)
                .font(.subheadline)
                .foregroundStyle(AppleTVTheme.textSecondary)
                .lineLimit(expandSummary ? nil : 3)
                .lineSpacing(4)
            Button(expandSummary ? "收起简介" : "展开全部") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expandSummary.toggle()
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppleTVTheme.accent)
        }
    }

    // MARK: - Source Switcher

    private var sourceSwitcherSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("播放源线路", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Text("共 \(library.enabledSources.count) 条可用")
                    .font(.caption)
                    .foregroundStyle(AppleTVTheme.textSecondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(library.enabledSources) { source in
                        let isSelected = (activeSource?.id ?? library.selectedSourceID) == source.id
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                activeSource = source
                                library.selectSource(source.id)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(isSelected ? Color.black : AppleTVTheme.accent)
                                    .frame(width: 6, height: 6)
                                Text(source.name)
                                    .font(.subheadline.weight(.semibold))
                                Text(source.qualityLabel)
                                    .font(.caption2.weight(.medium))
                                    .opacity(0.75)
                            }
                            .foregroundStyle(isSelected ? .black : .white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .glassPill(isActive: isSelected)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Episodes & Offline Cache

    private var episodesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("剧集列表")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if isLoading {
                    ProgressView().tint(.white).scaleEffect(0.8)
                } else {
                    Text("点击右侧云图标可离线缓存")
                        .font(.caption)
                        .foregroundStyle(AppleTVTheme.textTertiary)
                }
            }

            VStack(spacing: 10) {
                ForEach(episodes) { ep in
                    episodeRow(ep)
                }
            }
        }
    }

    private func episodeRow(_ ep: AnimeEpisode) -> some View {
        let dlRecord = downloads.record(for: displayedAnime.id, episodeSort: ep.sort)

        return HStack(spacing: 14) {
            // Play Tap Area
            Button {
                playPayload = PlayPayload(episode: ep, startPosition: 0)
            } label: {
                HStack(spacing: 12) {
                    Text(ep.episodeNumberText)
                        .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(ep.displayTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        HStack(spacing: 8) {
                            if !ep.duration.isEmpty {
                                Text(ep.duration)
                            }
                            if !ep.airDate.isEmpty {
                                Text(ep.airDate)
                            }
                            if dlRecord?.state == .completed {
                                Text("已离线缓存")
                                    .foregroundStyle(.green)
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(AppleTVTheme.textSecondary)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            // Offline Cache Action Button
            cacheButton(for: ep, record: dlRecord)
        }
        .padding(12)
        .glassCard(cornerRadius: 16)
    }

    @ViewBuilder
    private func cacheButton(for ep: AnimeEpisode, record: OfflineEpisodeRecord?) -> some View {
        if let record {
            switch record.state {
            case .downloading, .queued:
                Button {
                    downloads.cancelDownload(id: record.id)
                } label: {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 2.5)
                        Circle()
                            .trim(from: 0, to: max(0.05, record.progress))
                            .stroke(AppleTVTheme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(record.progress * 100))%")
                            .font(.system(size: 9, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .frame(width: 34, height: 34)
                }

            case .completed:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.green)

            case .failed, .cancelled:
                Button {
                    Task { await triggerDownload(for: ep) }
                } label: {
                    Image(systemName: "arrow.clockwise.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(AppleTVTheme.gold)
                }
            }
        } else {
            Button {
                Task { await triggerDownload(for: ep) }
            } label: {
                Image(systemName: "icloud.and.arrow.down")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 34, height: 34)
            }
        }
    }

    // MARK: - Data & Download Actions

    private func loadDetailsAndEpisodes() async {
        isLoading = true
        async let detailTask = try? BangumiService.shared.fetchSubjectDetail(id: anime.id)
        async let epsTask = try? BangumiService.shared.fetchEpisodes(subjectID: anime.id)
        let (fetchedDetail, fetchedEps) = await (detailTask, epsTask)
        if let fetchedDetail {
            detail = fetchedDetail
        }
        if let fetchedEps {
            episodes = fetchedEps
        }
        isLoading = false
    }

    private func triggerDownload(for ep: AnimeEpisode) async {
        guard let rule = activeSource ?? library.activeSource else {
            showToast("请先启用至少一条播放源")
            return
        }
        do {
            let stream = try await SourceEngine.shared.resolveStream(for: displayedAnime, episode: ep, rule: rule)
            downloads.startDownload(anime: displayedAnime, episode: ep, stream: stream)
            showToast("已开始缓存 第 \(ep.episodeNumberText) 话 (\(stream.isHLS ? "HLS" : "MP4"))")
        } catch {
            showToast("解析失败，无法缓存：\(error.localizedDescription)")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { cacheToast = text }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation {
                if cacheToast == text { cacheToast = nil }
            }
        }
    }
}
