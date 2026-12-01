import SwiftUI

// MARK: - Apple TV Cinema Fullscreen Player

struct PlayerView: View {
    let anime: AnimeItem
    let episodes: [AnimeEpisode]
    let initialEpisode: AnimeEpisode
    var initialSource: SourceRule? = nil
    var startPosition: Double = 0

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    @StateObject private var playerController = VideoPlayerController()

    @State private var currentEpisode: AnimeEpisode
    @State private var activeSource: SourceRule?
    @State private var resolvedStream: ResolvedStream?
    @State private var isPlayingOffline = false
    @State private var isResolving = false
    @State private var resolveError: String? = nil

    @State private var danmakuItems: [DanmakuItem] = []
    @State private var showHUD = true
    @State private var hudHideTask: Task<Void, Never>? = nil

    // Gestures & feedback
    @State private var isSpeedBoosting = false
    @State private var seekPreviewTime: Double? = nil
    @State private var gestureFeedbackText: String? = nil

    // Sheets / Drawers
    @State private var showSourceSheet = false
    @State private var showDanmakuSheet = false
    @State private var showEpisodeSheet = false
    @State private var showSendDanmakuAlert = false
    @State private var draftDanmakuText = ""
    @State private var customDanmakuURLText = ""

    init(
        anime: AnimeItem,
        episodes: [AnimeEpisode],
        initialEpisode: AnimeEpisode,
        initialSource: SourceRule? = nil,
        startPosition: Double = 0
    ) {
        self.anime = anime
        self.episodes = episodes
        self.initialEpisode = initialEpisode
        self.initialSource = initialSource
        self.startPosition = startPosition
        _currentEpisode = State(initialValue: initialEpisode)
        _activeSource = State(initialValue: initialSource)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Video Surface
            PlayerLayerView(controller: playerController)
                .ignoresSafeArea()

            // Danmaku Layer
            DanmakuCanvasView(
                items: danmakuItems,
                currentTime: playerController.currentTime,
                settings: library.danmakuSettings
            )
            .ignoresSafeArea()

            // Interactive Gesture Layer
            gestureOverlay

            // Buffering / Resolving Indicator
            if isResolving || playerController.isBuffering {
                VStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.2)
                    Text(isResolving ? "正在解析片源..." : "缓冲中...")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .glassCard(cornerRadius: 16)
            }

            // Error Overlay
            if let errorMsg = resolveError ?? playerController.errorMessage {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title)
                        .foregroundStyle(AppleTVTheme.gold)
                    Text(errorMsg)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                    HStack(spacing: 12) {
                        Button("重试") {
                            Task { await loadEpisode(currentEpisode, preserveTime: playerController.currentTime) }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .glassPill(isActive: true)
                        .foregroundStyle(.black)

                        Button("切换线路") {
                            showSourceSheet = true
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .glassPill()
                        .foregroundStyle(.white)
                    }
                }
                .padding(24)
                .glassCard(cornerRadius: 20)
                .padding(.horizontal, 32)
            }

