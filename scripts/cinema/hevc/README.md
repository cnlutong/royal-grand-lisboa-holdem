# 安卓全量 HEVC 构建

在项目根目录执行以下命令。需要已配置的 Godot 4.8 Android Gradle 模板、LiveKit 库、Android SDK、调试密钥、ffprobe 和带 libx265 的 FFmpeg。可用 FFMPEG 和 GODOT 指定路径。音频对比脚本另需 NumPy。

```sh
python3 scripts/cinema/hevc/compare_audio.py
python3 scripts/cinema/hevc/encode_all.py
python3 scripts/cinema/hevc/build.py --reel
python3 scripts/cinema/hevc/build.py
```

在 Mac 上边试玩边构建本地测试包，可运行 `python3 scripts/cinema/hevc/build.py --background`。也可加 `--reel`。此选项用 macOS 的 `taskpolicy -c utility` 设置本次构建的调度等级上限，并在构建副本里把 Gradle 限为 2 个工作线程、2 个逻辑处理器和 1536 MiB 最大堆。首次暂存时，先用 macOS 的写时复制准备素材、插件、导入缓存和 Android 库，随后仍执行全量目录同步和影片校验。非 APFS 卷可能退回常规复制。导出时间可能变长。它不会改写原工程、用户 Gradle 配置或系统策略，不能与 `--stage-release` 同用。测量发布性能时仍需单独跑一次无并发构建的对照。

生成目录为 client-godot/build/hevc。probe.apk 自动试播八个有声动作，覆盖七位角色及两种遮罩尺寸，随后检查荷官发牌、转牌、进出房、角色馆和跨周期背景。使用 adb logcat 查看 DPProbe 与 DPVideo。DP-HEVC-test.apk 为可玩版，两者共用独立测试包名 com.royalgrandlisboa.holdem.hevctest、使用本机调试证书。仅用于内部测试，不能作为官网更新包。构建脚本同步并更新生成目录中的 stage，不能在该目录存放手工修改。

## 资产与质量

旧清单中的 .ogv 路径作为逻辑键，assets/voices/hevc.json 将其映射到包内 MP4。内测包内没有 OGV 副本。全量 947 条含角色馆 474、牌桌 425、肖像 21、房间 14、荷官和背景 13。保留源分辨率、帧率和帧数，统一使用 hvc1 Main 8-bit 4:2:0。逐条检查 HEVC 编码、音画长度、帧数、尺寸和亮度 SSIM，牌桌分别检查脸部、桌沿和遮罩。低于阈值时提高码率，仍未达标则拒绝打包。full/results.json 保存原文件及编码器版本指纹、输出哈希、大小与指标。

425 条牌桌同期音轨使用 AAC-LC，48 kHz 双声道 96 kbps。原本无声的视频仍无声，游戏已有独立语音、音乐和音效沿用现有资源。七条中日语样片对比使用相同输入，另试 Opus 80 kbps；compare_audio.py 输出文件大小、解码波形相关系数和采样数差。波形相关性只能作初筛，不能等同于主观听感。

## 播放与兼容

安卓内测通过 all_hevc 启用 MediaCodec。独立会话分别控制背景、荷官、角色、房间，不共享播放时钟。后台线程解码，三帧队列限制峰值。按实际行距和像素间距上传 YUV，GPU 转成 RGB 后交给原有材质。牌桌 AAC 在解码后由 Voice 总线控制，首帧才开始，画面按音频时钟取帧。未输出首帧时如果硬件解码报错，会尝试系统软件 HEVC 解码器。两者都不可用时结束该片，不阻断操作；全量内测包不含 Theora 兜底。原始 OGV 资源保留在源工程供桌面和 iOS 使用。安卓正式包通过 ops/android-beta.sh 调用 encode_all.py 和 build.py --stage-release，在隔离工程使用正式包名和证书，再校验资源映射与哈希。

PJZ110 真机已覆盖上述试播场景。上线前还需在其他 GPU 和 Android 版本上验证首帧、软解、来电打断、长时间多通道解码、游戏音量和遮罩边缘。桌面回归用例仍走标准 VideoStreamPlayer。
