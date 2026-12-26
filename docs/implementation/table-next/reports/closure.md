# S0–S5 非性能复验与牌桌文字调整

2026-12-26。本地 main 基于 3a2a00e3c7260f3f67cf50b6619af335e7f01431，旧端旧服对照 51112634。保留开始时未提交的修改。[本机证据目录](../../../../client-godot/build/table-close/)在下文记作 R。所有账号与筹码均为本地测试数据。未触碰远端、正式账号、生产服务和分发渠道，未启动后续路线。

**本地功能回归通过，S0–S5 整体仍待验。** 维持产品默认正常模式、极速和牌风的现有开放条件。真人试验尚无数据，暂不确定最终极速参数。性能专项按要求暂停，上次长帧、绘制间隔以及持续负载测试保持原有状态。

## 界面和交互

- 移除操作区重复的底池、弃牌、全下等待、观战和摊牌数字。主边池资格人数归到底池旁。保留预选、快捷加注和滑条、真实应付额、补码、亮牌确认与断线锁定。行动行位置和操作热区不变。通过查看结算及其无障碍名称可查获奖额和实收净额。
- 房号、盲注、姓名、牌型、分池和观战辅助文字各降一档。本人行动提示保留 18，其他行动和摊牌提示上限 16，原倒计时、按钮、底池数字、筹码与牌面尺寸不变。净赢净输大字 32→28、小字 24→21，描边 7→6，净输初始缩放上限 1.32→1.18。保留颜色、正负号、方向和时间。极速、个人关闭演出、恢复结算时在桌面保留静态净额，亮牌更新不提前抹掉，同一手结束后清除。
- [原翻牌](../../../../client-godot/build/table-entry/mac-capture/pace-flop.png)和[现翻牌](../../../../client-godot/build/table-close/ui/normal/pace-flop.png)，[原摊牌](../../../../client-godot/build/table-entry/mac-capture/pace-showdown.png)和[现摊牌](../../../../client-godot/build/table-close/ui/normal/pace-showdown.png)。[大额赢](../../../../client-godot/build/table-close/ui/win-cinema.png)、[小额赢](../../../../client-godot/build/table-close/ui/win-check.png)由 ui/winner.py 使用同一批已公开的摊牌快照切换赢家视角，单独调用金额动画，供字号和边界复核。另见[极速静态净额](../../../../client-godot/build/table-close/review/review-fast.png)。
- 音频按角色目录、动作白名单、文件与资源可用性核对。抢占淡出结束时再看当前回合、全下更正、静音与恢复状态。正常模式原声和播报概率未变。真正暂停、换号和连接恢复会作废旧授权和悬挂长按，重新连接不能靠旧触点开麦。单纯的权限弹窗保留静音通道。暂停中提前收到焦点不触发催促震动。

## 实测

| 范围 | 本轮结果和证据 |
|---|---|
| S0 与版本矩阵 | 旧 Rust 36 过、1 忽略。两次回放一致，四组正常时序 14+19+19+51 帧。固定种子 51112634 的六人及九人离座、新入、重连、行动与清桌，两版各双跑，牌序、轮次、截止和结算一致。protocol/compare.log、compat-recheck.log |
| S1 兼容和账本 | 四种客户端与服务端组合由主 Agent 独立重跑。每桌一个真实无界面 Godot 客户端，其他席位使用独立协议连接。8 张正常、2 张极速。模拟忽略 4 次创建与 10 次加入确认，10 次凭证入桌、10 次行动中恢复、12 次报价条件拒绝。凭证测试清内存，未重启应用。独立真实时间混桌一张正常六人、一张极速九人，各有一位旁观，净余额合计 60000、90000。compat/matrix-x6d0akkd/、protocol/mixed.log |
| S1 规则和回退 | Rust 常规 58 过，3 项默认忽略中另跑六人及九人真实窗口，另两项长负载暂停。覆盖全员断线到期结算、迟到行动、协议、计时、禁新建后原桌继续与旧二进制回退。B 测试构建 9 过，E1 3 过且夹具逐字节一致。protocol/{rust,b,e1}.log |
| S2 原声与切换 | 840 条角色音源中选 98 条，另验 7 条荷官。两组 49 条实速自然结束，语音总线与原始 WAV 对应，最低相似度 0.997991，尾段 0.990624，最大增益误差 0.0214 dB。角色、荷官和语聊混音独立验证。旧录像下一手仅覆盖 1.555 秒，单独选中 3.68 秒发牌语音可完整结束，保留原 70% 随机逻辑。正常、A、B 各 10 个无提示检查点，A/B 各调度 10 条行动语音。见 media/README.md、media/red/、pcm/、dry.log、review/ |
| S2、S3 恢复与输入 | 27/27 场景，意图 116、发包 43、聚焦 359、可读性 256 场景 29064 项。覆盖四尺寸、2/4/6/9 人、两档、普通与四色。E1 客户端隔离通过。故障代理和网络 5/5，切换 20 轮 60 桌，另有换号观战 3 桌。暂停轮询 50187 ms 后同手、同牌、同座、同截止，未自动发包。造故障丢创建、加入和行动确认仍核平 20000。见 final.log、final/、net.log、net/ |
| S2、S3 语聊与触感 | 离线模拟轨道 20 轮 60 桌 2389 项，九类权限和打断。重连前的触点不能继续开麦，两档预选自动提交各一次且无催促。回环 LiveKit 1.14.1 七组，使用测试音源和 Dummy，不采真实麦克风。9 人 72 路订阅，5 轮后台恢复、20 次快速断开、服务不可用、两种信令打断后重收有声样本均过。断网期有预期 SDK 报错，严格检查退出异常为零。final/interrupt_voice.log、interrupt/、voice.log、voice/ |
| S4 牌风 | 7 人 × 3 档 × 5 组种子，含随机对照 144000 行，配对重采样 2000 次。客户端 58 项。六份匿名题本、回填表和独立计分器就绪，14 项单测。三种空表均返回 2，不形成成绩。见 bots/report/results.md、bots/forms/、survey/、scoring.log、[真人执行单](playtest.md) |
| S5 模拟器 | 独立 Android 36 arm64 Pixel 6 模拟器 1080×2400，Vulkan 软件绘制，无录音权限。初包极速全手零解码，操作 116、聚焦 359、触感策略、布局、网络提示过。补入恢复后亮牌修正的第二包验签、CRC 和 947 份视频比对通过。正常取图四张齐全，跟注一次，飞筹采到 2 次穿过文字高度范围，最小横向净距 15.838，银白双环、金环、回收四路径通过。可读性复测 29064 项通过。两包均卸载，模拟器已关闭。见 android/、[最终牌局图](../../../../client-godot/build/table-close/android2/pace-showdown.png)、android2/check.log、android2/retry.log |
| S5 iOS | Xcode 免签 Debug arm64 构建成功，保留 LiveKit。模拟器的 Godot 库为 x86_64，插件为 arm64，未能在本机模拟器运行。保留模板相机、照片用途描述为空、pragma once 与 AppIntents 警告，未签发或装机。见 ios/arch.log、ios/build.log |

