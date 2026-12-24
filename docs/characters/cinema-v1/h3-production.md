# C03 全下演出制作手册 · MiniMax H3

[768P 分镜制作标准与郑浩南全押示例](camera-script.md) · [官方与 888API 三版审片](production/zheng-haonan/c03/performance/h3-motion/test-888/README.md)


[郑浩南 B2 游戏定稿](production/zheng-haonan/c03/performance/h3-motion/b2/zheng-allin-b2.mp4) · [实际提交提示词](production/zheng-haonan/c03/performance/h3-motion/prompt.txt) · [H3 母片](production/zheng-haonan/c03/performance/h3-motion/master.mp4) · [五人分镜与剪辑标准](shot-language.md)

## 版本管理

| 版本 | 镜头 | 用途 |
| --- | --- | --- |
| h3 · A | 正面中近景定机 | [旧版存档](production/zheng-haonan/c03/performance/h3/zheng-allin-h3.mp4) |
| h3-motion · B | 面部特写起，肩膀启动时拉开 | 初剪 1.8 秒，存档 |
| h3-motion/b2 · B2 | 同一母片，保留松手、回收、对视 | 牌桌与预览共用，2 秒 |

新试拍使用独立目录。先看无声画面能否读懂人物决定，再听普通话是否压准动作。新版获认可之前保留正式版。每人独立生成，避免套用郑浩南的面孔、音色和肢体习惯。

### 郑浩南 A/B 审片

[B2 收尾修订版](production/zheng-haonan/c03/performance/h3-motion/b2/zheng-allin-b2.mp4) · 2 秒，30 fps，共 60 帧。沿用 B 版母片，起点从第 0 帧移到第 2 帧，结尾从第 84 帧延至第 95 帧，保留双手离开筹码、回收和对视。V34 从 433 毫秒进入，配乐从 1.48 秒淡出。执行 `bash scripts/cinema/finish-zheng-h3-b2.sh` 可重建。

[上下同步对比](production/zheng-haonan/c03/performance/h3-motion/compare.mp4) · [B 版有声短片](production/zheng-haonan/c03/performance/h3-motion/zheng-allin-h3-motion.mp4) · [B 版 H3 原片](production/zheng-haonan/c03/performance/h3-motion/master.mp4)

A 在上，B 在下。第 1 遍原速听 A，第 2 遍原速听 B，第 3 遍无声半速看动作。两版各 1.8 秒，共用 V34 和 A 版配乐音效底轨。B 的抬眼与开口清晰，镜头后拉发生在发声时，双手出场比 A 晚。推筹末端蓝筹下缘仍有裁切。

B 版原片 107 帧、24 fps。以 0 为首帧，0–23 与 46–85 取偶数帧，24–45 保留全部口型帧，按 30 fps 输出 54 帧。第 38 帧变为第 26 帧，V34 从 467 毫秒进入。下列命令仅供历史对照。项目根目录执行以下命令可重建 B 版与对比视频，无需调用 API。

```sh
bash scripts/cinema/finish-zheng-h3-motion.sh
bash scripts/cinema/compare-zheng-h3.sh
```

## 电影特写的表演与镜头

一次动作只安排一次明确的机位变化。固定焦段，先让观众看见人物做决定，再揭示筹码如何被推出。演员迎着镜头前倾，摄影机向后让出空间，机位停下来时筹码仍在靠近。避免一开始就推镜再退镜。保留真实透视和轻微景深变化。

| 目标时间 | 观众看什么 | 导演与摄影要求 |
| --- | --- | --- |
| 0–0.35 秒 | 他决定了 | 面部约占画高八成。眼睛在上三分线，嘴和下颌不裁切。先动眼，再动眉，咬肌收紧一下。 |
| 0.35–0.95 秒 | 重音落在出手上 | 角色开口时保留唇纹和下颌细节。肩膀启动才拉开，拉开后看清手掌贴上筹码。 |
| 0.95–1.45 秒 | 筹码冲向对面 | 摄影机刹停，肘关节继续伸直。发丝和衣袖延迟回落。掌根卸力，三摞筹码沿毡面滑停，画面底部留足余量。 |
| 1.45–2 秒 | 谁也不退 | B2 比原提示词多留尾段。松手后双手退回，嘴闭合，目光仍锁住对面。 |

允许将眼神变化、停顿和出手速度略微放大。每个角色挑一个动作作为重音。不要同时放大嘴、眉、头、手和摄影机。通过真实材质、眼神光和有层次的暗部保持九十年代港片质感。若拉镜导致换脸、手指变形或动作被裁，退回已通过的固定中近景重新试拍。

## 五人动作设计

以上时间和拉镜仅用于郑浩南 C03。其余镜头按[五人分镜表](shot-language.md)选取。

