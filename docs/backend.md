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
| `PLAYER_DB` | `players.sqlite3` | SQLite 玩家数据库路径，相对路径以启动目录为准 |
| `BIND_ADDR` | `127.0.0.1` | 默认只接收本机连接，局域网调试可显式绑定内网 IP |
| `PORT` | `3000` | HTTP / WebSocket 监听端口 |
| `LAN_BEACON` | `1` | 仅在非回环地址上开启局域网 UDP 广播（端口 `41234`）；也可用命令行 `--lan-beacon` 开启 |
| `SERVER_NAME` | `皇家新葡京德扑 · 局域网牌桌` | 广播给客户端显示的服务器名称 |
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
| 账号 | `auth:register`、`auth:login`、`auth:me`、`auth:profile`、`auth:prepareResume`、`auth:resume`、`auth:logout` |
| 房间 | `room:list`、`room:quote`、`room:create`、`room:join`、`room:recoverEntry`、`room:current`、`room:reconnect`、`room:leave`、`room:start` |
| 座位与筹码 | `room:sit`、`room:stand`、`room:buyChips`、`room:setCharacter` |
| 机器人 | `room:addBot`、`room:configureBot`、`room:removeBot` |
| 牌局 | `game:action`、`room:showCards` |

字段定义以 [`protocol.rs`](../backend/crates/poker-server/src/protocol.rs) 和 [`ws.rs`](../backend/crates/poker-server/src/ws.rs) 为准。

## 玩家账号

1. 在登录页确认服务器地址。`auth:register` 接收 `email`、`password`、`confirmPassword`、`playerName` 和可选的 `avatarId`（默认 0）。用户名去除首尾空白后须为 1 至 16 个字符，不能包含控制字符。用户名和头像可通过 `auth:profile` 修改，账号编号保持不变。邮箱去除首尾空白后转为小写，不发送验证码。密码长度为 6 至 128 个字符，使用 Argon2id 加盐哈希存储。
2. 注册成功后用 `email` 和 `password` 调用 `auth:login`。登录后才可操作房间。客户端按服务器地址在应用私有目录保存登录令牌，不保存密码。启动和重连时先调用 `auth:prepareResume` 暂存新令牌，再调用 `auth:resume` 完成轮换，再按需恢复牌桌。SQLite 仅保存令牌摘要，每次成功恢复后旧令牌作废，新令牌有效期 90 天。服务重启保留登录，在线退出撤销当前会话，重置密码撤销该账号全部会话。离线退出仅清除本机记录。备份脚本移除会话表，恢复备份后需要重新登录。
3. 点击首页头像查看资料或退出登录。`auth:me` 返回账号 ID、邮箱、昵称、头像、角色、累计参与手数和全局筹码。`auth:profile` 仅更新 `playerName`、`avatarId`、`characterId`。每次发到手牌计一手，旁观和重连不计。新账号初始全局筹码为 10,000 枚，可用余额扣除已占用的真人桌筹码。

4. 注册成功或重置密码后，客户端一次性展示 `recoveryCode`。玩家自行保存。登录页可通过 `auth:reset` 提交邮箱、恢复码、新密码及确认密码。重置会更换恢复码并撤销此前的登录凭据。邮箱无需验证，遗失恢复码且忘记密码时无法自助恢复。
5. 加桌前调用 `room:quote` 查看 `practice` 和 `initialChips`。创建时带机器人即为练习桌，练习筹码不改变全局余额。真人桌禁止添加机器人，入座和补充筹码时检查余额，旁观与重新连接不重复扣款。参与本手时需等结算后离座或离桌。

玩家可在「角色 → 合成头像」输入 1–4 个汉字，预览字体和效果，合成后点击「保存形象」。单字居中、双字上下、三字横排、四字按行排列为两行两列。账号、排行榜和房间快照共用 `avatarId`。牌桌座位只按 `characterId` 显示角色肖像。点击肖像打开玩家主页后，才在资料中显示玩家自定义头像。新版格式是字符串 `A<字体序号><效果序号><汉字>`，例如 `A35龙腾四海`。字体依次为毛笔、黑体、小薇体、行书，效果依次为鎏金、朱印、碧玉、青花、霓虹、墨金，均从 0 开始。码点范围为 U+3400–4DBF、U+4E00–9FFF，客户端按随包字体实际覆盖范围开放选项。保留原有整数编号 0–11 和旧版单字编码的读取支持。SQLite 现有 avatar 列可直接保存带 A 前缀的文本。先更新服务端，再更新客户端，旧客户端无法展示新格式。

