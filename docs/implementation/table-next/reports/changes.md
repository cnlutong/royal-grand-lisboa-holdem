# 本轮修改清单

## 正常模式首绑与帧调度

2026-12-26 续测见[验收报告](pacing.md)。相对上次交付时保留的工作树，共 7 个运行时脚本、4 个测试和 3 份文档。附[逐项清单](../../../../client-godot/build/table-pacing/files.txt)、[可逆补丁](../../../../client-godot/build/table-pacing/pacing.patch)和[修改文件包](../../../../client-godot/build/table-pacing/changes.zip)。

- `client-godot/scripts/ui/DealerStage.gd`、`scripts/autoload/CinemaCast.gd`、`scripts/fx/TablePlaybackCache.gd`、`scripts/autoload/AudioManager.gd`。Mac 在受限后台线程预读公开片段。空闲时分帧准备播放器，保留原缓存上限。新增音效占用检查和可选的同步绑定耗时记录。
- `scripts/fx/TableMotion.gd` 让错峰飞出的筹码在原定开始时绘制。 `scripts/ui/ActionDockView.gd` 和 `scripts/ui/TableView.gd` 复用全押后等待公共牌时的两个只读入口。下注与带有手牌、价格或权限的操作独立创建。
- `client-godot/tests/table_playback.gd`、`table_layout.gd`、`table_motion.gd`、`pace_render.gd`。覆盖预读和退避、取用和取消、重入及按住跨快照、飞筹首帧和清理。分开统计迭代、主循环和绘制间隔。
- `docs/implementation/table-next/acceptance.md`、`reports/changes.md`、`reports/pacing.md`。本次没有修改素材、项目配置、网络协议、服务端、Android 解码策略、玩家时限和操作保护。

## 正常桌连续重入与绘制完成间隔

2026-12-26 续测见[验收报告](fluency.md)。本次相对上轮结束时的工作树改动 14 个文件，包含 7 个运行时脚本、4 个测试和 3 份文档。见[逐项清单](../../../../client-godot/build/table-fluency/files.txt)、[可逆补丁](../../../../client-godot/build/table-fluency/fluency.patch)和[修改后文件包](../../../../client-godot/build/table-fluency/changes.zip)。

- `client-godot/scripts/autoload/AppSettings.gd` 避免 Mac 重复清空同一空会话时重写完全相同的配置。保留真实清理、文件变化和账号切换的同步持久化。
- `scripts/fx/TablePlaybackCache.gd`、`scripts/autoload/CinemaCast.gd` 和 `scripts/ui/DealerStage.gd` 在 Mac 播放器池查找已保留的影片。无额外常驻引用。原声、缓冲、抽选、演出时钟和首次播放路径不变。
- `scripts/ui/TableView.gd`、`scripts/ui/SeatPodView.gd` 和 `scripts/ui/Lounge.gd` 减少重复排版和文字样式更新。尺寸、安全区、座位和主题变化仍要刷新，继续测量动态文字。
- `client-godot/tests/pace_contract.gd`、`table_layout.gd`、`table_playback.gd` 覆盖配置持久化、布局刷新和播放器复用。`pace_render.gd` 分解绘制与离桌耗时，区分暖场、缺失边界和跨多个主循环的绘制间隔。
- `docs/implementation/table-next/acceptance.md`、`reports/changes.md` 和 `reports/fluency.md`。没有修改素材、引擎项目配置、服务端、Android 解码策略、行动计时和操作保护。

## Mac 正常桌的换片与连续重入

2026-12-26 续测见[性能与验收报告](cadence.md)。基线包含上一轮首手优化和已有未提交修改。本次共 18 个文件，详见[逐文件清单](../../../../client-godot/build/table-cadence/files.txt)、[增量补丁](../../../../client-godot/build/table-cadence/cadence.patch)和[修改后文件包](../../../../client-godot/build/table-cadence/changes.zip)。

