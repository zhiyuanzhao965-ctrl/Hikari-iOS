import SwiftUI

// MARK: - Live Bangumi Search View

struct SearchView: View {
    @State private var query = ""
    @State private var results: [AnimeItem] = []
    @State private var isSearching = false
    @State private var selectedAnime: AnimeItem? = nil

    private let hotKeywords = [
        "葬送的芙莉莲", "咒术回战", "胆大党", "孤独摇滚",
        "进击的巨人", "命运石之门", "鬼灭之刃", "药屋少女的呢喃"
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AppleTVTheme.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        // Glass Search Bar
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(AppleTVTheme.textSecondary)
                            TextField("搜索番剧名称 / 原名...", text: $query)
                                .foregroundStyle(.white)
                                .submitLabel(.search)
                                .onSubmit {
                                    Task { await performSearch() }
                                }
                            if !query.isEmpty {
                                Button {
                                    query = ""
                                    results = []
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(AppleTVTheme.textTertiary)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .glassCard(cornerRadius: 16)
                        .padding(.horizontal, 20)

                        if isSearching {
                            HStack {
                                Spacer()
                                ProgressView().tint(.white)
                                Spacer()
                            }
                            .padding(.top, 40)
                        } else if results.isEmpty {
                            // Trending Suggestions
                            VStack(alignment: .leading, spacing: 14) {
                                Text("热门搜索")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 20)

                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 10)], spacing: 10) {
                                    ForEach(hotKeywords, id: \.self) { tag in
                                        Button {
                                            query = tag
                                            Task { await performSearch() }
                                        } label: {
                                            Text(tag)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(.white.opacity(0.9))
                                                .lineLimit(1)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 10)
                                                .padding(.horizontal, 10)
                                                .glassPill()
                                        }
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        } else {
                            // Results Poster Grid
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 108), spacing: 14)],
                                spacing: 18
                            ) {
                                ForEach(results) { anime in
                                    Button {
                                        selectedAnime = anime
                                    } label: {
                                        AnimePosterCard(anime: anime, width: 108, height: 154)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                        }

                        Spacer(minLength: 100)
                    }
                    .padding(.top, 12)
                }
            }
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(item: $selectedAnime) { anime in
                AnimeDetailView(anime: anime)
            }
        }
    }

    private func performSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        results = (try? await BangumiService.shared.searchAnime(keyword: trimmed)) ?? []
        isSearching = false
    }
}
