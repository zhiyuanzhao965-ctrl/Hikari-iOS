import SwiftUI

// MARK: - Apple TV Style Discover Home

struct DiscoverView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    @State private var calendarDays: [CalendarDay] = []
    @State private var selectedWeekdayID: Int = {
        let cal = Calendar.current.component(.weekday, from: Date())
        // Swift Sunday=1, Monday=2... -> Bangumi Monday=1...Sunday=7
        return cal == 1 ? 7 : cal - 1
    }()
    @State private var heroIndex = 0
    @State private var isLoading = true
    @State private var errorMessage: String? = nil

    @State private var selectedAnime: AnimeItem? = nil
    @State private var quickPlayTarget: (AnimeItem, AnimeEpisode, Double)? = nil

    private var allAiringAnime: [AnimeItem] {
        calendarDays.flatMap(\.items)
    }

    private var heroAnimeList: [AnimeItem] {
        let sorted = allAiringAnime
            .filter { $0.bestPosterURL != nil }
            .sorted { $0.score > $1.score }
        return Array(sorted.prefix(6))
    }

    private var selectedDayItems: [AnimeItem] {
        calendarDays.first(where: { $0.id == selectedWeekdayID })?.items ?? []
    }

    private var topRatedItems: [AnimeItem] {
        Array(allAiringAnime.sorted { $0.score > $1.score }.prefix(12))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppleTVTheme.background.ignoresSafeArea()

                if isLoading && calendarDays.isEmpty {
                    loadingView
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 30) {
                            // 1. Apple TV Full-Bleed Hero Carousel
                            if !heroAnimeList.isEmpty {
                                heroCarousel
                            }

                            // 2. Continue Watching Shelf
                            if !library.watchHistory.isEmpty {
                                continueWatchingSection
                            }

                            // 3. Weekly Airing Calendar with Glass Day Pills
                            weeklyCalendarSection

                            // 4. Top Rated Cinema Shelf
                            if !topRatedItems.isEmpty {
                                topRatedSection
                            }

                            Spacer(minLength: 100)
                        }
                    }
                    .ignoresSafeArea(edges: .top)
                    .refreshable {
                        await loadCalendar()
                    }
                }
            }
            .navigationDestination(item: $selectedAnime) { anime in
                AnimeDetailView(anime: anime)
            }
            .fullScreenCover(isPresented: Binding(
                get: { quickPlayTarget != nil },
                set: { if !$0 { quickPlayTarget = nil } }
            )) {
                if let target = quickPlayTarget {
                    PlayerView(
                        anime: target.0,
                        episodes: [target.1],
                        initialEpisode: target.1,
                        startPosition: target.2
                    )
                }
            }
            .task {
                if calendarDays.isEmpty {
                    await loadCalendar()
                }
            }
        }
    }

    // MARK: - Hero Carousel

    private var heroCarousel: some View {
        TabView(selection: $heroIndex) {
            ForEach(Array(heroAnimeList.enumerated()), id: \.element.id) { idx, anime in
                ZStack(alignment: .bottomLeading) {
                    CinematicPosterView(urlString: anime.bestPosterURL, cornerRadius: 0)
                        .frame(height: 500)
                        .overlay(AppleTVTheme.heroGradient)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text("本季精选")
                                .font(.caption2.weight(.bold))
                                .tracking(1.2)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(AppleTVTheme.accentGradient, in: Capsule())

                            if anime.score > 0 {
                                ScoreBadge(score: anime.score)
                            }

                            if !anime.airDate.isEmpty {
                                Text(anime.airDate)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(AppleTVTheme.textSecondary)
                            }
                        }

                        Text(anime.displayTitle)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .shadow(color: .black.opacity(0.6), radius: 8, y: 3)

                        if let sub = anime.subtitleTitle {
                            Text(sub)
                                .font(.subheadline)
                                .foregroundStyle(AppleTVTheme.textSecondary)
                                .lineLimit(1)
                        }

                        HStack(spacing: 12) {
                            Button {
                                selectedAnime = anime
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "play.fill")
                                    Text("立即观看")
                                }
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 13)
                                .background(Color.white, in: Capsule())
                            }

                            Button {
                                library.toggleFavorite(anime)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: library.isFavorite(anime.id) ? "checkmark" : "plus")
                                    Text(library.isFavorite(anime.id) ? "已追番" : "追番")
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 13)
                                .glassPill()
                            }
                        }
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 34)
                }
                .tag(idx)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
        .frame(height: 500)
    }

    // MARK: - Continue Watching

    private var continueWatchingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            CinemaSectionHeader(title: "继续观看", subtitle: "自动同步播放进度")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(library.watchHistory.prefix(10)) { entry in
                        Button {
                            let ep = AnimeEpisode(
                                id: entry.anime.id * 1000 + Int(entry.episodeSort),
                                sort: entry.episodeSort,
                                name: entry.episodeTitle,
                                nameCN: entry.episodeTitle,
                                airDate: "",
                                duration: "",
                                description: ""
                            )
                            quickPlayTarget = (entry.anime, ep, entry.positionSeconds)
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                CinematicPosterView(urlString: entry.anime.bestPosterURL, cornerRadius: 16)
                                    .frame(width: 240, height: 140)
                                    .overlay(
                                        LinearGradient(
                                            colors: [.clear, .black.opacity(0.85)],
                                            startPoint: .center,
                                            endPoint: .bottom
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    )

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(entry.anime.displayTitle)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("第 \(Int(entry.episodeSort)) 话 · \(entry.sourceName)")
                                        .font(.caption2)
                                        .foregroundStyle(AppleTVTheme.textSecondary)
                                        .lineLimit(1)

                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.white.opacity(0.25))
                                            Capsule().fill(Color.white)
                                                .frame(width: geo.size.width * entry.progress)
                                        }
                                    }
                                    .frame(height: 3.5)
                                }
                                .padding(12)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Weekly Calendar

    private var weeklyCalendarSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            CinemaSectionHeader(
                title: "每日放送",
                subtitle: "Bangumi 实时新番时间表"
            )

            // Day of Week Glass Pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(calendarDays) { day in
                        let isSelected = day.id == selectedWeekdayID
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedWeekdayID = day.id
                            }
                        } label: {
                            Text(day.weekdayCN)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSelected ? .black : .white.opacity(0.85))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .glassPill(isActive: isSelected)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }

            // Poster Shelf for Selected Day
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(selectedDayItems) { anime in
                        Button {
                            selectedAnime = anime
                        } label: {
                            AnimePosterCard(anime: anime)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Top Rated Shelf

    private var topRatedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            CinemaSectionHeader(title: "高分热播", subtitle: "本季口碑榜")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(topRatedItems) { anime in
                        Button {
                            selectedAnime = anime
                        } label: {
                            AnimePosterCard(anime: anime)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Loading View

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(.white)
                .scaleEffect(1.2)
            Text("正在获取本季番剧...")
                .font(.subheadline)
                .foregroundStyle(AppleTVTheme.textSecondary)
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red.opacity(0.8))
                Button("重新加载") {
                    Task { await loadCalendar() }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .glassPill()
            }
        }
    }

    private func loadCalendar() async {
        isLoading = true
        errorMessage = nil
        do {
            calendarDays = try await BangumiService.shared.fetchCalendar()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - Reusable Apple TV Poster Card

struct AnimePosterCard: View {
    let anime: AnimeItem
    var width: CGFloat = 132
    var height: CGFloat = 188

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                CinematicPosterView(urlString: anime.bestPosterURL, cornerRadius: 14)
                    .frame(width: width, height: height)
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 6)

                if anime.score > 0 {
                    ScoreBadge(score: anime.score)
                        .padding(7)
                }
            }

            Text(anime.displayTitle)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AppleTVTheme.textPrimary)
                .lineLimit(2)
                .frame(width: width, alignment: .leading)
        }
    }
}