            // Speed Boost / Gesture Toast
            if isSpeedBoosting {
                VStack {
                    HStack(spacing: 6) {
                        Image(systemName: "forward.fill")
                        Text("2.0x 倍速播放中")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassPill()
                    .padding(.top, 56)
                    Spacer()
                }
            } else if let toast = gestureFeedbackText {
                Text(toast)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .glassCard(cornerRadius: 14)
            }

            // Glass HUD Controls
            if showHUD {
                hudOverlay
                    .transition(.opacity.animation(.easeInOut(duration: 0.2)))
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .task {
            if activeSource == nil {
                activeSource = library.activeSource
            }
            await loadEpisode(currentEpisode, preserveTime: startPosition)
        }
        .onDisappear {
            saveWatchProgress()
            playerController.stop()
            hudHideTask?.cancel()
        }
        .sheet(isPresented: $showSourceSheet) {
            inPlayerSourceSheet
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
        }
        .sheet(isPresented: $showDanmakuSheet) {
            danmakuSettingsSheet
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
        }
        .sheet(isPresented: $showEpisodeSheet) {
            episodePickerSheet
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
        }
        .alert("发送本地弹幕", isPresented: $showSendDanmakuAlert) {
            TextField("输入弹幕内容...", text: $draftDanmakuText)
            Button("发送") {
                let text = draftDanmakuText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    danmakuItems.append(
                        DanmakuItem(
                            time: playerController.currentTime + 0.15,
                            text: text,
                            mode: .scroll,
                            colorHex: 0x70A1FF
                        )
                    )
                    draftDanmakuText = ""
                }
            }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: - Gesture Layer

    private var gestureOverlay: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    playerController.togglePlayPause()
                    flashToast(playerController.isPlaying ? "播放" : "暂停")
                }
                .onTapGesture(count: 1) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showHUD.toggle()
                    }
                    if showHUD { scheduleAutoHideHUD() }
                }
                .onLongPressGesture(minimumDuration: 0.45, pressing: { pressing in
                    if pressing {
                        isSpeedBoosting = true
                        playerController.setRate(2.0)
                    } else if isSpeedBoosting {
                        isSpeedBoosting = false
                        playerController.setRate(1.0)
                    }
                }, perform: {})
                .gesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            if abs(dx) > abs(dy) {
                                let base = seekPreviewTime ?? playerController.currentTime
                                let delta = Double(dx / max(geo.size.width, 1)) * 120.0
                                let target = max(0, min(base + delta, max(playerController.duration, 1)))
                                gestureFeedbackText = "\(formatTime(target)) / \(formatTime(playerController.duration))"
                            } else if value.startLocation.x < geo.size.width * 0.45 {
                                let delta = -dy / 300.0
                                let newBrightness = min(max(UIScreen.main.brightness + delta * 0.08, 0.05), 1.0)
                                UIScreen.main.brightness = newBrightness
                                gestureFeedbackText = "亮度 \(Int(newBrightness * 100))%"
                            }
                        }
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            if abs(dx) > abs(dy) {
                                let delta = Double(dx / max(geo.size.width, 1)) * 120.0
                                playerController.seekBy(delta)
                            }
                            seekPreviewTime = nil
                            gestureFeedbackText = nil
                        }
                )
        }
    }

    // MARK: - Glass HUD Overlay

    private var hudOverlay: some View {
        VStack {
            // Top Bar
            HStack(spacing: 12) {
                Button {
                    saveWatchProgress()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .glassPill()
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(anime.displayTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text("第 \(currentEpisode.episodeNumberText) 话 · \(currentEpisode.displayTitle)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                        if isPlayingOffline {
                            Text("离线已缓存")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.35), in: Capsule())
                                .foregroundStyle(.green)
                        }
                    }
                }

                Spacer()

                // Quick Action Pills
                HStack(spacing: 8) {
                    Button {
                        showSourceSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                            Text(String(activeSource?.name.prefix(6) ?? "换源"))
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .glassPill()
                    }

                    Button {
                        showDanmakuSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: library.danmakuSettings.isEnabled ? "captions.bubble.fill" : "captions.bubble")
                            Text("弹幕")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(library.danmakuSettings.isEnabled ? .black : .white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .glassPill(isActive: library.danmakuSettings.isEnabled)
                    }

                    if playerController.isPiPPossible {
                        Button {
                            playerController.togglePiP()
                        } label: {
                            Image(systemName: "pip.enter")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .glassPill()
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 22)
            .background(
                LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .top)
            )

            Spacer()

            // Bottom Control Deck
            VStack(spacing: 12) {
                // Scrubber Bar
                HStack(spacing: 10) {
                    Text(formatTime(playerController.currentTime))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 48, alignment: .leading)

                    Slider(
                        value: Binding(
                            get: { playerController.currentTime },
                            set: { playerController.seek(to: $0) }
                        ),
                        in: 0...max(playerController.duration, 1)
                    )
                    .tint(.white)

                    Text(formatTime(playerController.duration))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 48, alignment: .trailing)
                }

                // Transport & Cinema Tools
                HStack(spacing: 14) {
                    Button {
                        playerController.seekBy(-10)
                    } label: {
                        Image(systemName: "gobackward.10")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    Button {
                        playerController.togglePlayPause()
                        scheduleAutoHideHUD()
                    } label: {
                        Image(systemName: playerController.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 44, height: 44)
                            .background(Color.white, in: Circle())
                    }

                    Button {
                        playerController.seekBy(10)
                    } label: {
                        Image(systemName: "goforward.10")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    if let nextEp = nextEpisode {
                        Button {
                            Task { await loadEpisode(nextEp, preserveTime: 0) }
                        } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }

                    Spacer()

                    // Send Danmaku
                    Button {
                        showSendDanmakuAlert = true
                    } label: {
                        Image(systemName: "plus.bubble")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .glassPill()
                    }

                    // Speed Picker
                    Menu {
                        ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                            Button {
                                playerController.setRate(Float(rate))
                            } label: {
                                Label(
                                    String(format: "%.2gx", rate),
                                    systemImage: abs(Double(playerController.playbackRate) - rate) < 0.01 ? "checkmark" : ""
                                )
                            }
                        }
                    } label: {
                        Text(String(format: "%.2gx", playerController.playbackRate))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .glassPill()
                    }

                    // Aspect Fill Toggle
                    Button {
                        playerController.isFillMode.toggle()
                    } label: {
                        Image(systemName: playerController.isFillMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 30)
                            .glassPill()
                    }

                    // Episodes Drawer
                    Button {
                        showEpisodeSheet = true
                    } label: {
                        Text("选集")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .glassPill()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 22)
            .background(
                LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
            )
        }
    }

    // MARK: - In-Player Source Switcher Sheet

    private var inPlayerSourceSheet: some View {
        NavigationStack {
            List {
                if downloads.localPlayableURL(for: anime.id, episodeSort: currentEpisode.sort) != nil {
                    Section("离线缓存") {
                        Button {
                            showSourceSheet = false
                            Task { await loadEpisode(currentEpisode, preserveTime: playerController.currentTime, preferOffline: true) }
                        } label: {
                            HStack {
                                Label("本地已缓存文件", systemImage: "arrow.down.circle.fill")
                                    .foregroundStyle(.green)
                                Spacer()
                                if isPlayingOffline {
                                    Image(systemName: "checkmark").foregroundStyle(AppleTVTheme.accent)
                                }
                            }
                        }
                    }
                }

                Section("切换播放线路（自动保留当前进度）") {
                    ForEach(library.enabledSources) { source in
                        Button {
                            activeSource = source
                            library.selectSource(source.id)
                            showSourceSheet = false
                            Task {
                                await loadEpisode(
                                    currentEpisode,
                                    preserveTime: playerController.currentTime,
                                    preferOffline: false
                                )
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.name)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Text(source.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(AppleTVTheme.textSecondary)
                                }
                                Spacer()
                                Text(source.qualityLabel)
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.12), in: Capsule())
                                if !isPlayingOffline && activeSource?.id == source.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(AppleTVTheme.accent)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("切换片源")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Danmaku Control Panel Sheet

    private var danmakuSettingsSheet: some View {
        NavigationStack {
            Form {
                Section("弹幕显示") {
                    Toggle("开启弹幕", isOn: $library.danmakuSettings.isEnabled)
                    Toggle("显示顶部 / 底部固定弹幕", isOn: $library.danmakuSettings.showTopBottom)

                    VStack(alignment: .leading) {
                        HStack {
                            Text("不透明度")
                            Spacer()
                            Text("\(Int(library.danmakuSettings.opacity * 100))%")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $library.danmakuSettings.opacity, in: 0.2...1.0)
                    }

                    VStack(alignment: .leading) {
                        HStack {
                            Text("字体大小")
                            Spacer()
                            Text("\(Int(library.danmakuSettings.fontSize)) pt")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $library.danmakuSettings.fontSize, in: 12...28, step: 1)
                    }

                    VStack(alignment: .leading) {
                        HStack {
                            Text("弹幕速度（越低越快）")
                            Spacer()
                            Text(String(format: "%.1fs", library.danmakuSettings.speedSeconds))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $library.danmakuSettings.speedSeconds, in: 4.0...12.0, step: 0.5)
                    }

                    VStack(alignment: .leading) {
                        HStack {
                            Text("显示区域")
                            Spacer()
                            Text("\(Int(library.danmakuSettings.displayAreaFraction * 100))%")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $library.danmakuSettings.displayAreaFraction, in: 0.25...1.0, step: 0.05)
                    }
                }

                Section("加载外部弹幕 (XML / JSON)") {
                    TextField("粘贴弹幕 XML 或 DandanPlay JSON 链接", text: $customDanmakuURLText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("加载此弹幕源") {
                        if let url = URL(string: customDanmakuURLText.trimmingCharacters(in: .whitespacesAndNewlines)) {
                            Task {
                                danmakuItems = await DanmakuService.shared.loadDanmaku(
                                    from: url,
                                    animeTitle: anime.displayTitle,
                                    episodeNumber: max(1, Int(currentEpisode.sort))
                                )
                                showDanmakuSheet = false
                            }
                        }
                    }
                    .disabled(customDanmakuURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: library.danmakuSettings) { _, _ in
                library.saveDanmakuSettings()
            }
            .navigationTitle("弹幕设置 (\(danmakuItems.count) 条)")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Episode Picker Sheet

    private var episodePickerSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 10)], spacing: 10) {
                    ForEach(episodes) { ep in
                        let isCurrent = ep.id == currentEpisode.id
                        let isCached = downloads.localPlayableURL(for: anime.id, episodeSort: ep.sort) != nil
                        Button {
                            showEpisodeSheet = false
                            Task { await loadEpisode(ep, preserveTime: 0) }
                        } label: {
                            VStack(spacing: 4) {
                                Text(ep.episodeNumberText)
                                    .font(.headline.monospacedDigit())
                                if isCached {
                                    Image(systemName: "arrow.down.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.green)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                isCurrent ? AnyShapeStyle(AppleTVTheme.accentGradient) : AnyShapeStyle(Color.white.opacity(0.1)),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .foregroundStyle(.white)
                        }
                    }
                }
                .padding(18)
            }
            .navigationTitle("选集 (\(episodes.count))")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Playback Helpers

    private var nextEpisode: AnimeEpisode? {
        guard let idx = episodes.firstIndex(where: { $0.id == currentEpisode.id }),
              idx + 1 < episodes.count else { return nil }
        return episodes[idx + 1]
    }

    private func loadEpisode(_ episode: AnimeEpisode, preserveTime: Double, preferOffline: Bool = true) async {
        saveWatchProgress()
        currentEpisode = episode
        resolveError = nil
        isResolving = true

        // 1. Check offline local cache first
        if preferOffline,
           let localURL = downloads.localPlayableURL(for: anime.id, episodeSort: episode.sort) {
            isPlayingOffline = true
            isResolving = false
            playerController.load(url: localURL, seekTo: preserveTime)
            danmakuItems = await DanmakuService.shared.loadDanmaku(
                from: nil,
                animeTitle: anime.displayTitle,
                episodeNumber: max(1, Int(episode.sort))
            )
            scheduleAutoHideHUD()
            return
        }

        // 2. Resolve from selected source rule
        isPlayingOffline = false
        guard let rule = activeSource ?? library.activeSource else {
            isResolving = false
            resolveError = "尚未启用任何播放源，请在「源与设置」中添加或启用线路。"
            return
        }
        activeSource = rule

        do {
            let stream = try await SourceEngine.shared.resolveStream(for: anime, episode: episode, rule: rule)
            resolvedStream = stream
            isResolving = false
            playerController.load(url: stream.streamURL, headers: stream.headers, seekTo: preserveTime)

            danmakuItems = await DanmakuService.shared.loadDanmaku(
                from: stream.danmakuURL,
                animeTitle: anime.displayTitle,
                episodeNumber: max(1, Int(episode.sort))
            )
            scheduleAutoHideHUD()
        } catch {
            isResolving = false
            resolveError = "线路「\(rule.name)」解析失败：\(error.localizedDescription)"
        }
    }

    private func saveWatchProgress() {
        guard let source = activeSource ?? library.activeSource,
              playerController.currentTime > 2 else { return }
        library.recordProgress(
            anime: anime,
            episode: currentEpisode,
            source: source,
            positionSeconds: playerController.currentTime,
            durationSeconds: max(playerController.duration, 1)
        )
    }

    private func scheduleAutoHideHUD() {
        hudHideTask?.cancel()
        hudHideTask = Task {
            try? await Task.sleep(for: .seconds(4.2))
            if !Task.isCancelled && playerController.isPlaying {
                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        showHUD = false
                    }
                }
            }
        }
    }

    private func flashToast(_ text: String) {
        gestureFeedbackText = text
        Task {
            try? await Task.sleep(for: .seconds(1.0))
            if gestureFeedbackText == text {
                gestureFeedbackText = nil
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
