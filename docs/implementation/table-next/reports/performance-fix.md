# 正常模式性能复测及回退

> 2026-12-26 后续[翻前与整手复测](preflop.md)已达到 OnePlus 短测 P95 目标，Mac 高负载仍待验证。下文保留当时的数字和结论。

2026-12-26 CET · 基于 S0–S5 交付时的工作树，HEAD 为 `51112634`。本页所有 `logs/` 和 `video/` 路径都在[本次证据目录](../../../../client-godot/build/table-perf/)。[首轮性能数据](performance.md)及其存档保持不变。

**首手摊牌长帧已明显缩短。Mac 原速及遮挡测试未再出现秒级停顿。Q5 暂不签收。** OnePlus 正常模式整手 P95 仍有两轮超过 20 ms，Mac 重负载样本仍有超过 500 ms 的停顿。按要求只做一轮限时手机测试。没有修改素材、码率、音量、画质档、着色器、牌局时序、思考时间和行动保护。

## OnePlus 13 同机对照

手机使用窗口为 02:43:00 至 02:51:41，含安装等待及清理共 521.31 秒。USB 连接 PJZ110，Android 17，1080×2376，Vulkan 1.3.284，Adreno 830，Godot 4.8 Mobile，游戏中采样为 60 Hz，引擎上限 60。亮度读数 2017，音乐流 10，电量 100%，电池温度 31.9–32.6°C，采样热状态为 0。未改系统设置。仅使用隔离回环地址、合成观察者和独立的临时调试应用 `com.dp.coldtable.kkf43`，无麦克风权限。首次安装等待系统确认超出命令超时，随后确认包及 UID 后继续，按最早开始时间计时。已卸载并检查包不存在。见 [用时与清理记录](../../../../client-godot/build/table-perf/logs/mobile-window.log)。

每轮重新启动进程，以相同双人全押脚本原速播放到下一手。以相邻主循环的单调时钟差计算帧耗，分位取从 0 起第 floor(n × p) 项。CPU 的绘制前后信号用于定位耗时区间，包含系统等待，不能代表纯 GPU 执行时间。本机顺序测量，未随机交叉，进程冷启不能保证清空系统缓存。表内时间单位 ms，PSS 为每轮两次定时采样中较高读数，单位 KiB。

| HEVC 冷启 | 帧 | P50 | P95 | P99 | 整手最长 | >100 | 摊牌最长 | 该帧绘制段 | 摊牌首镜出现 | PSS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 修复前 1 |1710|16.622|32.431|34.306|108.377|1|108.377|54.810|165.607|551948|
| 修复前 2 |1702|16.627|32.583|34.898|117.672|1|117.672|67.166|149.137|533233|
| 修复前 3 |1713|16.628|32.522|33.913|82.846|0|82.846|56.888|149.423|533107|
| 修复后 1 |1715|16.624|32.385|34.392|71.186|0|50.088|22.969|166.082|553735|
| 修复后 2 |1789|16.609|17.944|33.195|68.497|0|50.080|28.664|149.003|556447|
| 修复后 3 |1719|16.604|32.652|33.971|88.018|0|33.770|26.508|132.430|547950|