- 客户端 `client-godot/scripts/fx/TablePlaybackCache.gd` 和 UID 新增 Mac 受限复用与回收，`autoload/CinemaCast.gd`、`ui/DealerStage.gd` 接入角色和荷官原生播放器，`fx/RoomTransition.gd` 去除重复回卷，`ui/TableView.gd` 复用候场快照与人数标记。
- `client-godot/tests/table_playback.{gd,gd.uid,tscn}` 新增原生播放器生命周期测试，`tests/pace_render.gd` 细分绘制、主循环和日志耗时，`scripts/verify-table-next.py` 注册用例和可选输出方式。
- `scripts/cinema/hevc/{background.py,build.py,tests/test_background.py,README.md}` 在本地 Mac 后台调试导出中使用文件系统克隆，保留完整校验与回退。
- `acceptance.md`、本文和 `reports/cadence.md`。未改服务端、Android 解码策略、引擎调度设置、素材、速度、音量、操作保护或行动时限。绘制后回卷和减小音频缓冲的实验未合入。

## 首手按钮与 Mac 并行任务

2026-12-26 续测见[首手报告](first-turn.md)。本段为上次翻前修复后的增量，基线包含之前已有的未提交工作。按路径核对[增量文件表](../../../../client-godot/build/table-first/files.txt)、[可逆补丁](../../../../client-godot/build/table-first/first-turn.patch)和[修改后完整文件](../../../../client-godot/build/table-first/changes.zip)。

- 客户端 `scripts/ui/ActionDockView.gd` 常驻预设与过期手势处理，`scripts/fx/FxDirector.gd` 精简保留的转场数据。
- `scripts/ui/DealerStage.gd` 按平台在后台准备发牌字节或荷官语音，`scripts/fx/TableHevc.gd` 提前分配离屏画面尺寸，`scripts/autoload/AudioManager.gd` 复用已准备的原声。
- `scripts/autoload/GameState.gd` 的 Mac 战绩写入队列和同步回退，`scripts/autoload/NetworkClient.gd` 在成功删除账号后清理本地历史之前等候写入完成。未改动服务端和网络协议。
- 测试 `client-godot/tests/{action_intent,dealer,pace_contract,pace_render}.gd` 与 `scripts/verify-table-next.py`。覆盖底池变化时按住预设、语音字节、账号战绩、分段计时和单独触摸与飞筹截图。
- `scripts/cinema/hevc/{build.py,background.py,tests/test_background.py,README.md}` 增加 Mac 本地构建的可选限流、说明与配置测试。
- 台账、当前文件、`reports/preflop.md` 和 `reports/first-turn.md`。桌内素材、分辨率、项目调度配置、解码器 Java 源码、服务器、操作时限未改。隐藏文字优化已撤回，临时 PCK 和预读实验未合入。

> 2026-12-26 后续[翻前与整手复测](preflop.md)已达到 OnePlus 短测 P95 目标，Mac 高负载仍待验证。下文保留当时的数字和结论。

## 翻前及整手性能复测的增量

本次共 18 个文件，含 9 个客户端文件、5 个测试和运行器文件、4 份文档。基准是上轮结束时的工作树。[测试报告](preflop.md) · [增量压缩包](../../../../client-godot/build/table-preflop/preflop-changes.zip) · [双向差异](../../../../client-godot/build/table-preflop/preflop.patch) · [逐文件校验](../../../../client-godot/build/table-preflop/logs/manifest.json)

- Android 调度在 `client-godot/project.godot`。以下客户端文件路径均相对 `client-godot/`。
- `scripts/fx/FxDirector.gd`、`scripts/fx/TableMotion.gd` 分阶段准备字形，区分下注和派彩，调整飞筹接近底池的轨迹。
- `scripts/Main.gd`、`scripts/ui/TableView.gd` 处理提示、时钟、动效图层及网络提示样式复用。
- `scripts/ui/ActionDockView.gd`、`scripts/ui/TableButton.gd` 处理旧报价手势取消、控件刷新、读屏价格及只读按钮样式。
- `scripts/ui/PlayingCardView.gd`、`scripts/ui/TablePortrait.gd` 复用牌背面板与头像网格。
- `tests/action_intent.gd`、`tests/navigation.gd`、`tests/table_motion.gd`、`tests/pace_render.gd` 及项目根 `scripts/verify-table-next.py` 覆盖输入与动效回归、固定选片和帧间隔统计。
- 更新 `docs/implementation/table-next/acceptance.md`、`reports/changes.md` 和 `reports/performance-fix.md`，新增 `reports/preflop.md`。

