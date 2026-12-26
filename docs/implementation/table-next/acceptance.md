# 验收台账

[计划首页](README.md) · [用例与通过标准](03-verification.md) · [团队分工](04-delivery.md)

**2026-12-26 · 本地隔离开发及验收。** 以 51112634 和本轮工作树为准，未分配构建号。原始证据根目录为 client-godot/build/table-next，命令和分项结论见 [执行报告](reports/verification.md)。此表由主 Agent 更新，子 Agent 只提交证据。每行可以拆成更细的用例，保留失败记录和后续复验。

| 对象 | 责任角色 | 状态 | 构建、设备、证据与结论 |
|---|---|---|---|
| Q0 旧版时序、录像、夹具、预选复现 | 主 Agent | 桌面基线完成 | 旧版 Rust 36 过、1 忽略。12 场景通过。四组时间线两跑一致。三条 baseline-normal-capture*.mp4 各 30.7 秒，静音峰值 −91 dB。预选涨价双跑误发见 logs/table0-action_wire.log |
| T01–T05 协议、计时、恢复、兼容 | 服务端 | 自动化通过 | logs/final-rust.log、final-compare.log、fault3.log。临界加注、迟 tick、能力、旧服、报价错配、接管、创建和加入丢 ACK 均复测。两人余额合计 20000 |
| T06–T07 预选、跨轮和连点 | 输入 | 自动化通过 | 旧跟 20→80 两次实发，双击补码 500 实发两帧见 logs/table0-action_wire.log、table-rebuy-before.log。修复后两例均零发包，同价及补码分别一帧。logs/final/action_wire.log 37 项。故障代理复测第二手不断线 |
| T08 多桌与账本 | 服务端 | 最终复测通过 | logs/post-soak.log。24 张混合桌每桌 48 手 119.71 秒，24 张正常桌各 48 手 23.63 秒。6 和 9 个协议玩家各加旁观，全部核账 |
| V01 正常原声与画面 | 演出 | 桌面及安卓对照，真人待验 | video/baseline-normal-capture*.mp4 和 product-normal-capture*.mp4 各三条。原声和个人关闭版本峰值 −1 dB，静音 −91 dB。翻牌补间重叠已修，logs/board-timing.log 和 product-normal-loop.log 通过。个人关闭后的下一手发牌声尾部仍需听审 |
| V02–V03 极速零演出与七人语音 | 演出 | 自动化与代理听审通过，真人待验 | 从 840 条中选 98 条，两轮各 49 条实速自然收尾，视频请求和音效启动均为零。首版录制失焦，仅两段有声，前台重录 9 次语音调度。见 logs/audio-events.log 和 reports/audio/ |
| V04–V05 模式切换与配置迁移 | 客户端 | 自动化通过 | logs/final-network/pace_network.log 20 轮 60 桌和两次掉线恢复，新端旧服拒绝极速。logs/final/pace_guard.log 和 pace_contract.log 覆盖错配、替换、乱序报价和迁移 |
| V06 确认窗、决策时间及等待 | 集成 | 模拟与回环通过，待试玩 | logs/server-contract-{A,B}.log。12 次确认窗合计 26.0、15.6 和 19.2 秒。双桌回环常规操作约 2001/1202 ms |
| Q2 试玩 A/B 与最终参数 | 体验评审 | 素材复验通过，真人待验 | video/review-{normal,A,B}.mp4 各十个检查点，极速 A/B 各十段声音。真人零样本。A 为测试初值，未确定上线参数，见 reports/playtest.md |
| D01–D02 赢家、分池、尺寸、可读性 | 桌面 | 自动化通过，真机待验 | logs/table-showdown_focus.log、table-table_readability.log。115 项聚焦、256 场景 14752 检查。截断修正后见 table-render-pairs.png 和 table-render-long.png |
| D03–D04 弱网和触感 | 客户端 | 自动化通过，系统切网与手感待验 | logs/final-network.log。连续四次恢复中断、心跳、丢 ACK、丢最终状态、迟到拒绝，暂停 50.15 秒后同手同牌同截止时间。logs/final/turn_haptics.log 为提醒探针 |
| E1 公开牌权益实验 | 实验负责人 | 本地实验通过，保持隔离 | 仅编译测试 feature。logs/post-equity.log 三项、post-public.json 公开输入，903 组合 320.25 μs，逐字节比对夹具一致。logs/final/public_equity.log 通过 |
| B01–B02 牌风来源、数据与公平性 | 机器人 | 自动化通过 | logs/independent-sim.log。独立重跑 186120 次合法性，144000 行排除耗时后逐项一致，三档五组种子和七项普通档指标通过。详见 reports/bots/results.md |
| B03 七人匿名盲测 | 体验评审 | 待验 | 已生成 6 套匿名题本和答案，真人样本为零 |
| B04 性能与长期行为 | 机器人 | 自动化通过 | logs/bots-stability.json、server-style-fairness-final.log。两模式各 50 手各 766 次行动完全一致。决策 P95 相对随机为 −0.5%、+0.1%、+1.8% |
| Q5 追加 · OnePlus 首绑优化后短测 | 主 Agent | 三项短测达标，首装候场有长帧 | PJZ110，316.97 秒含确认、安装和卸载核验。8 手计分，14557 个间隔。16/16 当帧可用，首个按钮 4.978–18.478 ms，至绘制后 18.994–42.252 ms。翻前 P95 17.797–18.689 ms，整组 17.590–18.240 ms。首次候场一帧 449.514 ms。见 table-pacing/logs/mobile.tsv、phone.log |
| Q5 追加 · Mac 首绑和帧调度 | 主 Agent | 原速达标，混合负载与长帧未签收 | 25/25 场景，5/5 网络。原速 5485 + 3673 个间隔，翻前 17.393–17.574 ms、整组 17.468–17.507 ms、绘制 17.705–17.870 ms，最长 50.038 ms。280 次重入主循环 13/14、绘制 10/14 组通过。混合负载绘制 20.098–20.885 ms。最长主循环 172.360 ms 中绘制后 123.441 ms。原生采样另现 279.254 ms。固定时钟画面 921 帧、原声 1842 块相同。见 table-pacing/logs/timing.tsv、aggregate.log 和 reports/pacing.md |
| Q5 追加 · OnePlus 完整短测 | 主 Agent | 短测达标，长测待验 | PJZ110，446.42 秒含两次安装确认及卸载核验。5 次冷启及预热后两手共 12734 个间隔。14/14 按钮当帧可用，首个按钮 4.683–12.298 ms，至绘制后 24.600–65.842 ms。翻前 P95 18.098–18.559 ms，整手各组 17.656–17.999 ms。候场 104.626 ms 一次。首装日志开头滚动丢失，部分样本另列，最长 139.506 ms。见[手机明细](../../../client-godot/build/table-fluency/logs/mobile.tsv) |
| Q5 追加 · 连续重入和绘制间隔 | 主 Agent | 主循环达标，绘制稳定性未签收 | 25/25 场景、5/5 网络。主验收 17 组 340 次重入，主循环 P95 18.747–19.616 ms，绘制 14/17 达标，最差 20.692 ms，最长主循环 182.039 ms。原速复测两手 3672 帧 P95 17.556 ms，绘制 P95 17.947 ms。另有绘制回调缺失的无效音画样本和交错试验超标，保留失败记录。见[完整报告](reports/fluency.md) |
| Q5 追加 · Mac 换片与重入 | 主 Agent | 原速通过，重入稳定性未签收 | 25/25 场景、5/5 网络、4/4 构建。8 线程叠加导出三手翻前 P95 17.408–17.538 ms，整手 17.360–17.450 ms，首手 1.571–2.256 ms 可操作。8 线程交错旧版 P95 中位数 20.510 → 18.491 ms，4/4 达标。独立复跑 19.560–19.989 ms，绘制完成间隔 3/4 组超 20 ms。导出混合重入两组 19.366 / 18.891 ms，一帧 123.246 ms 含诊断写出 104.753 ms。无指定加压的 12 组中 4 组达标，最差 P95 21.804 ms。另四对未指定压力的对照新版 4/4 达标，最长仍有 164.079 ms。见[完整数据及回退](reports/cadence.md) |
| Q5 追加 · OnePlus 正常模式复测 | 主 Agent | 安装验证超时，零样本 | PJZ110 的调试安装等待 493.9 秒，主动撤销本次会话，至约 588 秒确认测试包未安装、会话已标记销毁。首手响应、翻前与整手 P95、本版手机音画均待验，未沿用历史轮次。见 table-cadence/logs/phone.log 及 phone-cleanup.log |
| Q5 追加 · 首手响应和飞筹 | 主 Agent | Android 短测达标，长测待验 | PJZ110 562.20 秒含验证与卸载，571 秒内独立复核。候场准备后两手首手可操作 8.669 / 4.928 ms，至绘制后 31.970 / 32.127 ms。翻前 P95 18.196 / 18.230 ms，整手 18.053 / 17.914 ms。3623 帧零 >100 ms。另手取图及跟注触摸验证通过，详见[首手报告](reports/first-turn.md)及 table-first/phone |
| Q5 追加 · 桌面高负载 | 主 Agent | 原速达标，极端长帧未通过 | 24/24 自动化，回环网络 5/5。最后原速两手整手 P95 17.493 / 18.283 ms，最长 41.374 / 49.975 ms。混合负载仍出现秒级换片和绘制后等待。20 次快速重置加 3 次窗口遮挡 P95 23.400 ms。固定时钟画面 921 帧、声音 1842 块完全相同。限流整合导出超时，默认设置重建与素材校验通过。见 table-first/logs/mac.tsv 和[验证细节](reports/first-turn.md) |
| Q5 追加 · 翻前及整手帧耗 | 主 Agent | OnePlus 短测达标，长测待验 | PJZ110 实测 511.30 秒含等待验证与清理。自动组最长 62 个连续双周期间隔，固定组三轮最多 2 个。翻前 P95 中位 18.305 ms，整手 17.975 ms。预热后两手 17.555 ms。合计 9113 帧，10/10 当帧可点。冷启最慢 31.781 ms，高于上轮 13.212 ms。见[本轮报告](reports/preflop.md)和 table-preflop/logs/mobile-metrics.log |
| Q5 追加 · Mac 负载与飞筹 | 主 Agent | 原速达标，重负载仍有风险 | Mac 并行导出时 1558.478 ms 中角色换片占 1224.486 ms。预读无效已撤回，独立后台限流导出四手最长 149.964 ms。飞筹避让金额、时钟层次修正后 24/24 场景通过，本次手机短测不含该收尾。见 table-preflop/logs/mac-*-trace-*.log、finish*.log 和[飞筹对照](reports/preflop.md) |
| Q5 追加 · 正常模式首手摊牌 | 主 Agent | 目标长帧改善，整手仍超预算 | PJZ110 实测 521.31 秒，含等待安装、更新和卸载。HEVC 旧版与修复版各 3 轮，首手摊牌最慢帧中位 108.377 → 50.080 ms。修复版 5223 帧无 >100 ms，整手 P95 中位 32.385 ms。见 [追加复测](reports/performance-fix.md) 和 table-perf/logs/android-dense-*.log。后续飘字和筹码位置修正在桌面验，未再占用手机 |
| Q5 追加 · macOS 窗口恢复 | 主 Agent | 遮挡复测通过，并行导出仍有风险 | 布局修正前 100 次重置含 15 次遮挡最长 57.634 ms。最终工作树 24/24 场景通过，原速 3 轮 P95 中位 17.606 ms，追加 60 次重置含 9 次遮挡最长 43.710 ms。另在打包时出现 568.320 和 792.372 ms，保留风险。见 table-perf/logs/final-live-*、final-overlay-*、compare1-uncoupled-normal.log 和 steady2-final-normal.log |
| Q5 首轮 Android 中档及高性能真机 | 移动端 | 短测完成，正常未达标 | OnePlus PJZ110，Vulkan 60 Hz。冷启动正常与极速 P95 中位 33.10 / 17.28 ms。按用户要求交替三轮共 8 分 50 秒。预热后 19,983 帧，P95 中位 21.840 / 17.171 ms，24/24 次同帧可点。首手摊牌最长 143.714 ms。已卸载测试包。见 reports/performance.md 和 logs/phone-short-results.txt。缺中档机及长测 |
| Q5 iOS 真机与跨平台语聊 | 移动端 | 免签编译通过，模拟器受阻，真机待验 | Xcode 27.3 iPhoneOS SDK Debug arm64。模拟器 Godot 库 x86_64 与语聊库 arm64 不匹配。logs/ios-simulator.log。两档本地 LiveKit 合成音各 9 客户端 72 订阅、五次恢复成功 |
| Q5 持续运行、混合并发及回退 | 主 Agent | 回退与混桌通过，持续性能待验 | logs/server-rollback.log、post-soak.log。停两入口后原桌恢复，回退旧版账本 9990+10010，活动桌 0。Metal 存在约一秒长帧，见 logs/metal.txt，渲染线程和垂直同步对照未能安全解决 |
| 最终平台结论、缺陷、未验风险 | 主 Agent | 暂不发布 | 实现与隔离实验已交付。Rust 52 常规 + 3 并发、E1 三项、Godot 24 场景和 6 项网络通过。正常模式长测、Mac 高负载、设备、跨端和真人缺口仍阻止签收。见 reports/verification.md |