- 从每轮首手摊牌中取最慢一帧，三轮中位从 108.377 降至 50.080 ms，缩短 53.8%。整手 P95 中位从 32.522 到 32.385 ms，仍超出 20 ms。修复后三轮 5,223 帧，6/6 次授权同帧可点，最慢 13.212 ms。仅计算应用快照到可操作控件，不含网络、屏幕扫描和人员反应。此前后样本分别在 `logs/android-before-{1,2,3}.log` 和 `logs/android-dense-{1,2,3}.log`。
- 三轮摊牌均为 T15，探针每轮记录 51 次画面更新，修复后同步音轨处于播放状态的主循环为 122、123、123 帧。首镜出现取活动视频位置首次为正的观测时刻，存在一帧采样误差。首镜出现中位 149.423 → 149.003 ms。没有移除或延后镜头以规避首帧。前后 HEVC 包 947 个 MP4 逐个对比字节摘要一致，见 `logs/dense-assets.log`。真人外放、口型和听感待验。
- 首手结算的画布管线新增计数均为 0。最初使用离屏默认倍率预热，HEVC 两轮仍有 119.100、99.641 ms 的摊牌长帧。改用当前视口的实际字体倍率后，最慢帧的绘制段中位由修复前 56.888 降至 26.508 ms。支持高密度屏字形首用为重要因素。其余开销仍包括主线程布局、编解码、提交与系统调度。翻前两轮 P95 高于 33 ms，C02 附近有首次管线编译记录，后续需单独跟踪。采样 PSS 中位 533233 → 553735 KiB，短测无法归因为特定缓存或推断长期曲线。
- OGV 中间版三轮摊牌最慢 154.290、102.911、138.963 ms，使用默认倍率，单独记录。未在手机上再跑 OGV 最终倍率版。极速 HEVC 对照 1 手，1536 帧，P95 17.278 ms，长帧 0，演出活动和预热批次均为 0，语音调度 9 次，1 次让位，按钮 2/2。见 `logs/android-default-*.log`、`logs/android-after-*.log`、`logs/android-dense-fast.log` 和 [汇总](../../../../client-godot/build/table-perf/logs/mobile-metrics.txt)。
- 各次调试包导出完成后仍有 EditorSettings 读取 `shutdown_adb_on_exit` 错误。独立检查了 v2 签名、包名、权限和实际运行，见 `logs/android-*-build.txt`。显示模式采样管道只取第一条时出现 broken pipe，日志保留有效行及诊断。无应用崩溃或脚本错误。
- 手机计时结束后，逐帧复查又修正了底池筹码垂直对齐和飘字位置，整理了牌面阴影条件及预热入口的重复判断。最终工作树重新跑过桌面回归。手机数据只对应上述性能改动，尚未覆盖最后的布局调整。

## Mac 窗口恢复

在 Apple M6、macOS 27.3、Metal 4.0、Godot 4.8 上，最初原速摊牌复现 1022.625 ms，其中 1017.953 ms 落在绘制前后信号之间。用第二个测试窗口短暂遮住牌桌，又复现 1003.940 ms。此前调用栈有 `CAMetalLayer nextDrawable` 等待。缩短队列并双缓冲仍有 1017.989 ms，只按焦点动态切换也有 1029.375 ms，未采用。见 `logs/initial0-stock-normal.log`、`logs/cover0-*.log`、`logs/dynamic1-stock-normal.log` 及[首轮样本](../../../../client-godot/build/table-next/logs/metal.txt)。

只对 macOS 设置从启动即限制 60 fps，关闭引擎窗口垂直同步等待。游戏主场景原本就是 60 fps，保留 Metal、帧队列 2 和交换链 3，移动端仍走原有同步。需在不同刷新率和外接屏下真人观察撕裂与均匀性。窗口提交策略可独立回退。

| 样本 | P95 ms | 最慢 ms | 结论 |
|---|---|---:|---|
| 原速正常，三次独立启动 |18.298 / 18.197 / 18.187|29.532|5485 帧，摊牌最慢 20.119 ms，按钮 6/6，`logs/live-*.log`|
| 正常模式 5×20 次快速重置及 15 次遮挡 |21.978–24.437|57.634|无 >100 ms，按钮 200/200，第 20 次静态读数均低于第 4 次，`logs/overlay-[1-5].log`|
| 极速 20 次重置及 3 次遮挡 |19.668|36.594|演出活动为 0，按钮 40/40，`logs/overlay-fast.log`|
| 个人关闭演出 / 正常分池 |17.461 / 17.689|83.049 / 27.718|分别核对个人开关和多池脚本，`logs/reduced.log`、`logs/side.log`|

