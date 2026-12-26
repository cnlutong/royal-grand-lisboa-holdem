# S1–S3 修复与 Mac、OnePlus 复验

2026-12-26 · 基于本地 main `3a2a00e3` 的未提交工作树 · [台账](../acceptance.md) · [原始反例](reaudit.md) · [标准](../03-verification.md) · [本机原始证据](../../../../client-godot/build/table-fix/)

**S1 结算阻断解除。两档协议与计时、S2 加载、S3 桌面及连接关闭反例已通过复测。整轮保留待验。** 未操作正式账号、生产服务和远端，未改开关、静态素材、演出时长、帧率上限、原声速度、操作窗口和思考时间。全程使用隔离工程、回环服务及临时账号。以下日志相对 `client-godot/build/table-fix/`，构建目录由 Git 忽略。

## S1 结算、计时、协议

- [房间清理](../../../../backend/crates/poker-server/src/room_actor.rs)原来按最后断线的时间直接退场。现在逐个处理离线超过 600 秒且已不在手牌中的玩家。仍有账户占用或释放失败时不销毁房间，按原有计时推进结算。空房保留原回收时限。新建[交错重连用例](../../../../backend/crates/poker-server/tests/e2e_ws/expiry.rs)，原实现 630 秒房间数为 0，修复后为 1。两名玩家重连、弃牌、再次离开，601 秒再清两次。每档独立增加一手，累计净变动分别为 ±10、±20。见 expiry-red.log、expiry-green.log、rust.log。该测试只推进空闲时钟。早期模拟时间导致旧连接超时，核账已改成重新登录。
- 独立临时副本对齐房间时间与 Tokio 测试时钟，保留真实回环建房、跟注、断开、清扫和重新登录。9 人各投 20，翻牌后全部离线。每 100 ms 推进，30 秒开始每分钟清扫一次。两档都在 630 秒保留，870 秒清理时为 Showdown、计手 1、结算 1。各有 8 个账户 9980、1 个 10160，总额各 90000。930 秒延迟清理对照也只结算一次。见 full.log、long-sweep.log、probes/recheck.9t4ycRf0/actor.log。没有把模拟时钟注入生产程序。
- [重连](../../../../backend/crates/poker-core/src/room.rs)先校验身份。轮到该玩家且已到期时，返回快照前执行到期逻辑。不限时练习桌只有截止前能撤销离线宽限。两档交换 tick 与重连先后，覆盖截止前 1 ms、恰好到期、晚 1 ms、迟 tick 150 ms、全押跑牌及重复事件。现金桌 0 档有效时限 30 秒，另测 20、30、45、60 秒。见 s1/、probes/recheck.9t4ycRf0/{boundaries,late,actor}.log。
- [协议](../../../../backend/crates/poker-core/src/types.rs)与[入口](../../../../backend/crates/poker-server/src/ws.rs)只接受合法字符串节奏和行动。旧端缺省兼容，明确传入 null、对象、位置数组、错误报价或非法动作被拒绝。非法建房实测房间数保持 0，余额保持 10000。回环一次普通行动到下一快照正常 2001 ms、极速 1201 ms。12 次确认窗合计正常 26 秒、A 15.6 秒、隔离 B 19.2 秒。见 s1/ws-final.log、full.log、s1/core-after.log、b.log。
- 24 桌混合和 24 桌正常各 48 手，分别 119.70 和 23.62 秒，全部对账。另跑正常 6 人、极速 9 人，各加 1 旁观，总额 60000、90000。见 soak.log。既有回退演练也在本轮 rust.log 复跑。

## S2、S3 体验

