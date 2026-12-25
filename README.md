# 皇家新葡京德扑 · Royal Grand Lisboa Hold'em

电影风多人德州扑克。手机和平板通过加密连接开桌，支持机器人练习、五名可选角色、牌桌演出与同步语音。

## 技术栈与当前状态

| 模块 | 目录 | 技术 | 状态 |
| --- | --- | --- | --- |
| 手游客户端 | [`client-godot/`](client-godot/) | Godot 4.8（Mobile 渲染器，iOS / Android） | **主线** |
| 权威服务端 | [`backend/`](backend/) | Rust（axum WebSocket + tokio） | **主线** |
| 资产管线 | [`scripts/`](scripts/) | Python、Node、ffmpeg | 主线 |
| 网页客户端 | [`packages/client/`](packages/client/) | React + Vite + three.js | Legacy |
| Node 服务端 | [`packages/server/`](packages/server/)、[`packages/shared/`](packages/shared/) | Node + socket.io | Legacy，已被 Rust 服务端取代 |

> Legacy 模块保留用于参考与语音素材来源（`packages/client/public/voices/`），不再作为新功能的开发目标。详见 [docs/legacy-web.md](docs/legacy-web.md)。

## 快速开始

用 Godot 4.8 打开 `client-godot/`。默认连接 `wss://game.hjxpj.win/ws`，详见[公测部署与恢复](docs/beta.md)。

本机开发时在调试版的服务器设置中手动选择 `ws://127.0.0.1:3000/ws`，另开终端启动服务。

```bash
cd backend && cargo run --release --bin poker-server
```

客户端启动后，填写用户名、邮箱和两次一致的密码注册，头像可跳过。登录后可在「我的 → 编辑昵称与形象」修改用户名和头像。点击头像查看个人 ID、累计参与手数和全局筹码。账号保存在所连接服务端的 SQLite 数据库中，详见[玩家账号](docs/backend.md#玩家账号)。

首次在本机运行 Godot 客户端前，需要先生成荷官提示语音（五名角色已使用独立音库）：

```bash
node scripts/convert-voices-godot.mjs
```

更多细节：

- 服务端配置、协议与测试 → [docs/backend.md](docs/backend.md)
- Godot 客户端结构与打包 → [docs/client-godot.md](docs/client-godot.md)
- 五人角色与演出 → [角色设定集](docs/characters/cinema-v1/index.html) · [Android 打包](docs/beta.md#发布包)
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