快速重置跳过手内等待，只检验清理、恢复和输入。正常原速组之外，打包及主机采样重叠时，原同步三轮最长分别 679.802、3390.551、120.723 ms。调整同步后为 24.992、568.320、24.762 ms。另一次并行 Android 导出时有 792.372 ms。568 ms 样本中 566.715 ms 在绘制后到下一轮开始之间，792 ms 样本中 791.750 ms 在绘制前，均有别于最初的 Metal 等待。主机采样与长帧没有精确时间对齐，不能确定唯一原因。见 `logs/compare*-normal.log`、`logs/steady*-normal.log`、`logs/host-sample.txt`。保留超过 500 ms 的风险，需在高 I/O、切显示器和长时间前后台切换下复测。

**最后一次布局修正后复跑**　原速三轮共 5476 帧，P95 分别 17.522、17.606、17.712 ms。最慢一帧 27.651 ms，摊牌最慢 22.726 ms，6/6 次授权可点，最慢 3.912 ms。额外 3×20 次快速重置及 9 次遮挡，P95 23.122–23.601 ms，最长 43.710 ms，按钮 120/120。第 20 次静态读数比第 4 次最多增加 220 字节。极速快速重置 P95 20.138 ms、最长 46.999 ms。原速分池 P95 17.720 ms，最长 24.407 ms。均无 >100 ms。见 `logs/final-live-*.log`、`logs/final-overlay-*.log`、`logs/final-side.log`。

## 画面、声音与操作复核

在离线副本固定角色选片随机源 51112634，用相同观察者脚本在 430×932、30 fps 录制 30.70 秒。初次以系统时间计算倒计时，两版录制速度不同，351 帧不等。再仅在副本把读取墙钟的时间统一为 1700000000 + 录制帧号 / 30。结果可在 [修复前回放](../../../../client-godot/build/table-perf/video/before.mp4) 和 [修复后回放](../../../../client-godot/build/table-perf/video/normal.mp4) 查看。录制数据不用作性能样本。

1. 以 FFmpeg 从原始 AVI 提取逐帧校验，固定时钟后性能版仅 68 帧不同，定位到底池筹码原先偶尔上跳。将 HBox 中的筹码固定为垂直居中。复查又发现净输赢浮层会盖住底池数字。改为使用倒计时与本人牌型之间的空白区域，按显示空间约束位移和缩放，保留正负、完整数字、上浮或下落、回弹和淡出。详见[原先的摊牌](../../../../client-godot/build/table-perf/frames/before.png)、[更新后的摊牌](../../../../client-godot/build/table-perf/frames/showdown.png)。
2. 最终工作树与修复前同一镜头的上部 430×304 演出区 921/921 帧一致，原始 PCM 的 1842/1842 块一致，峰值均为 −1.0 dB。完整画面有 602 帧差异，差异范围集中于底池筹码，以及其中 35 帧的浮层。检查的是转码前数据，MP4 仅作预览。见 `logs/final-visual.log`、`logs/final-bounds.txt`、`logs/visual-compare.log` 和 `logs/*.md5`。
3. Godot 24/24 场景回归通过，包括 474 个镜头、840 条语音、荷官 12 个片段、115 项摊牌聚焦、80 项操作意图和 37 项发包保护。256 个布局场景共 23,776 项检查，含正常模式飘字的 61 个动画采样点、正负金额及 8 位数。启动帧首次触发过一次动画断言，保留 `logs/target.log`。改为引擎起帧后再创建测试动画，原 250 ms 可见检查和 500 ms 清理等待不变，独立复跑 5/5，完整回归两遍均通过。详见 [最终回归](../../../../client-godot/build/table-perf/logs/complete.log) 及 `logs/complete/`。
4. HEVC Java 队列三轮各 20,000 帧并发读写，含时间戳、迟帧选择、会话隔离及交接覆盖检查，每轮使用 5 块独立像素内存，待取深度仍为 3。见 `logs/final-framequeue.log`。未调整采样率、循环时长或音视频同步时钟。未因本次改动重跑服务器全套或真人长测。

## 实际差异