| 问题 | 修复与检查 |
|---|---|
| 荷官预载 | 为每批读取设置独立取消信号，按 128 KiB 或语音条目检查。离桌、停演、换号、预览极速时旧批次失效，快速返回只补一次。首次强制收集 12→0，但 recheck.log 仍报完成待领取。补上已完成立即回收、运行中在帧开始非阻塞回收后，原探针得到 pending=false、cache=0。析构仍归还线程。见 post/dealer.log、post/audio/、recheck-final.log |
| 切桌和声音 | 20 轮正常→极速→正常，共 60 桌和两次断线。追加换号满桌观战 3 桌、暂停通知、极速重连、返回正常，观战无私牌且余额 10000。新增用例初次与登录后延迟查询并发，改为等一帧再查，保留能力断言。见 v04.log、post/net/pace_network.log。840 条 WAV 检查，98 条角色语音和 7 条荷官样本。两次各 49 条实速自然结束，零视频请求、零音效启动。见 voice.log、post/audio/ |
| 摊牌 | 同手获准公开后详情立即从 0 张更新为 2 张，保留池、赢家和滚动位置。换房同手号、换手关闭旧详情。实际赢家保留独立金额与金环头像，底牌仍为 40×62。真机取图发现未获派彩者的特写双环也像金标，后续仅将该双环改为银白色，保留原动画。[调整后桌面图](../../../../client-godot/build/table-fix/finish/fly/pace-showdown.png)。359 项聚焦、256 场景 27400 项可读性、四尺寸两档 16 张分池图。见 finish/scenes/、s3/ |
| 发牌、飞筹和弱网 | 发往底座的两张牌从左绕开底池，保留发牌时序和落点。金额、最高注、行动提示和计时位于动效之上，操作栏更高。3 高度各 78 步及前台取图验证，最终桌面 5 个飞筹样本最小净距 2.393 逻辑单位，跟注只提交 1 次。连接从 OPEN 到 CLOSING 即时拦截并恢复，保留慢网操作。实测关闭时 enabled=false、badge=true、wire=0、busy=false。拖动期间涨价两档都收起且零提交。见 finish/fly.log、post/net/、probes/recheck.9t4ycRf0/input/。50.253 秒暂停轮询后同手同牌同座同截止，未自动开麦 |
| 隔离项 | E1 共 3 项，903 种组合 329.042 μs，导出逐字节一致。未接入正式路径。7 角色 × 3 难度 × 5 组种子，排除运行耗时后 144000 行逐项相同，稳定性结果和匿名卷一致，三档 P95 相对随机为 −0.4%、−0.2%、−0.4%。见 e1.log、bot.log、report/results.md。未新增盲测样本 |

## Mac 性能与画面对照

Apple M6、Metal Mobile、Godot 4.8 stable 6b1d9928d。正常模式 60 fps，使用 cinema-normal.json 和固定选片，在同一台 Mac 上交错测试。快照相同的卡片只更新调制色和翻面状态，绘制键包含尺寸、皮肤、正背、点数、花色、四色和高亮。行动文案只提交最终文本和实测字号。动画时间、卡面纹理、原声、播放器、操作按钮和玩家时限均保留。P95 使用排序后下标 floor(0.95 × n)，保留长帧。绘制完成指引擎 CPU 侧 frame_post_draw，不能代表实际屏幕扫描时刻。

- 重绘计数 328→263，其中正面 155→104。固定 30 fps 录制 30.7 秒，比较时双方都包含预期的摊牌和发牌修复。初对照 2 帧小范围差异、13 个音频块差异，见 movie.log。重复两边均观察到同两帧的两种结果，音频差异未再出现，首次差异原因未确定。后续 movie-last.log、redraw.log 两对均 921 帧、1842 音频块全等。加银白环后对照 movie-ref3 有上述两帧和 61 帧色环差异。与 movie-ref2 逐帧复算，860 帧完全相同，另 61 帧差异全部位于落败头像范围，1842 音频块一致。见 finish/av.log、finish/regions.log。
- 8 线程 CPU 压力，每组 20 次压缩重入和 3 次遮挡恢复。第一轮叠加 Android 调试导出与多项回归，交错运行。对照组已有功能修复，仅撤去重绘与文案优化。4 组主循环 P95 中位数 18.630→18.429 ms，绘制 19.152→18.898 ms。各组负载会随构建进度变化，两个版本本轮均过，不能宣称每组都变快。后续两批有额外改动，分开列出。[每组原始统计](../../../../client-godot/build/table-fix/logs/comparison.tsv)

