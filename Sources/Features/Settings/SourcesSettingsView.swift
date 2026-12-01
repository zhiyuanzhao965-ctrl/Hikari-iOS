import SwiftUI

// MARK: - Sources, Kazumi Repositories, Danmaku & App Settings View

struct SourcesSettingsView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    @State private var showImportJSONSheet = false
    @State private var showQuickAddSheet = false
    @State private var showAddRepoSheet = false
    @State private var jsonInput = KazumiRule.sampleTemplate
    @State private var importMessage: String? = nil
    @State private var repoStatusMessage: String? = nil

    // Add Kazumi Repo Form
    @State private var repoName = ""
    @State private var repoIndexURL = ""
    @State private var repoAutoSync = true

    // Quick add form state
    @State private var newName = ""
    @State private var newSubtitle = "自定义 M3U8 / MP4 线路"
    @State private var newStreamTemplate = ""
    @State private var newDanmakuTemplate = ""
    @State private var newQuality = "1080P"
    @State private var newType: SourceRuleType = .directStream

    var body: some View {
        NavigationStack {
            ZStack {
                AppleTVTheme.background.ignoresSafeArea()

                List {
                    // Section 1: Kazumi Rule Repositories (Auto-Sync on Launch)
                    Section {
                        ForEach(library.ruleRepositories) { repo in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(repo.name)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Text(repo.indexURL)
                                        .font(.caption2)
                                        .foregroundStyle(AppleTVTheme.textSecondary)
                                        .lineLimit(1)
                                    HStack(spacing: 8) {
                                        Text(repo.autoSyncOnLaunch ? "启动自动同步" : "手动同步")
                                            .font(.caption2)
                                            .foregroundStyle(AppleTVTheme.accent)
                                        if repo.lastRuleCount > 0 {
                                            Text("已同步 \(repo.lastRuleCount) 条规则")
                                                .font(.caption2)
                                                .foregroundStyle(.green)
                                        }
                                    }
                                }
                                Spacer()
                                Button {
                                    Task {
                                        repoStatusMessage = "正在同步 \(repo.name)..."
                                        do {
                                            let count = try await library.syncRepository(repo)
                                            repoStatusMessage = "同步成功：导入/更新了 \(count) 条 Kazumi 规则！"
                                        } catch {
                                            repoStatusMessage = "同步失败：\(error.localizedDescription)"
                                        }
                                    }
                                } label: {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(8)
                                        .glassPill()
                                }
                                .buttonStyle(.plain)
                            }
                            .listRowBackground(AppleTVTheme.elevatedSurface)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    library.deleteRepository(id: repo.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }

                        if let repoStatusMessage {
                            Text(repoStatusMessage)
                                .font(.caption)
                                .foregroundStyle(repoStatusMessage.contains("成功") ? .green : AppleTVTheme.gold)
                                .listRowBackground(AppleTVTheme.elevatedSurface)
                        }

                        Button {
                            showAddRepoSheet = true
                        } label: {
                            Label("添加 Kazumi 规则仓库（启动自动拉源）", systemImage: "shippingbox.fill")
                                .foregroundStyle(AppleTVTheme.accent)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)
                    } header: {
                        Text("Kazumi 规则仓库订阅")
                    } footer: {
                        Text("填入兼容 Kazumi 的规则仓库 index.json 链接后，每次启动 App 会自动同步并更新全部规则。")
                    }

                    // Section 2: Installed Sources & Kazumi Rules
                    Section {
                        ForEach(library.sources) { source in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(source.name)
                                            .font(.headline)
                                            .foregroundStyle(.white)
                                        Text(source.qualityLabel)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Color.white.opacity(0.12), in: Capsule())
                                    }
                                    Text(source.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(AppleTVTheme.textSecondary)
                                        .lineLimit(1)
                                    Text(source.type.displayName)
                                        .font(.caption2)
                                        .foregroundStyle(AppleTVTheme.accent)
                                }

                                Spacer()

                                Toggle("", isOn: Binding(
                                    get: { source.isEnabled },
                                    set: { _ in library.toggleSourceEnabled(id: source.id) }
                                ))
                                .labelsHidden()
                                .tint(AppleTVTheme.accent)
                            }
                            .listRowBackground(AppleTVTheme.elevatedSurface)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    library.deleteSource(id: source.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }

                        Button {
                            showImportJSONSheet = true
                        } label: {
                            Label("导入 Kazumi 规则 (JSON / Base64)", systemImage: "doc.badge.plus")
                                .foregroundStyle(.white)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)

                        Button {
                            showQuickAddSheet = true
                        } label: {
                            Label("快捷添加直链 / JSON 接口源", systemImage: "plus.circle.fill")
                                .foregroundStyle(AppleTVTheme.accent)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)

                        Button {
                            library.resetDefaultSources()
                        } label: {
                            Label("恢复内置演示线路", systemImage: "arrow.counterclockwise")
                                .foregroundStyle(AppleTVTheme.textSecondary)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)
                    } header: {
                        Text("已安装播放源 (\(library.sources.count))")
                    }

                    // Section 3: Default Danmaku Preferences
                    Section("弹幕默认设置") {
                        Toggle("默认开启弹幕", isOn: $library.danmakuSettings.isEnabled)
                            .listRowBackground(AppleTVTheme.elevatedSurface)

                        VStack(alignment: .leading) {
                            HStack {
                                Text("默认透明度")
                                Spacer()
                                Text("\(Int(library.danmakuSettings.opacity * 100))%")
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $library.danmakuSettings.opacity, in: 0.2...1.0)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)

                        VStack(alignment: .leading) {
                            HStack {
                                Text("默认字号")
                                Spacer()
                                Text("\(Int(library.danmakuSettings.fontSize)) pt")
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $library.danmakuSettings.fontSize, in: 12...28, step: 1)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)
                    }

                    // Section 4: About
                    Section("关于 Hikari") {
                        HStack {
                            Text("版本")
                            Spacer()
                            Text("1.1.0 (Kazumi + Cloud Edition)")
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)

                        HStack {
                            Text("番剧元数据")
                            Spacer()
                            Text("Bangumi Public API")
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)
                    }

                    Section {
                        Color.clear.frame(height: 60)
                            .listRowBackground(Color.clear)
                    }
                }
                .scrollContentBackground(.hidden)
                .onChange(of: library.danmakuSettings) { _, _ in
                    library.saveDanmakuSettings()
                }
            }
            .navigationTitle("源与设置")
            .navigationBarTitleDisplayMode(.large)
            .sheet(isPresented: $showAddRepoSheet) {
                addRepositorySheet
            }
            .sheet(isPresented: $showImportJSONSheet) {
                importJSONSheet
            }
            .sheet(isPresented: $showQuickAddSheet) {
                quickAddSheet
            }
        }
    }

    // MARK: - Add Kazumi Repo Sheet

    private var addRepositorySheet: some View {
        NavigationStack {
            Form {
                Section("规则仓库信息") {
                    TextField("仓库名称（如：我的 Kazumi 规则库）", text: $repoName)
                    TextField("index.json 完整 URL", text: $repoIndexURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Toggle("启动 App 时自动同步更新", isOn: $repoAutoSync)
                }
            }
            .navigationTitle("添加规则仓库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showAddRepoSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加并同步") {
                        let url = repoIndexURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        let name = repoName
                        let auto = repoAutoSync
                        library.addRepository(name: name, indexURL: url, autoSync: auto)
                        repoName = ""
                        repoIndexURL = ""
                        showAddRepoSheet = false
                        if let latest = library.ruleRepositories.last {
                            Task {
                                repoStatusMessage = "正在同步 \(latest.name)..."
                                do {
                                    let count = try await library.syncRepository(latest)
                                    repoStatusMessage = "同步成功：已导入 \(count) 条 Kazumi 规则！"
                                } catch {
                                    repoStatusMessage = "同步失败：\(error.localizedDescription)"
                                }
                            }
                        }
                    }
                    .disabled(repoIndexURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    // MARK: - Import JSON / Base64 Sheet

    private var importJSONSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("支持直接粘贴 Kazumi 规则 JSON、Kazumi Base64 分享串（含 kazumi://）或 Hikari 规则 JSON：")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextEditor(text: $jsonInput)
                    .font(.system(.footnote, design: .monospaced))
                    .padding(10)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))

                if let importMessage {
                    Text(importMessage)
                        .font(.caption)
                        .foregroundStyle(importMessage.contains("成功") ? .green : .red)
                }

                HStack(spacing: 12) {
                    Button("Kazumi 模板") {
                        jsonInput = KazumiRule.sampleTemplate
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .glassPill()

                    Button("导入规则") {
                        Task {
                            do {
                                let count = try await library.importSourceJSON(jsonInput)
                                importMessage = "成功导入 \(count) 条播放源！"
                                try? await Task.sleep(for: .seconds(0.9))
                                showImportJSONSheet = false
                                importMessage = nil
                            } catch {
                                importMessage = "解析失败：\(error.localizedDescription)"
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.white, in: Capsule())
                    .foregroundStyle(.black)
                    .fontWeight(.bold)
                }
            }
            .padding(20)
            .navigationTitle("导入规则源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showImportJSONSheet = false }
                }
            }
        }
    }

    // MARK: - Quick Add Sheet

    private var quickAddSheet: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("线路名称（如：极速 HLS 线路）", text: $newName)
                    TextField("简介", text: $newSubtitle)
                    TextField("清晰度标签（如 1080P HLS）", text: $newQuality)
                    Picker("源类型", selection: $newType) {
                        ForEach([SourceRuleType.directStream, .jsonFeed, .htmlRegex]) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                }
                Section("地址模板") {
                    TextField("视频/接口 URL 模板", text: $newStreamTemplate)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("弹幕 XML/JSON URL 模板（可选）", text: $newDanmakuTemplate)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("添加播放源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showQuickAddSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let rule = SourceRule(
                            id: "custom-\(UUID().uuidString.prefix(8))",
                            name: newName.isEmpty ? "自定义线路" : newName,
                            subtitle: newSubtitle,
                            type: newType,
                            baseURL: newStreamTemplate,
                            searchURLTemplate: nil,
                            streamURLTemplate: newStreamTemplate,
                            streamRegex: nil,
                            danmakuURLTemplate: newDanmakuTemplate.isEmpty ? nil : newDanmakuTemplate,
                            headers: [:],
                            isEnabled: true,
                            qualityLabel: newQuality.isEmpty ? "HD" : newQuality
                        )
                        library.addOrUpdateSource(rule)
                        newName = ""
                        newStreamTemplate = ""
                        newDanmakuTemplate = ""
                        showQuickAddSheet = false
                    }
                    .disabled(newStreamTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
