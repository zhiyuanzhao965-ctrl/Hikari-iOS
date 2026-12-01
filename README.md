# Hikari — Apple TV 风格 iOS 动漫聚合客户端

一款采用 **SwiftUI (iOS 17+)** 打造的沉浸式暗黑毛玻璃风 iOS 动漫客户端，集成 **多源无缝切换**、**高帧率弹幕引擎** 与 **原生 HLS / MP4 离线缓存**。

## 核心特性

- **Apple TV 影院视觉**：深邃暗黑底色、全幅海报 Hero 轮播、顶部渐变光晕与悬浮毛玻璃导航栏。
- **Bangumi 实时番剧元数据**：每日放送表、实时搜索、番剧详情、评分与分集列表。
- **多源切换（支持播放中换源）**：
  - 详情页与播放器内随时切换线路，自动保留当前播放进度。
  - 内置可扩展 JSON 规则引擎（支持 `direct_stream`、`json_feed`、`html_regex`）及演示 HLS/MP4 线路。
- **高帧率弹幕引擎**：基于 SwiftUI `Canvas`，支持滚动 / 顶部 / 底部弹幕、透明度 / 字号 / 速度 / 显示区域调节，兼容标准 B 站 / 弹弹 play XML 与 JSON 弹幕。
- **真·离线缓存**：支持苹果原生 `AVAssetDownloadURLSession` 缓存 HLS (`.m3u8`) 与 `URLSession` 缓存 MP4，缓存后离线可直接播放。
- **影院级播放器**：支持手势调进度与亮度、双击暂停、长按 2x 倍速、画中画（PiP）与选集抽屉。

## 如何直接安装（无需 Mac）

1. 打开本仓库的 **Releases**（或 **Actions → Build Unsigned iOS IPA → Artifacts**），下载 `Hikari-unsigned.ipa`。
2. 使用你常用的 iOS 签名工具（**SideStore / AltStore / TrollStore 巨魔 / 轻松签 / 个人开发者证书**）自签并安装到 iPhone / iPad。

## 自定义播放源 JSON 格式示例

进入 App 底部 **「线路」→「导入 JSON 规则源」**，粘贴如下 JSON 即可扩展新源：

```json
{
  "id": "custom-source-01",
  "name": "我的自定义源",
  "subtitle": "1080P HLS 高清线路",
  "type": "direct_stream",
  "baseURL": "https://example.com",
  "streamURLTemplate": "https://example.com/anime/{bangumi_id}/ep{episode}.m3u8",
  "danmakuURLTemplate": "https://example.com/danmaku/{bangumi_id}/{episode}.xml",
  "headers": {
    "User-Agent": "Hikari/1.0 iOS"
  },
  "isEnabled": true,
  "qualityLabel": "1080P HLS"
}
```

支持模板变量：`{bangumi_id}`、`{episode}`、`{episode_pad}`、`{keyword}`。