### 本轮交付

[正常模式首绑与帧调度](reports/pacing.md) · [正常模式重入和手机复测](reports/fluency.md) · [Mac 换片、重入和手机复测](reports/cadence.md) · [正常模式追加复测和回退](reports/performance-fix.md) · [实际修改清单](reports/changes.md) · [完整执行与回退记录](reports/verification.md) · [设备和性能](reports/performance.md) · [真人执行单](reports/playtest.md) · [音画](reports/audio/README.md) · [七人牌风](reports/bots/results.md)

本地实现和可执行自动化已完成。桌面与高性能安卓均有性能阻断，iPhone 仅免签构建。中档安卓、两种双端语聊、持续三轮各 30 分钟负载、真实切网、真人操作及节奏和盲测均待验。未授权或实施发布。

### 每次执行追加记录

```text
用例编号 / 日期 / 执行人 / 评审人
提交与未提交差异 / 构建号 / 设备与系统 / 渲染器
前置条件 / 命令 / 退出码 / 随机种子 / 样本量
预期 / 实际 / 指标分母与分位数 / 原始证据路径
结论（通过、失败、待验、受阻、不适用及理由）
缺陷编号、等级 / 复现步骤 / 修复差异 / 同条件复验
未覆盖项 / 具体阻碍 / 恢复执行的第一步
```

### 试玩逐人记录

| 匿名编号 | 经验组、设备与顺序 | 模式与参数 | 手数 | 正确检查点 / 10 | 误触、超时及漏听 | 舒适度、电影感 / 5 | 来得及吗 | 原话与调整 |
|---|---|---|---:|---:|---|---|---|---|
| 待采集 | — | — | — | — | — | — | — | — |

**最终签收**　分开列出实现完成度、自动化、桌面、Android 真机、iOS 真机、跨端和真人试玩。任何缺口都不能填写“全部通过”。未实测不得虚构设备、数据、反馈或签名。
