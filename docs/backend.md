# Rust 服务端（backend/）

Cargo 工作区，包含两个 crate：

| Crate | 说明 |
| --- | --- |
| `poker-core` | 规则引擎：`cards`、`evaluator`（牌型评估）、`pot`（边池）、`room`（房间状态机）、`bot`（机器人决策）、`types` |
| `poker-server` | 服务进程：`ws`（WebSocket 消息分发）、`room_actor`（每房间一个 actor）、`state`、`protocol`、`lan`（UDP 广播） |

## 运行

```bash
cd backend
cargo run --release --bin poker-server
```

### 环境变量

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `PORT` | `3000` | HTTP / WebSocket 监听端口 |
| `LAN_BEACON` | `1` | 是否开启局域网 UDP 广播（端口 `41234`）；也可用命令行 `--lan-beacon` 开启 |
| `SERVER_NAME` | `皇家新葡京德普 · 局域网牌桌` | 广播给客户端显示的服务器名称 |
| `RUST_LOG` | `info` | 日志级别（`tracing-subscriber` EnvFilter） |

## HTTP 接口

| 路径 | 说明 |
| --- | --- |
| `GET /api/health` | 健康检查 |
| `GET /api/server-info` | 服务器信息（包含 `wsPath`） |
| `GET /ws` | WebSocket 升级入口 |

## WebSocket 协议

所有消息都是 JSON。

**客户端 → 服务端**（`ClientEnvelope`）：

```json
{ "reqId": 1, "type": "room:create", "payload": { }, "ts": 0 }
```

**服务端 → 客户端**：

- ACK：`{ "reqId": 1, "ok": true, "data": { } }` 或 `{ "reqId": 1, "ok": false, "error": "..." }`
- 状态推送：`{ "type": "room:state", "payload": <RoomSnapshot> }`
- 心跳：`{ "type": "pong", ... }`

**支持的请求类型**：

| 类别 | `type` |
| --- | --- |
| 房间 | `room:create`、`room:join`、`room:reconnect`、`room:leave`、`room:start` |
| 座位与筹码 | `room:sit`、`room:stand`、`room:buyChips`、`room:setCharacter` |
| 机器人 | `room:addBot`、`room:configureBot`、`room:removeBot` |
| 牌局 | `game:action`、`room:showCards` |

字段定义以 [`protocol.rs`](../backend/crates/poker-server/src/protocol.rs) 和 [`ws.rs`](../backend/crates/poker-server/src/ws.rs) 为准。

## 测试

```bash
cd backend
cargo test            # poker-core/tests/core_tests.rs + poker-server/tests/e2e_ws.rs
```

## Docker

```bash
cd backend
docker build -t poker-server .
docker run -p 3000:3000 poker-server
```

> [!NOTE]
> Docker 镜像默认设置 `LAN_BEACON=0`：容器网络通常收不到局域网广播，客户端需要手动填写服务器地址。

## 构建缓存

`backend/target/` 是编译产物（已加入 `.gitignore`），体积较大时可执行 `cargo clean` 清理。
