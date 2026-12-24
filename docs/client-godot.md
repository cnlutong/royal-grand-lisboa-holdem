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
│   ├── ui/                  界面：AuthView、HomeView、LobbyView、TableView 等
│   ├── fx/                  表现：CastRotation、TableFx3D、FxDirector
│   └── data/                静态数据：TableThemes
└── assets/
    ├── cast/                五名角色的立绘、短片与配乐
    ├── cinema/              页面与牌桌场景
    ├── videos/cutin/        Cut-In 视频（.ogv）
    ├── voices/              五人语音库与本地生成的荷官提示
    ├── textures/ fonts/
```

### 账号与大厅

默认地址为 `wss://game.hjxpj.win/ws`。发布版固定使用该地址。调试版允许手选服务器和局域网发现。账号与对局记录按服务器隔离。

- `AuthView.gd` 提供登录和注册两个标签页，底部的连接状态可打开服务器设置。登录后进入 `HomeView.gd`，两个页面共用 `Lounge.gd` 的夜景、标志、图标和按钮。
- 大厅展示当前账号和全局筹码。点击角色触发动作及语音，再点一次淡出；角色馆左右滑动可换人。右上角齿轮可设置声音、牌桌风格、服务器或查阅牌型规则。
- 底部「角色」打开角色馆，「我的」可查看资料、修改昵称和退出登录。「战绩」显示服务端累计参与手数和本机最近 10 手结算。客户端按服务器地址和账号 ID 分组保存到 `user://recent_results.cfg`。净变化等于分得的各底池筹码之和减去该手总投入，离桌前未收到结算的牌局不计入本机记录。

### Autoload 单例

| 名称 | 职责 |
| --- | --- |
| `Characters` | 角色表（编号、名称、配色、资源路径） |
| `AppSettings` | 本地设置（服务器地址、音量、画质档位等） |
| `AudioManager` | 语音、音效播放与冷却 |
| `CinemaCast` | 单解码器播放，局外共用立绘画布，桌内行动优先 |
| `NetworkClient` | WebSocket 连接、请求 / ACK、局域网 UDP 发现（端口 41234） |
| `GameState` | 当前房间快照与派生状态 |

## 本地运行

1. 启动 Rust 服务端（见 [backend.md](backend.md)）。
2. 首次生成荷官语音：

   ```bash
   node scripts/convert-voices-godot.mjs          # 增量；--force 全部重做
   ```

   有 `ffmpeg` 时输出 `.ogg`（推荐，`brew install ffmpeg`），没有时退回 macOS `afconvert` 输出 WAV。
3. 用 Godot 4.8 打开 `client-godot/` 直接运行。

## 导出

`export_presets.cfg` 中已配置两个预设，包名均为 `com.royalgrandlisboa.holdem`：

| 预设 | 导出路径 | 备注 |
| --- | --- | --- |
| Android | `build/android/DP-1.1.0-beta.1.apk` | arm64-v8a，申请网络 / Wi-Fi / 组播权限 |
| Google Play | `build/android/royal-grand-lisboa-holdem.aab` | arm64-v8a，Gradle 与 JDK 17，详见[首发准备](store-release.md) |
| iOS | `build/ios/RoyalGrandLisboaHoldem.ipa` | 导出 Xcode 工程后在 Xcode 中签名安装；已配置本地网络权限说明 |

导出过滤器会额外打包 `assets/voices/`、`assets/models/*.json` 与 `assets/videos/cutin/*.ogv`，所以**导出前务必先生成语音**。

## 缓存与产物

以下目录已加入 `.gitignore`，可以随时删除：

| 目录 | 内容 | 删除后 |
| --- | --- | --- |
| `.godot/` | 编辑器导入缓存、着色器缓存 | 下次打开编辑器时重新导入（需要几分钟） |
| `build/` | APK、iOS Xcode 工程、`.pck`、DerivedData | 重新导出即可 |
| `assets/voices/` | 语音转码产物 | 重新执行 `convert-voices-godot.mjs` |

## 牌桌节奏与结算

牌桌跟随[服务端行动阶段](backend.md#行动与演出时间)。牌桌和角色馆的动画、语音都按素材原速播放。镜头时长取视频长度和配音结束时间的较大值。短动作播完后保留末帧并淡出。切换房间、切换手牌和手动跳过时仍会清理演出。

结算条与公共牌同时保留至下一手。单池对比玩家与赢家的牌型，玩家获胜时对比已公开的最强对手。同牌型使用服务端的 `tiebreakers` 找到第一个不同的点数。多池以主池为摘要，底部「查看结算」可逐池查看。结算镜头按 `nextHandAt` 剩余时间筛选，预留 0.2 秒收尾，过长时改用短镜头。
