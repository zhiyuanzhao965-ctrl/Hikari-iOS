import SwiftUI

// MARK: - Apple TV Style Cloud Drive & Media Server Browser (Alist / WebDAV / Emby / Jellyfin)

struct CloudDriveView: View {
    @EnvironmentObject private var library: LibraryStore

    @State private var showAddServerSheet = false
    @State private var selectedServer: CloudServerConfig? = nil

    // Add Server Form
    @State private var formName = ""
    @State private var formType: CloudServerType = .alist
    @State private var formURL = ""
    @State private var formUsername = ""
    @State private var formPassword = ""
    @State private var formToken = ""
    @State private var formRootPath = "/"

    var body: some View {
        NavigationStack {
            ZStack {
                AppleTVTheme.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        // Quick Add Banner
                        Button {
                            showAddServerSheet = true
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "externaldrive.badge.plus")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                                    .frame(width: 48, height: 48)
                                    .background(AppleTVTheme.accentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("连接云盘或媒体库")
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Text("支持 Alist（阿里云盘/夸克/115/OneDrive）、WebDAV、Emby、Jellyfin")
                                        .font(.caption)
                                        .foregroundStyle(AppleTVTheme.textSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(AppleTVTheme.accent)
                            }
                            .padding(16)
                            .glassCard(cornerRadius: 18)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 20)

                        if library.cloudServers.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "icloud")
                                    .font(.system(size: 44))
                                    .foregroundStyle(AppleTVTheme.textTertiary)
                                Text("尚未添加任何云盘")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Text("添加后即可像 Apple TV 一样浏览云盘番剧，支持原生播放、弹幕与离线缓存。")
                                    .font(.caption)
                                    .foregroundStyle(AppleTVTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 36)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 52)
                        } else {
                            VStack(spacing: 12) {
                                ForEach(library.cloudServers) { server in
                                    Button {
                                        selectedServer = server
                                    } label: {
                                        HStack(spacing: 14) {
                                            Image(systemName: server.type.iconName)
                                                .font(.title2)
                                                .foregroundStyle(AppleTVTheme.accent)
                                                .frame(width: 46, height: 46)
                                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(spacing: 6) {
                                                    Text(server.name)
                                                        .font(.headline)
                                                        .foregroundStyle(.white)
                                                    Text(server.type.displayName)
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 7)
                                                        .padding(.vertical, 2)
                                                        .background(Color.white.opacity(0.12), in: Capsule())
                                                        .foregroundStyle(.white.opacity(0.85))
                                                }
                                                Text(server.normalizedBaseURL)
                                                    .font(.caption)
                                                    .foregroundStyle(AppleTVTheme.textSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption)
                                                .foregroundStyle(AppleTVTheme.textTertiary)
                                        }
                                        .padding(14)
                                        .glassCard(cornerRadius: 16)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            library.deleteCloudServer(id: server.id)
                                        } label: {
                                            Label("删除此云盘", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }

                        Spacer(minLength: 100)
                    }
                    .padding(.top, 12)
                }
            }
            .navigationTitle("云盘")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(item: $selectedServer) { server in
                CloudFolderBrowserView(server: server, path: server.rootPath, folderTitle: server.name)
            }
            .sheet(isPresented: $showAddServerSheet) {
                addServerSheet
            }
        }
    }

    private var addServerSheet: some View {
        NavigationStack {
            Form {
                Section("云盘类型") {
                    Picker("协议 / 平台", selection: $formType) {
                        ForEach(CloudServerType.allCases) { t in
                            Text(t.displayName).tag(t)
                        }
                    }
                    TextField("显示名称（如：我的 Alist / 家用 NAS）", text: $formName)
                }

                Section("服务器地址") {
                    TextField(
                        formType == .alist ? "https://alist.example.com" : "https://server.example.com:8096",
                        text: $formURL
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                    if formType == .alist || formType == .webdav {
                        TextField("起始目录（默认 /）", text: $formRootPath)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }

                Section("鉴权信息（公开 Alist 可留空）") {
                    TextField("用户名", text: $formUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("密码", text: $formPassword)
                    if formType == .alist || formType == .emby || formType == .jellyfin {
                        TextField("API Token（可选，优先使用）", text: $formToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
            }
            .navigationTitle("添加云盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showAddServerSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cfg = CloudServerConfig(
                            name: formName.isEmpty ? formType.displayName : formName,
                            type: formType,
                            serverURL: formURL,
                            username: formUsername,
                            password: formPassword,
                            apiToken: formToken,
                            rootPath: formRootPath.isEmpty ? "/" : formRootPath
                        )
                        library.addCloudServer(cfg)
                        formName = ""
                        formURL = ""
                        formUsername = ""
                        formPassword = ""
                        formToken = ""
                        formRootPath = "/"
                        showAddServerSheet = false
                    }
                    .disabled(formURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - Recursive Cloud Folder Browser & Direct Cinema Player Launcher

struct CloudFolderBrowserView: View {
    let server: CloudServerConfig
    let path: String
    let folderTitle: String

    @EnvironmentObject private var downloads: DownloadManager

    @State private var items: [CloudMediaItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    @State private var activePlayTarget: CloudPlayPayload? = nil
    @State private var toastMessage: String? = nil

    struct CloudPlayPayload: Identifiable {
        let id = UUID()
        let anime: AnimeItem
        let episode: AnimeEpisode
        let source: SourceRule
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppleTVTheme.background.ignoresSafeArea()

            if isLoading {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("正在读取云盘目录...")
                        .font(.caption)
                        .foregroundStyle(AppleTVTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(AppleTVTheme.gold)
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    Button("重试") {
                        Task { await loadDirectory() }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 9)
                    .glassPill()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(items) { item in
                            if item.isDirectory {
                                NavigationLink {
                                    CloudFolderBrowserView(server: server, path: item.path, folderTitle: item.name)
                                } label: {
                                    cloudItemRow(item)
                                }
                                .buttonStyle(.plain)
                            } else {
                                HStack(spacing: 10) {
                                    Button {
                                        Task { await playCloudItem(item) }
                                    } label: {
                                        cloudItemRow(item)
                                    }
                                    .buttonStyle(.plain)

                                    if item.isVideoFile || server.type == .emby || server.type == .jellyfin {
                                        Button {
                                            Task { await cacheCloudItem(item) }
                                        } label: {
                                            Image(systemName: "icloud.and.arrow.down")
                                                .font(.system(size: 18))
                                                .foregroundStyle(.white.opacity(0.85))
                                                .frame(width: 40, height: 40)
                                                .glassPill()
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 100)
                }
            }

            if let toastMessage {
                Text(toastMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassPill()
                    .padding(.top, 12)
            }
        }
        .navigationTitle(folderTitle)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $activePlayTarget) { payload in
            PlayerView(
                anime: payload.anime,
                episodes: [payload.episode],
                initialEpisode: payload.episode,
                initialSource: payload.source,
                startPosition: 0
            )
        }
        .task {
            await loadDirectory()
        }
    }

    private func cloudItemRow(_ item: CloudMediaItem) -> some View {
        HStack(spacing: 12) {
            if let thumb = item.thumbnailURL {
                CinematicPosterView(urlString: thumb, cornerRadius: 10)
                    .frame(width: 48, height: 64)
            } else {
                Image(systemName: item.isDirectory ? "folder.fill" : (item.isVideoFile ? "play.rectangle.fill" : "doc.fill"))
                    .font(.title3)
                    .foregroundStyle(item.isDirectory ? AppleTVTheme.gold : AppleTVTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if !item.formattedSize.isEmpty {
                    Text(item.formattedSize)
                        .font(.caption2)
                        .foregroundStyle(AppleTVTheme.textSecondary)
                }
            }

            Spacer()

            if item.isDirectory {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(AppleTVTheme.textTertiary)
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 16)
    }

    private func loadDirectory() async {
        isLoading = true
        errorMessage = nil
        do {
            items = try await CloudDriveService.shared.listItems(server: server, path: path)
        } catch {
            errorMessage = "读取失败：\(error.localizedDescription)"
        }
        isLoading = false
    }

    private func playCloudItem(_ item: CloudMediaItem) async {
        do {
            let resolved = try await CloudDriveService.shared.resolvePlayableURL(server: server, item: item)
            let animeID = abs(item.id.hashValue % 10_000_000)
            let anime = AnimeItem(
                id: animeID,
                name: item.name,
                nameCN: item.name,
                summary: "",
                airDate: "",
                score: 0,
                rank: nil,
                totalEpisodes: 1,
                posterURL: item.thumbnailURL,
                largePosterURL: item.thumbnailURL,
                tags: []
            )
            let ep = AnimeEpisode(
                id: animeID + 1,
                sort: 1,
                name: item.name,
                nameCN: item.name,
                airDate: "",
                duration: "",
                description: ""
            )
            let directSource = SourceRule(
                id: "cloud_\(server.id.uuidString)",
                name: server.name,
                subtitle: server.type.displayName,
                type: .directStream,
                baseURL: server.normalizedBaseURL,
                searchURLTemplate: nil,
                streamURLTemplate: resolved.url.absoluteString,
                streamRegex: nil,
                danmakuURLTemplate: nil,
                headers: resolved.headers,
                isEnabled: true,
                qualityLabel: "云盘原画"
            )
            activePlayTarget = CloudPlayPayload(anime: anime, episode: ep, source: directSource)
        } catch {
            showToast("无法获取直链：\(error.localizedDescription)")
        }
    }

    private func cacheCloudItem(_ item: CloudMediaItem) async {
        do {
            let resolved = try await CloudDriveService.shared.resolvePlayableURL(server: server, item: item)
            let animeID = abs(item.id.hashValue % 10_000_000)
            let anime = AnimeItem(
                id: animeID,
                name: item.name,
                nameCN: item.name,
                summary: "",
                airDate: "",
                score: 0,
                rank: nil,
                totalEpisodes: 1,
                posterURL: item.thumbnailURL,
                largePosterURL: item.thumbnailURL,
                tags: []
            )
            let ep = AnimeEpisode(
                id: animeID + 1,
                sort: 1,
                name: item.name,
                nameCN: item.name,
                airDate: "",
                duration: "",
                description: ""
            )
            let isHLS = resolved.url.absoluteString.lowercased().contains(".m3u8")
            let stream = ResolvedStream(
                id: item.id,
                sourceID: server.id.uuidString,
                sourceName: server.name,
                qualityLabel: "云盘原画",
                streamURL: resolved.url,
                headers: resolved.headers,
                isHLS: isHLS,
                danmakuURL: nil
            )
            downloads.startDownload(anime: anime, episode: ep, stream: stream)
            showToast("已加入离线缓存：\(item.name)")
        } catch {
            showToast("缓存失败：\(error.localizedDescription)")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toastMessage = text }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation {
                if toastMessage == text { toastMessage = nil }
            }
        }
    }
}