登录后调用 `auth:leaderboard`，传入从 0 开始的 `page`（默认 0），每页 20 人。返回 `myRank`、`myChips`、`hasMore` 和 `entries`（`accountId`、`rank`、`playerName`、`avatarId`、`chips`、`isMe`）。按全服账号最近结算的筹码总额降序排列，含在桌金额。同额并列，按账号 ID 升序展示，名次如 1、1、3。

登录后可用榜单或牌桌快照中真人座位的字符串 `accountId` 调用 `auth:player` 查看玩家主页。仅返回 `accountId`、`playerName`、`avatarId`、`characterId`、`handsPlayed`、`chips` 和 `rank`。筹码和名次与排行榜口径一致。

`players.chips` 持久化总额，`stacks` 临时表按房间和玩家保留在桌金额。真人桌每手结算检查合计不变后，在一个事务中同步总额与桌上余额。离座、离桌或离线超时清理后解除占用。异常重启会撤销未完成的一手，余额按最近完成的结算恢复。每个玩家库只允许一个游戏服务进程运营。

同一数据库中的个人 ID 跨房间、跨重启保持一致，牌桌仍使用房间内的 playerId。客户端默认连接 `wss://game.hjxpj.win/ws`。部署见[公测运维](beta.md)。局域网明文连接仅用于调试。

## 断线与恢复

- 牌桌快照包含递增的 `stateVersion`。入桌后，客户端每 5 秒在 `ping.payload.stateVersion` 中报告已应用版本。版本不同才补发该连接自身的牌桌快照。客户端忽略同版本或更早的推送。
- 离桌请求超时后，客户端通过同一连接的 `room:current` 核对房号。返回空房号表示服务端已经完成离桌。若结果仍不明确，客户端重新连接并恢复权威状态，不重复执行操作。
- 登录恢复分两步。只有同一连接提交原凭证才能激活预先下发的令牌。若提交回包丢失，客户端先试原令牌，确认已失效后再试暂存令牌。旧客户端仍可直接调用 `auth:resume`。
- 建房和加入时附带随机的 `entryKey`。如果确认消息丢失，运行中的客户端在重新登录后用 `room:recoverEntry` 查询本次入桌结果。服务端仅保留每个账号最近一次成功入桌的记录，有效期 10 分钟，恢复前仍校验座位归属。客户端不重发建房、买入或下注请求。
- 已入桌时用房号和重连凭证恢复。原连接收到 `room:replaced`，旧指令和旧连接的断开事件不影响接管后的座位。客户端在 `game:action` 中附带快照的 `turnId`，服务端拒绝已过期的行动。旧客户端不带该字段时仍按当前座位和时限校验。
- 有限时的牌桌沿用原截止时间。不限时桌在掉线玩家需要行动时开始 30 秒倒计时，期间重连恢复不限时。超时后能过牌则过牌，否则弃牌。新手牌只给在线、有筹码的玩家发牌。每分钟清理一次离线满 10 分钟且已结束本手的席位。
- 多人练习桌参与本手的玩家在结算后才能离桌。所有牌桌都须等本手结算后才能让本手玩家离座或移除参战机器人。单人练习仍可直接退出。

## 测试

```bash
cd backend
cargo test            # poker-core/tests/core_tests.rs + poker-server/tests/e2e_ws.rs
```

并发回归在 `backend/` 下执行 `HJXPJ_SOAK_HANDS=48 cargo test --release --test e2e_ws simultaneous_tables -- --ignored`。测试同时运行 24 个双人桌，检查每手筹码守恒、累计手数、离桌余额和空房回收。