| 批次 | 组数 | 主循环 P95 ms | 绘制 P95 ms | 最慢主循环 ms | 两项均达标 |
|---|---:|---:|---:|---:|---:|
| 对照 mixed1/4/5/8 | 4 | 18.480–18.780 | 18.925–19.304 | 32.219 | 4/4 |
| 优化 mixed2/3/6/7 | 4 | 18.335–18.790 | 18.782–19.139 | 29.572 | 4/4 |
| 线程提前回收 stress1–4，叠加回归 | 4 | 18.617–18.903 | 19.031–19.390 | 35.748 | 4/4 |
| 银白特写后 releasecheck1–4，叠加回归，首组与本地调试导出重叠 | 4 | 18.569–19.023 | 18.938–19.512 | 110.779 | 4/4 |

最终四组共 2146 个间隔，绘制边界缺失 0，160/160 次按钮在同一快照可用，最差组按钮 P95 为 2.057 ms。预热后到第 20 次离桌的引擎静态内存增量 0.669%–0.758%，未覆盖进程和 GPU 全量。压缩循环不模拟实际思考节奏。此前混合负载四组绘制 P95 20.098–20.885 ms 和历史冻结仍见 [pacing.md](pacing.md)。

| 最终原速正常模式 | 首按钮可用 / 到绘制后 ms | 翻前 P95 ms | 整手 P95 ms | 绘制 P95 ms | 最长主循环 / 绘制间隔 ms |
|---|---:|---:|---:|---:|---:|
| retest-hand6 导出及场景回归 | 1.467 / 5.138 | 17.603 | 17.501 | 17.720 | 213.032 / 226.581 |
| retest-hand7 八线程实时日志 | 2.269 / 7.320 | 17.516 | 17.402 | 17.734 | 93.593 / 108.337 |
| retest-hand8 八线程缓冲日志 | 1.672 / 5.894 | 17.486 | 18.212 | 18.237 | 37.944 / 38.781 |

**P95 达标，偶发停顿继续跟踪。** hand6 的翻牌圈 10200 ms 快照应用只占 0.615 ms，T11 对应影片已提前绑定。在 213.032 ms 帧内测试场景同步记录耗时 204.972 ms。releasecheck1 在失焦时 110.779 ms 内记录占 94.605 ms。hand7 最长帧内记录占 89.568 ms。hand8 保留相同事件并在手后输出，最慢写入 0.013 ms，仍有 37.944 ms 帧。两种路径全部计入。仅能定位这几次诊断输出阻塞，不能据此认定历史长帧全由日志引起。正式桌没有该逐快照测试输出。见 logs/retest-hand*.log、logs/releasecheck*.log、finish/original.log。极速另测两次 P95 17.377、17.451 ms，均 9 次语音、零桌内视频帧。

## OnePlus 快测

USB 连接 PJZ110、Android 17、1080×2376、Adreno 830。只装唯一包名、临时调试签名、无麦克风权限的本地回放包。07:27:31 至 07:33:43，安装等待到卸载确认共 372.58 秒。首次 adb 查询遇到守护进程启动，重试前没有安装。连同该次查询也低于 10 分钟。设备亮度及音量保留，USB 供电，电量 100%→98%，电池温度 31.2→32.7 °C，系统热状态起止均为 0。采样 PSS 峰值 572508 KiB。见 logs/phone.log、mobile.log、[手机逐手表](../../../../client-godot/build/table-fix/logs/mobile.tsv)。