## 先前交付记录

> 2026-12-26 追加了[正常模式首手摊牌与窗口恢复复测](performance-fix.md)。下文保留 S0–S5 首轮数据和存档。后续差异、设备样本和风险详见追加报告。 本次追加改动 14 个实现与测试文件、5 份台账及报告，独立增量包以首轮工作树为基准。

2026-12-26，基准 `51112634`。以工作树为交付物，未暂存、提交、推送或分发。共修改 37 个已跟踪文件，新增 87 个文件（含测试、报告及 Godot 的 UID），另更新既有未跟踪的 [acceptance.md](../acceptance.md)。保留原有的 `docs/README.md`、其余计划原文和用户文件。未修改素材、正式签名、版本号或服务环境。

A 表示新增，M 表示修改。下列路径相对仓库根。大型录屏、测试日志和有序样本只在被忽略的 [本地证据](../../../../client-godot/build/table-next/) 中，未加入源码。

## 规则、角色、实验（11）

服务端节奏、规则保护、角色决策、回放、公开牌隔离实验和行为统计。

```text
M backend/crates/poker-core/Cargo.toml
A backend/crates/poker-core/examples/bot_personality.rs
A backend/crates/poker-core/examples/bot_stability.rs
M backend/crates/poker-core/src/bot.rs
M backend/crates/poker-core/src/room.rs
A backend/crates/poker-core/src/room/personality_checks.rs
A backend/crates/poker-core/src/room/public_equity.rs
M backend/crates/poker-core/src/types.rs
A backend/crates/poker-core/tests/bot_personality.rs
A backend/crates/poker-core/tests/pace_contract.rs
A backend/crates/poker-core/tests/pace_replay.rs
```

## 连接与房间（7）

能力、报价和接管检查、可独立关闭的新建入口、并发与回退演练。

```text
M backend/crates/poker-server/src/main.rs
M backend/crates/poker-server/src/room_actor.rs
M backend/crates/poker-server/src/state.rs
M backend/crates/poker-server/src/ws.rs
M backend/crates/poker-server/tests/e2e_ws.rs
A backend/crates/poker-server/tests/e2e_ws/pace.rs
A backend/crates/poker-server/tests/e2e_ws/rollback.rs
```

## 客户端（32）

权威状态、意图校验、方案与界面、原声播放、无演出路径、摊牌、触感和重连。

```text
M client-godot/scripts/Main.gd
M client-godot/scripts/autoload/AppSettings.gd
M client-godot/scripts/autoload/AudioManager.gd
M client-godot/scripts/autoload/Characters.gd
M client-godot/scripts/autoload/CinemaCast.gd
M client-godot/scripts/autoload/GameState.gd
M client-godot/scripts/autoload/NetworkClient.gd
A client-godot/scripts/fx/FastLines.gd
A client-godot/scripts/fx/FastLines.gd.uid
M client-godot/scripts/fx/FxDirector.gd
M client-godot/scripts/fx/RoomTransition.gd
M client-godot/scripts/fx/TableHevc.gd
M client-godot/scripts/fx/TableMotion.gd
M client-godot/scripts/ui/ActionDockView.gd
A client-godot/scripts/ui/BotStyleChoice.gd
A client-godot/scripts/ui/BotStyleChoice.gd.uid
M client-godot/scripts/ui/DealerStage.gd
M client-godot/scripts/ui/HomeView.gd
M client-godot/scripts/ui/LobbyView.gd
A client-godot/scripts/ui/PaceChoice.gd
A client-godot/scripts/ui/PaceChoice.gd.uid
M client-godot/scripts/ui/PlayingCardView.gd
M client-godot/scripts/ui/QuickPlay.gd
M client-godot/scripts/ui/RoomForms.gd
M client-godot/scripts/ui/SeatPodView.gd
M client-godot/scripts/ui/SettingsPages.gd
A client-godot/scripts/ui/ShowdownFocus.gd
A client-godot/scripts/ui/ShowdownFocus.gd.uid
M client-godot/scripts/ui/TableButton.gd
M client-godot/scripts/ui/TableCloseup.gd
M client-godot/scripts/ui/TablePanels.gd
M client-godot/scripts/ui/TableView.gd
```