路径相对项目根目录，14 个实现与测试文件，另有以下 5 份台账和报告。

| 文件 | 作用 |
|---|---|
| `client-godot/project.godot` | 仅 macOS 的帧率上限及窗口同步覆盖 |
| `client-godot/scripts/fx/{FxDirector,TableMotion}.gd` | 在本人无需行动、前台正常桌、允许演出时每帧准备一批公开固定字形，共十批。使用实际倍率、原字体和描边，不读未来结果。限制结算浮层范围 |
| `client-godot/scripts/ui/{ChipStackView,TablePortrait,PlayingCardView,TableView,DealerStage}.gd` | 复用筹码拆分和同款牌面样式，避免重复刷新头像、秒数及颜色，保留逐帧进度条。纹理对象更换时才重新绑定，仍逐帧更新图像与渐变。调整底池和飘字布局 |
| `scripts/cinema/hevc/TableDecoder.java` | 每会话独立缓存，下一次取帧才归还已交接的像素数组，复用解包行和音频临时数组 |
| `scripts/cinema/hevc/tests/FrameQueueTest.java` | 新增 JDK 并发回归 |
| `client-godot/tests/{pace_render,table_motion,table_readability}.gd`、`scripts/verify-table-next.py` | 增加分街及绘制阶段探针、窗口遮挡回放和布局检查，产品构建不包含测试场景 |
| `docs/implementation/table-next/acceptance.md`、`reports/{changes,performance,verification,performance-fix}.md` | 追加台账、保留首轮数据，本报告为新增 |

## 复测和回退

已导入 Godot 4.8 资源，设置 GODOT 指向可执行文件，JDK 17 和 Android SDK 36 可用。在项目根目录执行以下命令。原速和遮挡分别按表中轮次重复。

```bash
trace=client-godot/build/table-next/traces/final-traces
python3 scripts/verify-table-next.py --logs "$TMPDIR/dp-scene-results"
python3 scripts/verify-table-next.py --render "$trace/cinema-normal.json" --render-test profile
python3 scripts/verify-table-next.py --render "$trace/cinema-normal.json" --render-test loop --render-test overlay --render-test profile
python3 scripts/verify-table-next.py --render "$trace/side-normal.json" --render-test profile
classes=$(mktemp -d)
jar="$ANDROID_HOME/platforms/android-36/android.jar"
javac -cp "$jar" -d "$classes" scripts/cinema/hevc/TableDecoder.java scripts/cinema/hevc/tests/FrameQueueTest.java
java -cp "$classes:$jar" com.godot.game.FrameQueueTest
git diff --check
```

Android 沿用[隔离复测步骤](performance.md#移动复测入口)。打包到临时副本，使用独立应用 ID、独立调试密钥、关闭录音权限和发现，入口只指向回放测试。HEVC 需使用已有编码文件和清单，并在临时模板放入对应 `TableDecoder.java`，启用 `all_hevc`。测试包私有 `files/pace.txt` 指定 `normal profile` 或 `fast profile check_sound`。系统安装确认由机主处理，结束时只卸载本次专用包。

[增量归档](../../../../client-godot/build/table-perf/performance-changes.zip)包含本次 19 个文件。[增量补丁](../../../../client-godot/build/table-perf/performance.patch)以 S0–S5 首轮工作树为起点，不覆盖用户的初始改动。回退时先在副本上执行以下检查，有冲突则逐项合并，不要强制还原整个工作树。

```bash
patch=client-godot/build/table-perf/performance.patch
git apply -R --check "$patch"
git apply -R "$patch"
```

只回退桌面帧同步可在上述命令中加 `--include=client-godot/project.godot`。只回退 Android 缓存同时撤回 Java 实现差异与对应测试，并在隔离副本重新导出。无服务端、数据库或用户存档迁移。未发布、部署、提交或推送。后续重点为手机翻前尾延迟、桌面高负载停顿、不同刷新率显示、手机最终布局和长期温控，原 Q5 中档手机、iPhone、跨端和真人缺口仍保留。
