# Legacy 网页版（packages/）

> [!WARNING]
> 网页版已进入 Legacy 状态：权威服务端已改为 Rust（`backend/`），主线客户端已改为 Godot（`client-godot/`）。这里的代码只做参考和维护，不再开发新功能。

## 组成

| 包 | 说明 |
| --- | --- |
| `@poker/shared`（`packages/shared`） | TypeScript 规则库：牌、牌型评估、边池、机器人 |
| `@poker/server`（`packages/server`） | Node + socket.io 服务端，同时托管网页客户端的构建产物 |
| `@poker/client`（`packages/client`） | React + Vite 网页客户端，2D 牌桌 + three.js 特效层；`public/voices/` 是语音素材的权威来源 |

> [!NOTE]
> 网页客户端使用 socket.io 协议，**只能连接 Node 服务端**，不兼容 Rust 服务端的原生 WebSocket 协议。

## 功能概要

- 局域网直连：启动后终端打印本机局域网地址与二维码，手机浏览器扫码即可游玩
- 创建 / 加入房间（6 位房间号），可自定义初始筹码、盲注、前注、人数（2–9）、思考时间
- 机器人玩家：分新手 / 普通 / 高手三档水平，以及稳健、激进、保守、跟注站、疯子等风格；基于蒙特卡洛胜率与底池赔率决策
- 中途入座、随时买入，提供盈亏账单
- 横屏为默认布局，竖屏自动适配
- 服务端用 `crypto.randomInt` 洗牌，支持多层边池、All-In 逐街发牌、平分底池
- 角色必杀演出、金钱特效、角色语音与合成音效；常用加注额一键选择、预选操作、键盘快捷键（F/C/R/1-5）、断线重连

## 使用

```bash
npm install          # 首次
npm run build        # 依次构建 shared → client → server
npm start            # 启动局域网服务（默认端口 3000，可用 PORT=8080 修改）

npm run dev          # 开发模式，同时启动前后端
npm test             # vitest：牌型评估、边池、房间状态机、机器人、socket e2e
```

`.claude/launch.json` 中的 `dev` / `dev-5174` 是预览面板使用的启动配置。