## 移动导出（1）

两个 Android 预设补充振动权限，正式预设继续排除 tests。

```text
M client-godot/export_presets.cfg
```

## Godot 验收（58）

测试场景、合成夹具、录屏、性能取样与语聊。

```text
A client-godot/tests/action_fixture.gd
A client-godot/tests/action_fixture.gd.uid
A client-godot/tests/action_intent.gd
A client-godot/tests/action_intent.gd.uid
A client-godot/tests/action_intent.tscn
A client-godot/tests/action_wire.gd
A client-godot/tests/action_wire.gd.uid
A client-godot/tests/action_wire.tscn
M client-godot/tests/board_flip.gd
A client-godot/tests/board_flip.gd.uid
A client-godot/tests/bot_table.gd
A client-godot/tests/bot_table.gd.uid
A client-godot/tests/bot_table.tscn
A client-godot/tests/fast_audio.gd
A client-godot/tests/fast_audio.gd.uid
A client-godot/tests/fast_audio.tscn
A client-godot/tests/fast_table.gd
A client-godot/tests/fast_table.gd.uid
A client-godot/tests/fast_table.tscn
A client-godot/tests/fixtures/pace_contract.json
A client-godot/tests/fixtures/public_equity.json
A client-godot/tests/pace_background.gd
A client-godot/tests/pace_background.gd.uid
A client-godot/tests/pace_background.tscn
A client-godot/tests/pace_contract.gd
A client-godot/tests/pace_contract.gd.uid
A client-godot/tests/pace_contract.tscn
A client-godot/tests/pace_fault.gd
A client-godot/tests/pace_fault.gd.uid
A client-godot/tests/pace_fault.tscn
A client-godot/tests/pace_guard.gd
A client-godot/tests/pace_guard.gd.uid
A client-godot/tests/pace_guard.tscn
A client-godot/tests/pace_network.gd
A client-godot/tests/pace_network.gd.uid
A client-godot/tests/pace_network.tscn
A client-godot/tests/pace_render.gd
A client-godot/tests/pace_render.gd.uid
A client-godot/tests/pace_render.tscn
A client-godot/tests/pace_review.gd
A client-godot/tests/pace_review.gd.uid
A client-godot/tests/pace_review.tscn
A client-godot/tests/public_equity.gd
A client-godot/tests/public_equity.gd.uid
A client-godot/tests/public_equity.tscn
A client-godot/tests/showdown_focus.gd
A client-godot/tests/showdown_focus.gd.uid
A client-godot/tests/showdown_focus.tscn
A client-godot/tests/table_link.gd
A client-godot/tests/table_link.gd.uid
A client-godot/tests/table_link.tscn
A client-godot/tests/table_readability.gd
A client-godot/tests/table_readability.gd.uid
A client-godot/tests/table_readability.tscn
A client-godot/tests/turn_haptics.gd
A client-godot/tests/turn_haptics.gd.uid
A client-godot/tests/turn_haptics.tscn
M client-godot/tests/voice_chat.gd
```

## 复验工具（5）

隔离运行器、音库检查、跨版本对照和牌风统计。

```text
A scripts/bot-personality.py
A scripts/check-fast-voices.py
A scripts/check-pace-replay.py
M scripts/test-network-recovery.sh
A scripts/verify-table-next.py
```

## 文档（10）

实测、已知问题、回退和真人复验材料。

```text
A docs/implementation/table-next/reports/audio/README.md
A docs/implementation/table-next/reports/audio/takes.md
A docs/implementation/table-next/reports/bots/README.md
A docs/implementation/table-next/reports/bots/answers.md
A docs/implementation/table-next/reports/bots/blind.md
A docs/implementation/table-next/reports/bots/results.md
A docs/implementation/table-next/reports/changes.md
A docs/implementation/table-next/reports/performance.md
A docs/implementation/table-next/reports/playtest.md
A docs/implementation/table-next/reports/verification.md
```
