# S0–S5 集成与验收记录

> 2026-12-26 追加了[正常模式首手摊牌与窗口恢复复测](performance-fix.md)。下文保留 S0–S5 首轮数据和存档。后续差异、设备样本和风险详见追加报告。

2026-12-26 CET · 基准 `51112634`（1.1.0 Beta 7）加[本轮工作树差异](changes.md)。主开发负责合并、独立复验和签收判断。服务端、演出、牌桌三个子任务分文件并行。各自交还后再改动公共文件。未创建提交、版本号或正式分发包。

**结论为暂缓发布。** 核心时序、操作安全、账本、牌风和离线实验已实现并通过相应自动化。正常演出仍有帧耗时超标。缺少真人、跨端和持续负载证据。详见[逐项台账](../acceptance.md)、[性能与设备](performance.md)、[试玩执行单](playtest.md)、[音画复验](audio/README.md)和[牌风报告](bots/README.md)。

本轮代码保存在原工程的工作树。[文件压缩包](../../../../client-godot/build/table-next/table-next-changes.zip)另存本轮全部变更和台账，适用于同一项目基线。[差异文件](../../../../client-godot/build/table-next/code-and-reports.patch)排除基线中未跟踪的台账，避免误覆盖原有计划。

## 证据和环境

以下日志路径相对[本地证据根目录](../../../../client-godot/build/table-next/)。该目录被 Git 忽略。保存筛选后的日志、合成观察者快照、逐次 CSV、截图和 MP4。构建日志只摘录状态与诊断。未保留登录凭证、现场麦克风内容、私人通信或签名材料。不同阶段的失败样本保留，最终复核以 `post-*`、`final/`、`final-network/` 和交付目录复跑为准。

- macOS 27.3 arm64，Apple M6，Godot 4.8.stable.official.6b1d9928d，Rust 1.100.1，Cargo 1.100.1，Node 26.13.1，Python 3.15.2，FFmpeg 9.1。网络只用本机回环，账号用独立内存库。回退例外使用可销毁 SQLite。每次测试新建项目名和用户目录，关闭自动登录、局域网发现及公网默认地址。物理回放无账号、无服务端连接。
- 基线为同一提交的原始代码加仅供测试的观测场景。起始修改含 `docs/README.md` 和未跟踪的计划目录，原文保留，按计划更新台账并新增报告。未开展 05。素材清点见 `logs/media-cast.log` 和 [98 条角色短句与 7 条荷官句](audio/takes.md)。未改动音视频源文件。
- 旧版两遍合成脚本均固定种子 51112634，每遍四组合计 103 帧，文件在 `traces/old1`、`traces/old2`。兼容样本在 [pace_contract.json](../../../../client-godot/tests/fixtures/pace_contract.json)。旧版 Rust 36 过、1 项默认忽略，原有 12 个 Godot 场景通过，见 `logs/rust0.log` 和 `logs/baseline-*.log`。
- 核心验收使用正常模式默认配置。两项新增服务端入口由 `HJXPJ_FAST_PACE=1`、`HJXPJ_CHARACTER_STYLE=1` 分别开启，缺省关闭。离线运行脚本的测试进程显式开启两项。E1 仅在编译测试并启用 feature 时存在，未接入在线协议。选用 A 作为待评审初值，B 仅用于隔离对照。最终参数未签收。

## S1 操作、时钟与协议

|检查|复验结果与入口|
|---|---|
|正常桌兼容|旧端缺节奏字段等同正常。列表协商 `fastPaceV1` 和 `characterStyleV1`。新端连旧服仅正常。拒绝无能力极速恢复、接管和占款。旧服实测见 `logs/final-network/pace_network---legacy.log`。|
|加入和恢复|除节奏外，把确认时的练习属性、买入金额一起传给房间 actor。房号被替换或报价过期时，在入座或接管前拒绝。见 `logs/server-stale-quote-before.log`、`server-stale-buy-in-before.log` 和 `post-rust.log`。客户端用快照确认结果，恢复不重复建房或买入。|
|计时|正常 2000/3000 ms，A 1200/1800 ms，隔离 B 1500/2100 ms。15 BB 边界及实际全押含跟注耗尽、due 前后 1 ms、延迟 tick、掉线、跨街、超时、机器人等待均覆盖。真人有效行动开始时才计时。自动跑牌每步 2200 ms。快速入口局间正常 5 秒、极速 3 秒，手动设置优先。|
|预选与触点|按下与释放校验房间、手号、街、座位、授权回合、价格与资格。同价一次，涨价和转全押均零次。明示「跟任何」排除全押。预选可跨他人轮转，恢复、换街或失效清空。两档共用。见 `logs/final/action_intent.log` 80 项、`action_wire.log` 37 项。|
|账本与并发|最后复跑 `logs/post-soak.log`。24 张混合桌每桌 48 手用时 119.71 秒，24 张正常桌同规模 23.63 秒。另有 6 个正常桌协议玩家和 9 个极速桌协议玩家，各加一名旁观，余额 60,000 和 90,000。全部核平。并发脚本负载不同，不用总耗时计算整桌提速。|