Godot 导入项目后，在仓库根目录执行 `GODOT=/path/to/godot scripts/test-network-recovery.sh`。脚本使用独立的 Godot 用户目录和本机 39671 端口上的内存数据库。可追加 `network_recovery navigation table_layout table_motion` 一次运行四项测试。

### 弱网和多人并发

在仓库根目录运行以下命令。需要已导入的 Godot 工程、Node 和仓库的 `ws` 依赖。测试只访问本机，使用独立内存数据库。

```bash
GODOT=/path/to/godot scripts/test-network-recovery.sh weak_link
(cd backend && cargo build --release --bin poker-server)
TABLES=80 HANDS=4 node scripts/test-room-load.mjs
```

弱网代理使用 39672 端口。每个方向延迟 200 至 450 毫秒，约 10% 的消息额外等待 550 毫秒来模拟重传阻塞。代理还会主动丢弃指定的应用层消息、连续中断登录与回桌、阻断双向传输直至心跳超时。用长短两种行动时限分别验证手牌恢复和过期行动拒绝。此模拟不测量真实 IP 丢包率。

并发测试使用 39673 端口，每桌 4 个模拟客户端，单双桌交替添加 1 个机器人。分批准备账号后，所有连接同时重建并查询列表，随后每桌每手中断一个连接。真人按顺序弃牌，机器人使用正常决策。脚本检查私有手牌、座位、筹码、手数和空房回收。耗时统计包含脚本主动注入的等待时间，不能用作生产环境的延迟指标。

## Docker

```bash
cd backend
docker build -t poker-server .
docker run -p 127.0.0.1:13001:3000 -v poker-data:/data -e PLAYER_DB=/data/players.sqlite3 poker-server
```

> [!NOTE]
> Docker 镜像默认设置 `LAN_BEACON=0`：容器网络通常收不到局域网广播，客户端需要手动填写服务器地址。

## 构建缓存

`backend/target/` 是编译产物（已加入 `.gitignore`），体积较大时可执行 `cargo clean` 清理。

## 行动与演出时间

服务端确认操作后立即广播筹码、座位和动作。此时 `presentingSeat` 指向刚行动的座位，`presentationDurationMs` 给出本次演出时长，`actingSeat`、`turnDeadline` 和 `turnDurationMs` 为空。客户端可以播放演出和显示预选操作。不要把这个阶段判为全下自动发牌。服务端定时器到期后才会交给下一位玩家、换街或结算。下一位玩家仍有完整的 `turnSeconds`。

| 实际动作 | 演出时间 |
| --- | --- |
| 过牌、弃牌、跟注、普通下注或加注 | 2 秒 |
| 加注至至少 15 个大盲 | 3 秒 |
| 全下，包括跟注耗尽筹码 | 3 秒 |

同一轮中机器人从原思考时间扣除 2 秒，至少保留 0.35 秒。每轮首位机器人留出至少 2.2 秒给发牌镜头。测试可用 `PokerRoomOptions.pace_actions = false` 跳过演出等待。

## 房间列表与密码

登录后发送 `room:list` 可获取同一服务器上的全部房间，包括满座、练习和加密房间。`data.rooms` 按房号排序，每项与 `room:quote` 的返回值一致，包含 `roomCode`、`occupied`、`maxPlayers`、`bots`、`practice`、`initialChips` 和 `hasPassword`。席位数包含机器人，不含旁观者。

`data.supportsPassword` 为真时，客户端允许在 `room:create` 中传入可选的顶层 `password`。去除首尾空白后最多 32 个字符，留空即可免密加入。加密房间在 `room:join` 时先验证同名字段，再处理入座和买入。同一账号在同一桌 30 秒内输错 5 次后须等该时段结束。持有效凭证的原账号可直接重连。

## 下一手发牌时间

`room:create` 的 `config.nextHandSeconds` 指定每手结算后等待的秒数。未指定时为 5 秒，服务端将整数限制在 3 至 15 秒。正常摊牌和其他玩家弃牌两种结算均使用房间配置。房间快照返回实际配置，所有客户端根据同一个 `nextHandAt` 毫秒时间戳倒计时。行动时限仍由 `turnSeconds` 决定。
