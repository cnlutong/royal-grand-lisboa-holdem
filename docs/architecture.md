# 系统架构

## 总览

```mermaid
flowchart LR
    subgraph LAN["同一 Wi-Fi 局域网"]
        C1["Godot 客户端（iPhone / iPad）"]
        C2["Godot 客户端（Android）"]
        S["Rust poker-server :3000"]
    end
    S -- "UDP 广播 :41234（服务发现）" --> C1
    S -- "UDP 广播 :41234" --> C2
    C1 <-- "WebSocket /ws（JSON）" --> S
    C2 <-- "WebSocket /ws（JSON）" --> S
```

- **服务端权威**：洗牌、发牌、下注轮转、边池拆分、摊牌结算、机器人决策都在 Rust 服务端完成；客户端只发送操作意图，渲染服务端推送的房间快照。
- **客户端负责表现**：牌桌 UI、角色立绘、视频演出、发牌与筹码特效、语音与音效全部在 Godot 客户端本地完成，不经过网络传输。

## 组件

| 组件 | 位置 | 职责 |
| --- | --- | --- |
| `poker-core` | `backend/crates/poker-core` | 纯规则库：牌、牌型评估、边池、房间状态机、机器人 |
| `poker-server` | `backend/crates/poker-server` | axum HTTP / WebSocket 服务、房间 actor、局域网广播 |
| Godot 客户端 | `client-godot/` | 移动端 UI、角色视频与特效、音频、网络 |
| 资产管线 | `scripts/` | 离线生成模型、动画、道具、语音、视频，产物写入 `client-godot/assets/` |

## 连接流程

1. 服务端启动后监听 `0.0.0.0:3000`，并（默认）每隔一段时间向局域网 UDP `41234` 端口广播自身信息（名称、端口、`wsPath`）。
2. Godot 客户端 `NetworkClient.gd` 监听 `41234`，把发现的服务端列在大厅里；也可以在设置中手动填 `ws://<ip>:3000/ws`（默认值 `ws://127.0.0.1:3000/ws`）。
3. 客户端通过 WebSocket 发送带 `reqId` 的请求（如 `room:create`、`game:action`），服务端回 ACK，并在状态变化时推送 `room:state` 快照。

协议细节见 [backend.md](backend.md#websocket-协议)。

## 角色编号

客户端、服务端、资产管线和语音统一使用以下编号：

| ID | 角色 |
| --- | --- |
| 0 | 郑浩南 |
| 1 | 山鸭 |
| 2 | 陈瑶 |
| 3 | 大润发 |
| 4 | 李国荣 |

编号 99 仅用于荷官提示。角色编号与玩家头像、座位号相互独立。旧资料编号 5–7 在服务端重新打开数据库时归到 0，客户端也兼容旧快照。新桌优先分配不同角色，超过五人时允许复用。

[五人设定集](characters/cinema-v1/index.html) · [客户端资源表](../client-godot/assets/voices/cast.json)
