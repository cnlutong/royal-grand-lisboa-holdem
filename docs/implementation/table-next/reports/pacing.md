# 正常模式首绑与帧调度

2026-12-26 CET。从 51112634 上[上一轮交付](fluency.md)后的本地工作树开始，只做本地隔离验证。下文证据均在 [table-pacing](../../../../client-godot/build/table-pacing/) 下。[分组明细](../../../../client-godot/build/table-pacing/logs/timing.tsv)和[原始记录](../../../../client-godot/build/table-pacing/logs/)保留失败、缺测和长帧。

## 验收口径

按[验证计划](../03-verification.md)执行。60 Hz 下帧耗 P95 ≤20 ms，同机基线回退 ≤5%，行动快照至按钮可用 P95 ≤100 ms，不允许连续 500 ms 以上的冻结。引擎绘制完成间隔也按 20 ms 复核。排序后用从零开始的 floor(n × p) 位置。引擎测试退出成功只代表脚本断言通过。

- 计量从收到回放快照到跟注按钮可见且可用，另量到下一次绘制完成。未测物理触屏延迟、网络往返或屏幕实际呈现时间。原速每手从候场到下一手开头，翻前只取首手。连续三手模式预热一手、后两手合并统计。计分段内部不删长帧。
- `iteration` 为相邻 SceneTree.process_frame 信号间隔，`root` 为回放根节点相邻处理间隔，`postdraw` 为相邻 RenderingServer.frame_post_draw 间隔。每个可配对的慢绘制间隔都校验两次。一次累加上次绘制后至迭代、至根节点、至绘制前、绘制四段，另一次用迭代间隔加本次迭代内耗时减去上次迭代内耗时。后者区分唤醒延后和本帧工作量突增。
- 跨多个主循环的绘制缺口照计总时长和分位数，缺失配对的细分为 −1，单列缺失数量。慢绘制和慢主循环各最多保存 256 条明细，不截断分位数样本。同步绑定事件最多记录 1024 条。对照 [Godot 限帧实现](https://github.com/godotengine/godot/blob/4.8-stable/core/os/os.cpp#L706-L739)和[窗口绘制条件](https://github.com/godotengine/godot/blob/4.8-stable/main/main.cpp#L5131-L5155)，绘制后还含正常限帧、窗口处理和系统调度。仅凭分段无法判定具体操作系统或驱动故障。

## 改动与保护

1. Mac 的 Theora [同步设置视频流](https://github.com/godotengine/godot/blob/4.8-stable/scene/gui/video_stream_player.cpp#L266-L310)涉及[初始化](https://github.com/godotengine/godot/blob/4.8-stable/modules/theora/video_stream_theora.cpp#L116-L140)和[文件扫描](https://github.com/godotengine/godot/blob/4.8-stable/modules/theora/video_stream_theora.cpp#L477-L496)。低优先级线程按公开座位和片库读本地文件，最多 12 MiB，单块 128 KiB，每块可取消。只利用系统页缓存，线程不接触节点、解码器、渲染、直播语音和牌局私有内容，主线程正常运行时只收已完成任务。离开场景树时回收线程。
2. 原有荷官池上限 11，角色池上限 12。最多安排 10 个角色候选，按角色与情形轮换，优先覆盖跟注、全押和摊牌，再考虑同一句的其他版本。只为读完的文件在空位创建静止播放器，不挤掉已有影片。按实际片库取路径，例如 T11 对应 C03.ogv。没有提前抽签、播放、开声或推测下一步行动。未命中时立即走原播放路径。
3. 每次最多准备一个角色播放器，间隔至少三帧。上帧慢、当前有演出或声音、玩家行动、麦克风使用、重连或失焦时不做角色绑定。单次超过 6 ms 后退避 30 帧。6 ms 是事后退避触发值，不能中断原生调用。失焦、离桌和极速切换取消队列。相同阵容短期重入可复用读完的公开路径。玩家回合期间不启动预读，不等待预读。
4. 错峰飞筹沿原曲线在原定补间起点才开始绘制尚未出现的筹码堆。全押等待阶段复用日志和底池明细入口，每次快照先取消按住状态。带权限、价格和手牌的操作仍单独生成。没有调整牌桌速度、反应或思考时间、60 fps 上限、垂直同步、素材、画质、动画、原声、缓冲、混音及 Android 解码器。

## Mac 对照和故障追踪

Apple M6，Metal Mobile，Godot 4.8 stable 6b1d9928d。输入为 cinema-normal.json，固定抽选种子 51112634。压缩循环每次快照停一帧，每组 20 次重入并做 3 次窗口遮挡恢复。它放大了换片、离桌与重排开销，不能代替原速体验。8 线程加压仅重复处理本地内存中的同一段素材。未改变其他应用的运行状态，宿主负载与焦点会波动。

- 起始 baseline-1/3-stock 主循环 P95 为 19.439 / 18.738 ms，绘制 19.852 / 19.488 ms。b1-1-stock 复现一次 318.540 ms，其中 7100 ms 快照应用占 300.156 ms。额外计时代码见 drill-metrics.log，包含原生播放器首轮更新、停止、筹码绘制和窗口操作。
- 加压诊断 press1/4/6 旧版和 press2/3/5 预读加错峰绘制实验，绘制 P95 分别 19.797 / 19.545 / 20.591 和 19.391 / 19.261 / 18.966 ms。每组 17 次实际绑定。b2 交错三对，主循环 P95 中位数 19.117 → 18.889 ms，绘制 19.564 → 19.407 ms。均为过程实验。
- 初版 load1–4 有一组绘制 P95 超标，最长主循环 148.702 ms，实测一次诊断输出 132.029 ms。load-hand1/2 分别少 864 和 861 个绘制边界，跨帧间隔最长 2368.812 ms。load-hand3 摊牌 167.687 ms 中，T15 同步绑定占 157.311 ms。当时窗口失焦。故将只覆盖跟注变体的准备顺序调整为先覆盖不同情形，并保留失焦保护。
- 初版 serial-reentry 六组主循环 4/6，绘制 0/6 达标。serial-normal 连续手出现 8 个超过 100 ms 的间隔。其中 540.378 ms 的一帧绘制占 536.338 ms，另有绘制后等待 442.473 ms、转牌换片绑定 210.472 ms。该版本触发冻结红线。随后极速有一次等待超时，见 serial-fast.log。
- 过程测试 preparation 至 preparation5 先后暴露片库文件名假设错误、行动后恢复遗漏和超过 6 ms 直接清空准备队列的问题。diagnose.log 显示仅准备了 3 个角色播放器。改为退避后仍要求全部 10 个到位，保留逐帧数量、角色覆盖、静止无声、取消、随机状态和播放断言。

## Mac 最终回归

三次独立进程原速测试叠加后台隔离导出、8 线程和部分自动化。原速窗口置顶以保留绘制边界，没有修改系统焦点或屏蔽失焦通知。连续测试只保留后台应用自然负载，预热一手后计两手。

| 原速样本 | 首次可用 ms | 首次绘制后 ms | 翻前 P95 ms | 整组 P95 ms | 绘制 P95 ms | 最长主循环 ms |
|---|---:|---:|---:|---:|---:|---:|
| retest-hand1 | 2.195 | 8.054 | 17.574 | 17.507 | 17.863 | 50.038 |
| retest-hand2 | 2.115 | 7.724 | 17.461 | 17.468 | 17.870 | 21.080 |
| retest-hand3 | 3.101 | 10.572 | 17.393 | 17.506 | 17.824 | 33.985 |
| retest-hand-warm | 1.228 / 1.253 | 3.674 / 3.320 | 17.501 / 17.507 | 17.487 | 17.705 | 26.927 |

三手 5485 个间隔，连续组 3673 个，绘制与主循环一一对应。10/10 行动当帧可用。第一手角色准备 10 个，含两位角色的 C03 和 T15，实际出场时只需首次绑定房间、开场片和 C02。后两手角色准备为零，依靠原路径播放，T15 现场绑定分别 3.127 和 2.701 ms。三手最慢现场绑定为 5.619 ms。不能保证每手都有足够的空闲前台时间，也不能据此认定首次同步绑定已消除。

| 压缩重入 | 组数 | 主循环 P95 范围 ms | 绘制 P95 范围 ms | 绘制达标 | 最长主循环 ms |
|---|---:|---:|---:|---:|---:|
| retest1–4，8 线程叠加导出与回归 | 4 | 19.833–20.309 | 20.098–20.885 | 0/4 | 56.855 |
| retest-series1–6，无额外加压，部分重叠导出 | 6 | 18.639–19.265 | 19.205–19.562 | 6/6 | 172.360 |
| replay1–4，单独 8 线程 | 4 | 18.492–18.838 | 18.979–19.425 | 4/4 | 91.451 |

- 280 次重入、42 次遮挡恢复，7514 个主循环与同数绘制间隔，无缺失。560/560 次当帧可操作，P95 1.611 ms，最大 8.765 ms。第 4 次到第 20 次离桌的引擎静态内存增量最多 0.760%。这一口径不能替代长期进程内存。压缩循环没有足够候场时间，均走现场绑定，每组 17 次，最慢 7.014 ms。
- [完整复算](../../../../client-godot/build/table-pacing/logs/aggregate.log)中，迭代 P95 14/14 组通过，主循环 13/14，绘制 10/14。三者组间中位数为 17.543 / 19.063 / 19.464 ms。叠加导出和网络回归时系统 1 分钟平均负载约 24–38，独立压力复跑约 6–9。不同宿主负载间不能作单变量归因。
- 322 个超过 20 ms 的绘制间隔中，只有 36 个对应的迭代间隔也超过 20 ms。混合负载组为 12/161。慢绘制集中在时间线 28900 ms（含重入和窗口操作）、7100 ms 和 23900 ms。retest2 的 63.857 ms 里迭代间隔 16.744 ms，本次工作 52.437 ms，前次 5.324 ms。绝大部分慢绘制都需要检查相邻两轮工作量差异。
- retest-series5 是最终重入中唯一超过 100 ms 的主循环，172.360 ms 中上轮绘制前占 40.399 ms、绘制 3.770 ms、到下一次迭代 123.441 ms、到根节点 4.750 ms。窗口失焦，未见同时间段的新片绑定，最长同步诊断输出 0.935 ms。该次相邻绘制间隔为 131.886 ms。**混合高负载绘制稳定性和偶发调度长帧暂未签收。**

### 同探针对照

最后使用同一份起始版回放脚本、相同的 8 线程加压和缓冲日志，按旧、新、新、旧、旧、新的顺序独立跑 6 组，含 120 次重入。paired1/4/5-stock 主循环 P95 中位数 19.181 ms，绘制 19.621 ms。paired2/3/6-new 对应 18.779 ms 和 19.270 ms。三对的帧耗和绘制 P95 均改善。本项采用旧探针，无迭代与绑定细分，单列于[对照表](../../../../client-godot/build/table-pacing/logs/comparison.tsv)。压缩组按钮至绘制后 P95 的组间中位数由 4.719 变为 12.761 ms，仍在一帧以内。不能用帧耗改善替代操作时延验收。

### 补充诊断

使用 macOS sample 对独立测试进程采样 9 秒，间隔 2 ms。该组开启原生采样，不并入上表。531 个间隔，主循环 P95 20.038 ms、绘制 P95 21.476 ms。第三次窗口恢复附近有一次 279.254 ms，绘制后到下一轮占 269.450 ms，窗口有焦点。主线程 3076 个采样里主要的 nanosleep 分支有 2496 个样本。常规限帧也会进入休眠，Godot 二进制缺少完整符号，聚合栈不能确定该次长帧具体等待对象。见 [原生栈](../../../../client-godot/build/table-pacing/logs/profile-native.txt)和 [分段](../../../../client-godot/build/table-pacing/logs/profile-native.log)。

## OnePlus 本轮短测

PJZ110，Android 17，1080×2376，Adreno 830，Vulkan Mobile，实际使用 c2.qti.hevc.decoder。06:18:55 开始检查设备，06:24:11 核验包已卸载，单调时钟共 **316.97 秒**。含用户确认、安装等待、九手播放和清理。按 USB 标识只操作这一部手机，唯一临时调试包 com.dp.replay.fy5iwt55，使用本地合成快照，未连接正式服务或申请录音权限。首尾 USB 供电、电量 100%，亮度读数 2017、媒体音量 8、热状态 0，电池温度 28.8 → 29.6 °C。未改系统设置。采样 PSS 峰值 578450 KiB。

| 顺序 | 首次可用 ms | 首次绘制后 ms | 翻前 P95 ms | 整组 P95 ms | 绘制 P95 ms | 最长主循环 ms |
|---|---:|---:|---:|---:|---:|---:|
| 进程冷启 1 | 18.478 | 42.252 | 18.113 | 18.035 | 17.751 | 449.514 |
| 进程冷启 2 | 5.024 | 28.018 | 18.312 | 17.925 | 17.979 | 65.662 |
| 进程冷启 3 | 4.978 | 31.327 | 18.134 | 17.996 | 17.798 | 68.009 |
| 预热后两手 | 11.212 / 8.402 | 28.429 / 18.994 | 17.992 / 17.797 | 17.590 | 18.309 | 32.882 |
| 进程冷启 4 | 6.139 | 27.785 | 18.043 | 17.817 | 17.979 | 57.485 |
| 进程冷启 5 | 5.786 | 31.125 | 18.197 | 18.009 | 17.808 | 61.315 |
| 随机选片冷启 | 9.169 | 32.712 | 18.689 | 18.240 | 17.945 | 57.655 |

- 强停测试包再启动，不清系统缓存。每个进程按 PID 实时保存日志，预热一手保留原始记录。7 组计分共 8 手、14557 个间隔，绘制记录完整。16/16 次按钮当帧可用，最慢 18.478 ms，首次行动至绘制后最慢 42.252 ms。摊牌 P95 17.187–18.090 ms。各手 T15 都有 51 帧视频和 126–129 次同步音频帧记录。数据见[手机明细](../../../../client-godot/build/table-pacing/logs/mobile.tsv)、[计时与卸载](../../../../client-godot/build/table-pacing/logs/phone.log)。
- 固定选片五次冷启整手 P95 中位数 17.996 ms，上次同机 17.890 ms，变化 +0.59%。首次冷启按钮从上次 6.459 ms 变为 18.478 ms，至绘制后从 65.842 变为 42.252 ms。按钮和帧耗均过短测门槛，首次可用耗时上升，不能声称改善。
- [首次冷启](../../../../client-godot/build/table-pacing/logs/android-cold-1.log)候场有一帧 449.514 ms。绘制前 10.626 ms、绘制 167.139 ms、绘制到下一迭代 245.046 ms、到根节点 26.703 ms。同期有 5 个新增管线，未确定因果。这一帧早于首个行动快照，完整计入整组。后续各计分组最长 68.009 ms。一次新安装样本不足以排除首次启动卡顿风险。

## 回归和视听质量

- [自动化](../../../../client-godot/build/table-pacing/logs/suite.log) 25/25。[回环网络](../../../../client-godot/build/table-pacing/logs/net.log) 5/5。114 项行动意图、37 项发包保护，256 个场景共 23776 项可读性检查。暂停 50215 ms 后原牌、席位、轮次和截止时间相同，暂停无发包。
- 正常模式固定时钟和抽选，旧版两份录像与最终版比对，921/921 帧视频、1842/1842 个解码音频块相同。固定时钟只供同内容比对，不作流畅度结论。见[对比](../../../../client-godot/build/table-pacing/logs/av-final.log)、[带声音画回放](../../../../client-godot/build/table-pacing/video/normal.mp4)。
- [最终截图](../../../../client-godot/build/table-pacing/final-stills/)四张复看了发牌、加注、翻牌和结算。牌桌中部、飞筹、价格、时钟、操作层顺序 25/27/28/28/40。飞筹与金额同一高度的 4 帧最小空隙 4.596 px，跟注只提交一次。发牌的移动牌背仍短暂经过底池数字，加注时截图可见转场叠影，两者均在原版存在。截图组另有 161.826 / 110.729 ms 主循环长帧，绘制后分别占 161.450 / 107.739 ms。抓图包含回读和写盘，单列且保留全部数据。
- 极速原速音频检查在置顶窗口下三次因失焦未满足 9 次语音断言，保留 fast-check1–3。普通前台窗口 [fast-normal-window.log](../../../../client-godot/build/table-pacing/logs/fast-normal-window.log) 和独立 CoreAudio 检查均通过，9 次声音调度、一次抢占、零延迟失效、零桌内视频帧，2/2 行动当帧可用。前台窗口主循环 P95 17.474 ms。
- Android 本地调试导出退出码为 0。日志中有退出时读取 EditorSettings 的报错和 Java 原生访问警告。随后独立验证 v2 临时签名、CRC、回放快照和全部 947 个视频字节，统计音频资源 1129 个。包大小 301308498 字节。详见[导出记录](../../../../client-godot/build/table-pacing/logs/export-final.log)。未使用正式签名，未发布。

## 复核与回退

在仓库根执行。以下命令使用本地的 Godot 和离线依赖，创建新的临时项目及日志。压力测试会开实际窗口，包含声音和窗口恢复。手机端仅在本轮获准的时间窗运行一次，没有在此处提供自动占用设备的命令。

```bash
export GODOT="$HOME/Desktop/Godot.app/Contents/MacOS/Godot"
export R="$PWD/client-godot/build/table-pacing"
OUT="$(mktemp -d /tmp/dp-review.XXXXXXXX)"
python3 scripts/verify-table-next.py --logs "$OUT/scenes"
python3 scripts/verify-table-next.py --network --logs "$OUT/net"
python3 scripts/verify-table-next.py --render "$R/traces/cinema-normal.json" --render-test profile --render-test fixed_cast --render-test short --render-test buffered
python3 scripts/verify-table-next.py --render "$R/traces/cinema-normal.json" --render-test profile --render-test fixed_cast --render-test loop --render-test overlay
python3 scripts/verify-table-next.py --render "$R/traces/cinema-normal.json" --render-test profile --render-test fixed_cast --render-test capture --logs "$OUT/stills"
python3 scripts/verify-table-next.py --render "$R/traces/cinema-fast.json" --render-test profile --render-test fixed_cast --render-test check_sound
bash "$R/replay-load.sh"
(cd "$R" && shasum -a 256 -c SHA256SUMS)
```

本地另执行了 `stage_replay.py --background`、`phone.py`、`phone_metrics.py`、`assess.py`、`aggregate.py` 和 `av-final.py`。前两项需要新建临时目录、唯一包名和一次性密钥。手机从首次设备查询计时，528 秒内结束采集，额外保留清理窗口。10 分钟内没有第二次安装。导出临时项目、密钥和 APK 不随交付物保留。

[修改清单](changes.md)和[14 文件副本](../../../../client-godot/build/table-pacing/changes.zip)以本次开始时的未提交工作树为基准。[本次补丁](../../../../client-godot/build/table-pacing/pacing.patch)只含这次改动。[源码及回退核验](../../../../client-godot/build/table-pacing/logs/source-final.log)对比 Mac、Android 暂存项目和当前 11 个脚本及测试，另在隔离副本正向应用和反向恢复，逐字节复核。若需回退，先保留其后编辑并在仓库根执行下列预检，成功后再反向应用。冲突时逐项合并，不重置整个工作树。

```bash
git apply -R --check client-godot/build/table-pacing/pacing.patch
git apply -R client-godot/build/table-pacing/pacing.patch
```

回退后复跑场景、网络和原速检查。无需迁移正式数据或服务端。尚未覆盖每模式三轮各 30 分钟、其他机型、真人反应和听感、真实切网与长时间温控。高负载绘制、首次安装候场和偶发长帧仍需排查。未部署、发布正式安装包或推送。