## S2 节奏与演出

|同一观察者脚本|帧数|正常至下一手|A 至下一手|本人提交后等到再次轮到本人，正常 / A|
|---|---:|---:|---:|---:|
|双人全押 cinema|14|28.9 s|24.5 s|10.2 / 7.0 s|
|分池 side|19|40.3 s|33.1 s|本手没有第二次本人行动|
|弃牌 fold|19|31.7 s|25.3 s|本手没有第二次本人行动|
|多街 check|51|81.3 s|62.1 s|三段合计 58.7 / 42.7 s|

正常桌仅剔除新增节奏与演出提示字段后和基线逐帧相等。跨模式另剔除计时和时间生成的日志 ID 后，所有可见牌、动作、奖池和结算一致。每次有效新回合距模拟时点 30,000 ms。见 `logs/final-compare.log`、`logs/metrics.txt`。真实回环普通跟注至下一快照为正常 2001 ms、极速 1202 ms，单对样本，不推断移动网络延迟。

10 次常规加 2 次关键仅算确认窗，正常 26.0 秒，A 15.6 秒，B 19.2 秒，分别缩短 40.0% 和 26.2%。另加 6 秒模拟思考到摊牌为 32.0、21.6、25.2 秒。见 `logs/server-contract-{A,B}.log`。真人误触、超时、漏听率及主观评分均无样本。

- [原版正常](../../../../client-godot/build/table-next/video/baseline-normal-capture.mp4)、[集成正常](../../../../client-godot/build/table-next/video/product-normal-capture.mp4)、[集成极速](../../../../client-godot/build/table-next/video/product-fast-capture.mp4)。430×932，30 fps，包含发牌、行动、公共牌、摊牌及下一手。正常各有 `-reduced` 个人关闭及 `-mute` 总静音对照，极速有静音对照。录制使用固定帧率，性能另测。
- 正常两版各 30.70 秒，原声及个人关闭的原始录制峰值均 −1 dB，静音 −91 dB。完整极速 26.20 秒，峰值 −5.7 dB，9 次语音调度含 4 次角色行动、两次发牌和三条街，荷官一次让位。总静音版无可检出的有声段。正常个人关闭后下一手荷官发牌的尾音长度有差异，仍有发牌声。正常随机选句和尾帧截点会影响波形，须同机真人逐镜确认原声和口型，不据此宣称逐帧音画验收。
- V02/V03 实速两轮各 49 条全部收到结束事件，无极速视频请求和非语音启动。按角色音量、静音、抢占、旧包和恢复分开验证。双端真实通话和真人辨词尚缺。V04/V05 含 20 轮正常→极速→正常、60 次新桌、两次断线、旧方案迁移、乱序目录、替换与失败。见 `logs/final-network/pace_network.log`、`logs/final/{pace_guard,pace_contract,fast_table}.log`。
- 首次极速录制窗口失焦，完整回放只留下两段声音，检查点只有第 1 题有声。保留 `video/product-fast-interrupted.mp4`、`logs/review-focus-before.log`。离线切题恢复前台并校验 10 次播放，连续整手另加前台发声断言。未放宽产品后台静音。重新导出后检查 MP4 单声道 16 kHz PCM，每 50 ms 检查幅值 180，合并间断不超过 150 ms 的片段。A/B 各十段，完整极速相邻荷官与角色合并为一段，共八段，动作时点均有声。见 `logs/audio-events.log`、`review-{A,B}.log` 和 `product-fast-capture.log`。

## S3 关键信息与 E1