- 5 次固定冷启、连续 3 手去掉预热 1 手、随机选片 1 手。共 8 手计分，14558 个间隔，16/16 次按钮当帧可用。首按钮可用 4.465–18.193 ms，到绘制后 18.376–86.725 ms。翻前 P95 17.573–18.418 ms，整组 P95 17.390–18.234 ms，绘制 P95 17.717–18.936 ms，摊牌 P95 16.859–18.202 ms。T15 各 51 帧视频、127–128 次同步音频帧记录。五次固定冷启整手 P95 中位数 17.953 ms，上轮同机 17.996 ms，变化 −0.24%。
- 首次冷启等待阶段有 201.971 ms 长帧，其中 draw 191.926 ms，记录到 7 条管线创建。首按钮 18.193 ms 到可用、86.725 ms 到绘制后，后者高于上轮首次 42.252 ms。首次跨阶段绘制间隔 102.265 ms。后续正常计分手未再出现超过 100 ms 的主循环帧。首次开销仍待优化，不能断定根因。极速独立 1 手 P95 17.615 ms、最长 61.964 ms、9 次语音调度、1 次抢占、零桌内视频帧。
- **取图单列，外部采集断言未全过。** 专用场景完成一次跟注 turnId=1，四张 1080×2376 图齐全，飞筹样本净距 26.843 逻辑单位，场景输出 PASS。logcat 缺少独立的点击瞬间焦点行，外部脚本报 FAILED capture 并退出 1。相邻帧显示 focus=true。仅从临时包目录补取[发牌](../../../../client-godot/build/table-fix/phone-frames/ready.png)、[飞筹](../../../../client-godot/build/table-fix/phone-frames/raise.png)、[翻牌](../../../../client-godot/build/table-fix/phone-frames/flop.png)、[摊牌](../../../../client-godot/build/table-fix/phone-frames/showdown.png)。本次同步取图写 PNG 四次出现 563.876–664.028 ms 长帧，原始记录在 logs/android-capture.log。该场从开始即为独立非计分取图场，没有从任何计分手中删帧。
- 手机包与最终工作树的差异包括取消后线程提前回收、落败者银白特写双环、测试在手后保存 PNG 并在汇总重复打印焦点，以及新增测试。上述变化经 Mac 回归和第二份本地 Android 调试导出校验，未再次安装。两包各核对 947 段视频、1129 个音频资源、签名、CRC 和两条合成轨迹。Godot 无头导出退出时读取 shutdown_adb_on_exit 记录 EditorSettings 未初始化，Java 有原生访问告警。见 logs/export-final.log、finish/export.log。临时密钥和 APK 已清理。

## 复现及实际修改

从仓库根执行。下列命令按已有证据整理，重跑时把输出指向新目录以保留原始日志。server.sh 在临时目录构建 51112634，对比两轮旧时间线并提供临时回退二进制。recheck.sh 仅从工作树复制后端和客户端逻辑，在副本中使用原审查夹具并补入探针。对照脚本和日志见[本地证据包](../../../../client-godot/build/table-fix/verification.zip)。

```bash
export F="$PWD/client-godot/build/table-fix"
export L="$PWD/client-godot/build/table-next"
export A="$(mktemp -d "$PWD/client-godot/build/verify.XXXXXXXX")"
export GODOT="$HOME/Desktop/Godot.app/Contents/MacOS/Godot"
bash "$F/server.sh"
(cd backend && HJXPJ_SOAK_HANDS=48 cargo test --release --locked --offline --test e2e_ws -- --ignored --nocapture --test-threads=1)
bash "$F/probes/recheck.sh"
A="$F/probes" bash "$F/full.sh"
bash "$F/bots.sh" && bash "$F/evidence.sh"
python3 scripts/check-fast-voices.py --loudness --report "$A/voices.csv"
python3 scripts/verify-table-next.py --logs "$A/scenes"
python3 scripts/verify-table-next.py --logs "$A/audio" fast_audio:--paced fast_audio:--paced-alt
python3 scripts/verify-table-next.py --network --logs "$A/net" pace_background pace_fault pace_network network_recovery weak_link
python3 scripts/verify-table-next.py --legacy-binary "$A/legacy" --logs "$A/net"
python3 "$F/old-client.py"
python3 scripts/verify-table-next.py --render "$A/final/cinema-normal.json" --render-test profile --render-test fixed_cast
(cd backend && cargo clippy --all-targets --offline --locked --message-format short)
(cd backend && cargo fmt --all -- --check)
git diff --check
```