## 准备参考与提示词

在 `production/<人物目录>/` 下准备以下素材。

- `frames/T09.png` 用作脸、发型、服装、光位、桌面和起始坐姿主参考。用 S01 标准照校对人物比例，用 S08 核对饰物。避免将灰棚光带入电影镜头。
- `frames/T11.png` 仅指导动作终点。确认两图分缝、肤色、衣领、主光方向、筹码颜色与顺序一致。若 T09 不适合该角色，先准备对应同机位起始图。
- `c03/performance/<版本>/prompt.txt` 记录实际输入。可从特写稿另存，逐项替换脸部特征、造型、习惯、重音和镜头落点。不要让“全程双手入画”和“面部占画高八成”同时约束首帧。
- `c03/performance/<版本>/reference.wav` 使用该人物的 MiMo 普通话干声。文件缺失时，脚本用 `voice-mimo-full/V34.wav` 前置 240 毫秒静音，末尾补至 4 秒。先确认这句的实际内容、时长和表演，逐字匹配提示词。配乐与碰撞声留到后期。

## 直接调用国际站 API

使用 Node.js 22.9+、FFmpeg 和 ffprobe。在项目根目录执行。脚本将图像和音轨作为 Base64 参考直接提交到 [MiniMax 官方创建接口](https://platform.minimax.io/docs/api-reference/video-generation-v2-create)，通过[查询接口](https://platform.minimax.io/docs/api-reference/video-generation-v2-query)取回视频。请求为 MiniMax-H3、768P、16:9、4 秒、带声音。两张图都用 reference_image，音频用 reference_audio，不混用首尾帧模式。

积分账户使用环境变量 `MINIMAX_SUBSCRIPTION_KEY`，按量账户使用 `MINIMAX_API_KEY`。优先读取环境变量，其次读取 Git 忽略的 `docs/private/minimax.env`，同一来源优先积分密钥。不要把密钥放进提示词、命令参数、资源或日志。402 时核对所选账户的余额，不自动换账户扣费。

```sh
# 校验文件并构造请求，不联网
node scripts/cinema/character-h3.mjs --dry-run zheng-haonan h3-motion

# 确认提示词后再运行。新任务消耗额度，脚本会轮询并下载 master.mp4
node scripts/cinema/character-h3.mjs --submit zheng-haonan h3-motion

# 中断后只查询已保存的任务
node scripts/cinema/character-h3.mjs --resume zheng-haonan h3-motion
```

任务按人物和版本隔离。已有母片直接返回，已有任务号只查询。空任务文件表示提交状态不确定，先查平台记录，避免重复计费。新一轮使用新版本目录，例如 h3-motion-v2。其他人物替换目录参数，提交前先完成各自参考图、台词和提示词。

## 后期、接入与验收

1. 用 ffprobe 查实际帧率和时长。逐帧看眉眼、开口、手掌接触、松手和闭口。记录重音位置。不要只按接口请求的时长剪辑。
2. B2 母片为 107 帧、24 fps。帧号从 0 开始，2–22 取偶数帧，24–45 全留，46–92 取偶数帧，93–95 连续保留。共 60 帧，按 30 fps 输出 2 秒。等比缩放后左右补窄边。口型段与收手末段不跳帧。
3. 母片第 38 帧即成片第 25 帧，“押”字开口约 833 毫秒。减去 MiMo V34 干声的 400 毫秒，起声为第 13 帧，增益 +3 dB。底轨沿用 A 版呼吸，392 毫秒进入，M06 从 545 毫秒进入，M03 从 1.48 秒起淡出 520 毫秒。游戏画面淡入 67 毫秒、淡出 133 毫秒。其他镜头按各自波形重算。
4. 保留 master.mp4、clean.mp4、score.wav、混音预览和实际提示词。验收后才转入客户端。正式包使用 1024 × 576 无声 Theora 加独立配乐和 Voice 通道。切勿将混音预览再次叠加人声。新角色按实际角色 ID 接入独立资源与时点。
5. 下列命令只用于郑浩南已通过的 B2 版本，不发生成请求。安装脚本需要支持 libtheora 的 FFmpeg，可通过 FFMPEG 指定二进制路径。

```sh
bash scripts/cinema/finish-zheng-h3-b2.sh
bash scripts/cinema/install-zheng-h3.sh
godot --path client-godot --headless --import
godot --path client-godot --headless res://tests/zheng_voice.tscn
```

运行检查覆盖 16:9、起声位置、普通语音增益恢复、独立语音开关、连续全下合并、新一手打断和 2 秒退出。真机复核声音设备延迟、解码首帧、掉帧、九人桌遮挡和操作响应。
