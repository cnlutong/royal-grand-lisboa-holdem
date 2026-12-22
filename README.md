# 皇家新葡京德普 · Royal Grand Lisboa Hold'em

澳门赌场 × 黑帮 × 写实夸张漫画风的局域网多人德州扑克。同一 Wi-Fi 下多台手机 / 平板即可开桌，支持机器人补位、9 名可选 3D 角色、必杀 Cut-In 演出与角色语音。

## 技术栈与当前状态

| 模块 | 目录 | 技术 | 状态 |
| --- | --- | --- | --- |
| 手游客户端 | [`client-godot/`](client-godot/) | Godot 4.8（Mobile 渲染器，iOS / Android） | **主线** |
| 权威服务端 | [`backend/`](backend/) | Rust（axum WebSocket + tokio） | **主线** |
| 资产管线 | [`scripts/`](scripts/) | Blender 5.3 Python、Node、ffmpeg | 主线 |
| 网页客户端 | [`packages/client/`](packages/client/) | React + Vite + three.js | Legacy |
| Node 服务端 | [`packages/server/`](packages/server/)、[`packages/shared/`](packages/shared/) | Node + socket.io | Legacy，已被 Rust 服务端取代 |

> Legacy 模块保留用于参考与语音素材来源（`packages/client/public/voices/`），不再作为新功能的开发目标。详见 [docs/legacy-web.md](docs/legacy-web.md)。

## 快速开始

```bash
# 1. 启动 Rust 服务端（默认 0.0.0.0:3000，自动开启局域网 UDP 广播）
cd backend && cargo run --release --bin poker-server

# 2. 用 Godot 4.8 打开 client-godot/ 运行；或导出 iOS / Android 包安装到设备
#    客户端会通过 UDP 41234 自动发现同一局域网内的服务端
```

首次在本机运行 Godot 客户端前，需要先生成 Godot 版语音（产物未纳入 git）：

```bash
node scripts/convert-voices-godot.mjs
```

更多细节：

- 服务端配置、协议与测试 → [docs/backend.md](docs/backend.md)
- Godot 客户端结构与打包 → [docs/client-godot.md](docs/client-godot.md)
- 角色模型 / 动画 / 语音 / 视频的生成流程 → [docs/asset-pipeline.md](docs/asset-pipeline.md)
- 全部文档索引 → [docs/README.md](docs/README.md)

## 目录结构

```text
.
├── backend/            Rust 工作区：poker-core（规则引擎）+ poker-server（WebSocket 服务）
├── client-godot/       Godot 4.8 手游客户端（scenes / scripts / assets）
├── scripts/            资产管线脚本（Blender 绑骨与动画、语音生成与转码、Cut-In 视频转码）
├── docs/               项目文档与角色美术源素材（设定集、四视图、原始 GLB）
├── packages/           [Legacy] 网页客户端 + Node 服务端 + 共享 TS 规则库
└── .claude/launch.json 预览面板用的 legacy 网页版 dev server 配置
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