- 摊牌焦点按桌、手、池和获奖者区分。只在牌已翻正时标识该赢家的最佳五张。主边池 150/100、公共牌独占、平分切人、未摊牌、旁观及新手打断均有断言。焦点 115 项，尺寸与安全区组合 256 场景 14,752 项。见 `logs/final/{showdown_focus,table_readability}.log` 和 `logs/table-render-*.png`。真机样本只覆盖一个安卓屏幕。
- RTT 依次注入 100/400/500/300/200/150 ms，慢网标记依次为否、否、是、是、是、否。网络仍通可点，断线或恢复未确认禁发。四次连续恢复中断、丢最终状态、迟到拒绝和 50,146 ms 暂停轮询通过，原手牌、座位、授权与截止时间一致，未启麦。触感以调用探针检查去重、最后五秒和不适用情形。系统后台、蜂窝切换和真实手感待验。
- 公开牌权益实验只处理锁定且有多位合资格者的公开牌。翻前隐藏，翻牌后分池枚举并按平分份额折算，受限后台任务超时、跨街或换手丢弃。三项 Rust 测试及独立 Godot 视图通过。最后样本 903 个组合、三人两池 320.25 μs，导出与夹具逐字节一致。见 `logs/post-equity.log`、`post-public.json` 和 `final/public_equity.log`。保留为离线原型，没有开放在线查询或控制发牌接口。

## S4 牌风

客户端选择、手选覆盖、保留来源、更换难度、移除重加、旧端限制和恢复均已接入。随机及五种手选仍可用。普通档七项量化目标通过，简单、普通、困难各五组种子方向一致。两种节奏各 50 手共用同组局面，各 766 次行动逐次一致。另对九人桌 50 手执行 604 次隐藏牌互换，非法行动、负余额和账差为 0。模拟和分层方法见[牌风报告](bots/results.md)，独立重跑 186,120 次输出，排除耗时的 144,000 行配对记录及稳定性输出一致。见 `logs/independent-sim.log`、`independent-sim.md`、`server-style-fairness-final.log`。6 套题已生成，识别盲测 0/6 人参与，无结论。

## S5 复验与缺陷

|编号和级别|复现与修正|复验|
|---|---|---|
|01 P0|旧版预选跟 20 后价格到 80，500 筹码实发跟注、50 筹码实发全押。原版两跑均重现。绑定原价格和全押风险。|见 `table0-action_wire{,-1}.log` 与 `final/action_wire.log`。两例均零帧，同价只发一次。|
|02 P0|连续点击补 500 发两帧。提交时锁定操作，拒绝旧意图。|见 `table-rebuy-before.log`。双击修正为一帧。|
|03 P0|建桌和加入回复丢失存在重复进场风险，行动回复被吞后断线。按权威状态恢复，不重发下注，报价变更在服务端扣款前拒绝。|见 `fault1.log`。第一次复验的提前离桌被正常规则拒绝，保留 `fault2.log`。调整断言等待结算，`final-network/pace_fault.log` 已进入第二手，未重连，余额合计 20,000。|
|04 P1|旧版极速仍触发演出。收口到调度、独立语音和资源取消。|见 `media-fast_audio-red.log`、`final/fast_audio*.log`。实速两轮通过，真人听感待验。|
|05 P1|窄屏及大金额组合初跑 272 项失败。调整布局、按钮和文本。|见 `table-readability-before.log` 和 `final/table_readability.log`。保留数字和点击目标检查。|
|06 P1|密集快照在已启动补间上追加翻面，快速 20 次进出触发 60 条错误。翻面前处理前一段运动，增加中断断言。|见 `product-normal-loop-before.log`、`product-normal-loop.log` 和 `final/board_flip.log`。修复后无对应错误。|
|07 P1 开放|安卓正常模式帧耗时超标，桌面三轮组出现秒级长帧。|原始分布、可疑调用及复测条件见[设备报告](performance.md)。保留原始质量和节奏，未更改发布渲染配置。|
|08 测试工具|通过文字 `failures=0` 曾被误判，多个网络场景共用了登录。校正识别规则，每个场景独立项目和用户目录。|历史 `suite-*.log` 可对照。最终集成 24/24、实速 2/2、网络 5/5 加旧服 1/1。交付目录再次运行 24/24，见 `delivered.log`。|
|09 工程检查|Cargo 全目标 Clippy 退出 0，原有 17 个源码警告，按文本比对无新增。全仓 rustfmt 检查退出 1。|基线 58 处格式差异，本轮 54 处，见 `format-final.log`。只整理修改区域，未重排未参与的历史代码。|

