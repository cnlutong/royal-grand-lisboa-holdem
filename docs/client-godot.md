# Godot 手游客户端（client-godot/）

- 引擎：Godot **4.8**，Mobile 渲染器
- 入口场景：`scenes/Main.tscn`（脚本 `scripts/Main.gd`）
- 方向：竖屏为主，平板竖屏有专门的响应式布局

## 代码结构

```text
client-godot/
├── project.godot / export_presets.cfg / default_bus_layout.tres
├── scenes/Main.tscn
├── scripts/
│   ├── Main.gd              根节点，管理各 CanvasLayer 的层级
│   ├── autoload/            全局单例（见下表）
│   ├── ui/                  界面：HomeView、LobbyView、TableView、SeatPodView、ActionDockView 等
│   ├── fx/                  表现：HeroRig3D（3D 角色）、HeroCutInStage（必杀演出）、TableFx3D、MangaOverlay、FxDirector
│   └── data/                静态数据：HeroChoreography（角色动作编排）、TableThemes
└── assets/
    ├── models/              角色 GLB（Humanoid 骨骼 + 表情 BlendShape）、道具 GLB、hero_poses.json
    ├── animations/          每个角色的动画库 hero_<id>_anims.glb
    ├── videos/cutin/        Cut-In 视频（.ogv）
    ├── voices/              角色语音（本地生成，未纳入 git）
    ├── art/ textures/ fonts/ shaders/
```

### Autoload 单例

| 名称 | 职责 |
| --- | --- |
| `Characters` | 角色表（编号、名称、配色、资源路径） |
| `AppSettings` | 本地设置（服务器地址、音量、画质档位等） |
| `AudioManager` | 语音、音效与环境声播放，Cut-In 期间的音频排队 |
| `NetworkClient` | WebSocket 连接、请求 / ACK、局域网 UDP 发现（端口 41234） |
| `GameState` | 当前房间快照与派生状态 |

## 本地运行

1. 启动 Rust 服务端（见 [backend.md](backend.md)）。
2. 生成 Godot 版语音（`assets/voices/` 未纳入 git，首次克隆后必须执行）：

   ```bash
   node scripts/convert-voices-godot.mjs          # 增量；--force 全部重做
   ```

   有 `ffmpeg` 时输出 `.ogg`（推荐，`brew install ffmpeg`），没有时退回 macOS `afconvert` 输出 WAV。
3. 用 Godot 4.8 打开 `client-godot/` 直接运行。

## 导出

`export_presets.cfg` 中已配置两个预设，包名均为 `com.royalgrandlisboa.holdem`：

| 预设 | 导出路径 | 备注 |
| --- | --- | --- |
| Android | `build/android/royal-grand-lisboa-holdem.apk` | arm64-v8a，申请网络 / Wi-Fi / 组播权限 |
| iOS | `build/ios/RoyalGrandLisboaHoldem.ipa` | 导出 Xcode 工程后在 Xcode 中签名安装；已配置本地网络权限说明 |

导出过滤器会额外打包 `assets/voices/`、`assets/models/*.json` 与 `assets/videos/cutin/*.ogv`，所以**导出前务必先生成语音**。

## 缓存与产物

以下目录已加入 `.gitignore`，可以随时删除：

| 目录 | 内容 | 删除后 |
| --- | --- | --- |
| `.godot/` | 编辑器导入缓存、着色器缓存 | 下次打开编辑器时重新导入（需要几分钟） |
| `build/` | APK、iOS Xcode 工程、`.pck`、DerivedData | 重新导出即可 |
| `assets/voices/` | 语音转码产物 | 重新执行 `convert-voices-godot.mjs` |