- 旧 Rust 36 过、1 忽略。工作树常规 58 过，3 项忽略的压力组另跑全过。隔离 B 9 过，E1 3 过。旧版双跑及 4 组 103 帧时序一致。见 server.log、rust.log、soak.log、compare.log。原审查 9 组重跑全过，见 recheck-final.log。此前第一轮残留线程结果见 recheck.log。
- Godot 最终 25/25 场景，另有两次原速语音、当前服 5 场、旧服及旧客户端恢复各 1 场通过。见 finish/all.log、post/audio.log、post/net.log、post/net-old.log、post/old-client.log。最初补测输出路径与本地 quick 文件同名，改目录后 quick2.log 四项通过。最初取图没有完成，置顶后 s3/render2.log 四个尺寸全部完成。每项保留原断言。
- Clippy 完成并有 17 项既有警告。全仓 rustfmt 检查仍失败，原 54 处差异剩 53 处，统一行号后只少了本轮替换的重连代码。未批量改动无关代码。见 clippy.log、fmt.log。git diff --check 通过。
- 服务端 9 个文件。poker-core 的 src/room.rs、src/types.rs、tests/pace_contract.rs。poker-server 的 Cargo.toml、src/room_actor.rs、src/ws.rs、tests/e2e_ws.rs、tests/e2e_ws/{expiry,pace}.rs。仅测试依赖增加 Tokio test-util。
- 客户端运行时 9 个脚本。autoload/NetworkClient、fx/TableMotion 和 ui 下的 ActionDockView、DealerStage、PlayingCardView、SeatPodView、TablePanels、TablePortrait、TableView。
- 客户端 12 个测试脚本。action_intent、action_wire、board_flip、dealer、fast_audio、pace_network、pace_render、showdown_flip、showdown_focus、table_layout、table_motion、table_readability。另更新 acceptance.md 和本报告。保留上一轮已在工作区的 reports/reaudit.md 及台账历史。

## 未验与回退

1. 待实机复测最终线程回收、银白双环、手后 PNG 编码和焦点记录。还缺真机系统休眠、蜂窝与 Wi-Fi 切换、自由麦恢复、触感、跨端和多机安全区。正常与极速仍须按设备各三轮预热 5 分钟再测 30 分钟，包含热、电量和内存趋势。真人节奏、原声听审和 AI 盲测未完成。旧版完整六人、九人重进和旧报价联测仍待补。短测不签收长测。
2. **回退前保留资金修复。** 本轮没有线上变更。如未来需降级，先停止新极速建桌和新角色牌风，保留原规则完成在途手牌。核对活跃桌、占用和未结算手牌为零，再备份、核账并演练兼容回退。直接回到 3a2a00e3 会恢复清桌风险，关闭极速入口也无法保护旧正常桌。
3. 本地[代码与测试补丁](../../../../client-godot/build/table-fix/changes.patch)仅包含本轮 30 个实现和测试文件。临时副本已正向应用、逐字节核对、反向恢复并核对，见 rollback.log。仅需撤客户端时可预检 `git apply -R --check --include='client-godot/*' "$F/changes.patch"`，确认无后续修改冲突后再执行对应反向应用。在实际工作树未执行回退。文档可独立保留，回退本轮台账前可比对 acceptance-before.md。