下列未特别标注的最终测试均退出 0。Rust 默认 52 项通过，3 项忽略已另行串行执行且全过。B 的 6 项合约和 1 项回放、E1 三项单独计算。断言、退出码、日志错误和通过标记共同判定。短测中 `PACE RENDER PASS` 仅代表场景完整、可点且极速无影片，性能单独对照预算。

## 复现步骤

从含已导入本地素材的隔离工作副本执行。需预先缓存 Cargo 依赖，使用匹配的 Godot 4.8，`GODOT` 指向可执行程序。以下步骤只在临时目录导出历史后端。若已经保留旧服及观察者数据，可跳过重建。

```bash
set -eu
out=$(mktemp -d)
mkdir -p "$out"/{old,old1,old2,final,b}
git archive 51112634 backend/Cargo.toml backend/Cargo.lock backend/crates | tar -xf - -C "$out/old"
(
  cd "$out/old/backend"
  cargo build --release --locked --offline --bin poker-server
  cargo test --release --locked --offline
)
cp backend/crates/poker-core/tests/pace_replay.rs "$out/old/backend/crates/poker-core/tests/"
for run in old1 old2
do
  (cd "$out/old/backend" && PACE_REPLAY_DIR="$out/$run" cargo test --release --locked --offline -p poker-core --test pace_replay)
done
diff -r "$out/old1" "$out/old2"
old="$out/old/backend/target/release/poker-server"
(
  cd backend
  PACE_REPLAY_DIR="$out/final" HJXPJ_ROLLBACK_BINARY="$old" cargo test --release --locked --offline
  HJXPJ_SOAK_HANDS=48 cargo test --release --locked --offline --test e2e_ws -- --ignored --nocapture --test-threads=1
  PACE_REPLAY_DIR="$out/b" cargo test --release --locked --offline -p poker-core --features pace-trial-b --test pace_contract --test pace_replay -- --nocapture
  E1_FIXTURE="$out/e1.json" cargo test --release --locked --offline -p poker-core --features public-equity --lib public_equity -- --nocapture
  cargo clippy --release --locked --offline --all-targets
)
cmp "$out/e1.json" client-godot/tests/fixtures/public_equity.json
python3 scripts/check-pace-replay.py "$out/old1" "$out/final"
python3 scripts/verify-table-next.py --logs "$out/client"
python3 scripts/verify-table-next.py --logs "$out/client" fast_audio:--paced fast_audio:--paced-alt
python3 scripts/verify-table-next.py --network --logs "$out/net" pace_background pace_fault pace_network network_recovery weak_link
python3 scripts/verify-table-next.py --legacy-binary "$old" --logs "$out/net"
python3 scripts/verify-table-next.py --render "$out/final/cinema-normal.json" --record "$out/normal.avi"
python3 scripts/verify-table-next.py --render "$out/final/cinema-fast.json" --render-test check_sound --record "$out/fast.avi"
```

网络入口占用 39671 和 39672，端口已用则停止。完整音量及策略统计另见分项报告。正常录制另传 `--render-test reduced`，静音传 `--render-test mute`。保持窗口在前台。快捷进退传 `--render-test loop`，按原速预热一手再采两手传 `--render-test short`，两种负载均不录屏。验收时未启用非默认 HEVC 试验包。

## 回退演练

仅在独立回环子进程验证。Unix 新服务可单向停新建。指定新服务进程接收 SIGUSR1 后停止新极速，SIGUSR2 后停止新增角色牌风，分别确认列表能力及新请求被拒。不要向不支持该信号的旧服发信号。保留原桌规则、恢复、结算和旧随机。停新入口后不靠重启清桌，先核实活动桌清零，备份 SQLite 和核账，再切换兼容构建。客户端如需回滚，先让新模式房间结清，保留可迁移方案备份。E1 不进常规构建，无需线上调整。

`logs/server-rollback.log` 已实际用旧二进制重开临时库。两名玩家分别 9,990 和 10,010，各一手，活动桌 0，旧版正常随机建桌通过。若无法安全结算或账差非零，保留数据库状态并停止切换，按运行手册保护账本。未变更线上、远端仓库或正式分发。