## 失败记录和待验

- ui/red.log 的 448 个反例、ui/restore-before.log 的 32 个恢复后亮牌反例均已修复。旧金额断言仍要求 32 和 7，改为核对 28 和 6 后增加小额 21 与起始缩放。首次新增检查读取到尚待清理的旧节点，现等到下一帧并确认其已释放。两次断言卡住后结束对应隔离场景，原始 suite.log 为 25/27，all.log 为 26/27。最终独立运行见 final.log。
- 并行导出和回归期间出现一次 table_playback.gd 的预读结果断言失败，原因为何尚未确定。虽场景尾部打印通过，执行器据脚本错误仍判失败。原断言不变，之后 retest/、final/ 及独立重复三轮 repeat.log 均过。不据此宣称性能稳定。
- 模拟器首轮取图未采到加注横穿时刻，清单判失败，第二包原场景复测通过。第二包全量布局首轮未返回完成标记，约 50 秒后进程退出，未将其计为通过。同分辨率、同超时限制独立复测通过。保留 android/normal.log、android2/first/、android2/retry.log。Android 导出完成后仍有编辑器 shutdown_adb_on_exit 及 Java 原生访问告警。模拟器的绘制停顿不用于真机判定。
- 设备清单无在线实体手机。Android 中档、高性能机和 iPhone 的实际可读性、触感、扬声器、耳机、麦克风和系统授权、来电打断、蜂窝与 Wi-Fi 切换、两种双端组合的同桌及语聊都待验。未在手机上安装。未开展新的性能专项或长测。
- 仍需至少 6 名成年体验者，新手和熟悉者各 3 人。正常与极速 A 交错，必要时测 B，留存现场听审、口型、取消预选、误触和金额理解原话。七人盲测真实样本 0/36，目标至少 27/36 且每组至少 4/6。未发出邀请、未开放公测。

## 复跑与回退

从仓库根执行。下列日志路径指向本轮证据，复跑用新目录避免覆盖。需要已导入的 Godot 4.8 工程、本地历史与离线 Cargo 缓存。R 目录下的辅助脚本留作本机复核，原始构建暂存区、临时签名和账号库不交付。

~~~bash
export G="$PWD/client-godot" GODOT="$HOME/Desktop/Godot.app/Contents/MacOS/Godot"
export R="$G/build/table-close"
out=$(mktemp -d)
mkdir -p "$out/bots" "$out/pcm"
A="$out/protocol" bash "$R/server.sh"
A="$out/bots" bash "$R/bots.sh"
(cd backend && cargo test --release --locked --offline --test e2e_ws six_and_nine_players -- --ignored --nocapture)
python3 scripts/table-next-compat.py --godot "$GODOT"
python3 scripts/verify-table-next.py --logs "$out/final"
python3 scripts/verify-table-next.py --network --logs "$out/net"
DP_TEST_VOICE_PCM="$out/pcm" python3 scripts/verify-table-next.py --logs "$out/pcm" fast_audio:--paced fast_audio:--paced-alt
python3 scripts/table-next-audio-pcm.py "$out/pcm"
python3 scripts/verify-table-next.py --render "$out/protocol/final/cinema-normal.json" --render-test capture --logs "$out/ui"
python3 scripts/verify-table-next.py --check-capture "$R/android2/pace-capture.json"
python3 -B scripts/test-score-table-playtest.py -v
git diff --check
~~~

语聊复跑需本地已构建的 LiveKit 和 release poker-server。将 R/voice.py 复制到独立目录并建立同级 voice 子目录，执行 python3 voice.py 时从仓库根传入该脚本路径。仅回环 17300–17301、17880–17883。再以 scripts/check-voice-disconnects.py --strict-close-sent 读取生成的 voice/livekit.log。音画和真人材料见 R/media/README.md 与本目录 playtest.md。

[实际清单](../../../../client-godot/build/table-close/changes.txt)与[增量补丁](../../../../client-godot/build/table-close/closure.patch)只针对本轮开始时的本地工作树。包括七个运行时脚本、场景和夹具、离线验证与计分脚本、验收和试玩文档。无后端产品代码、素材或发布配置变化。以独立临时副本核验正向应用、逐字节比对、反向恢复，原仓库仅作反向检查。若需回退，保留之后的修改，先 git apply --check --reverse 检查本补丁，再对匹配版本反向应用。不要重置整个工作树。线上未有本轮变更，无线上回退操作。
