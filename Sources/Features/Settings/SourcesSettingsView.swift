import SwiftUI

// MARK: - Sources, Danmaku & App Settings View

struct SourcesSettingsView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    @State private var showImportJSONSheet = false
    @State private var showQuickAddSheet = false
    @State private var jsonInput = SourceRule.sampleJSONTemplate
    @State private var importMessage: String? = nil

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
                    // Section 1: Multi-Source Management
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
                            showQuickAddSheet = true
                        } label: {
                            Label("快捷添加播放源", systemImage: "plus.circle.fill")
                                .foregroundStyle(AppleTVTheme.accent)
                        }
                        .listRowBackground(AppleTVTheme.elevatedSurface)

                        Button {
                            showImportJSONSheet = true
                        } label: {
                            Label("导入 JSON 规则源", systemImage: "doc.badge.plus")
                                .foregroundStyle(.white)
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
                        Text("播放源管理（支持换源与规则扩展）")
                    } footer: {
                        Text("支持模板变量：{bangumi_id}、{episode}、{episode_pad}、{keyword}，可配置 JSON 接口源、网页正则源或 M3U8/MP4 直链。")
                    }

                    // Section 2: Default Danmaku Preferences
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

                    // Section 3: About
                    Section("关于 Hikari") {
                        HStack {
                            Text("版本")
                            Spacer()
                            Text("1.0.0 (Apple TV Edition)")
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
            .sheet(isPresented: $showImportJSONSheet) {
                importJSONSheet
            }
            .sheet(isPresented: $showQuickAddSheet) {
                quickAddSheet
            }
        }
    }

    // MARK: - Import JSON Sheet

    private var importJSONSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("粘贴单个 SourceRule JSON 对象或数组：")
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
                    Button("填入模板") {
                        jsonInput = SourceRule.sampleJSONTemplate
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassPill()

                    Button("导入规则") {
                        do {
                            let count = try library.importSourceJSON(jsonInput)
                            importMessage = "成功导入 \(count) 条播放源！"
                            Task {
                                try? await Task.sleep(for: .seconds(0.9))
                                showImportJSONSheet = false
                                importMessage = nil
                            }
                        } catch {
                            importMessage = "JSON 解析失败：\(error.localizedDescription)"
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
            .navigationTitle("导入 JSON 规则源")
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
                    TextField("线路名称（如：自建 Emby / 极速线路）", text: $newName)
                    TextField("简介", text: $newSubtitle)
                    TextField("清晰度标签（如 1080P HLS）", text: $newQuality)
                    Picker("源类型", selection: $newType) {
                        ForEach(SourceRuleType.allCases) { type in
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
