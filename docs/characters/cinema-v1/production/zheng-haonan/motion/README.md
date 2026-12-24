# 郑浩南 · 动态素材审片

[31 段逐项预览](index.html) · [带编号连播](review.mp4) · [播放清单](manifest.json) · [完整素材库](../index.html)

C03 保留游戏已用的 B2。新增资源只进入制作区。D、T 段主题音乐和下方编号只用于审片。单件立绘与牌桌动作无声。每段都有 Godot 可用的 Theora 版本。

| 来源 | 片号 | 状态 |
|---|---|---|
| 29 段新拍 H3 | D01–05，T01–10、T12–16，C01–02、C04–10 | 均已出片待审。T09另插入旧版手部镜头 |
| B2 | C03、T11 | 已定稿全下和 1.2 秒短动作，两者互斥 |

## 审片重点

- C01 回头招呼，C02 加注手部特写，C04 越肩对峙，C05 与 C08 一笑一收，C06 转向同伴，C07 起身邀请全场，C09 直面失利，C10 推椅离开。C02 只用筹码声，其他电影片使用对应 MiMo 干声。C07 从 0.9 秒起铺 M04，V49 在 2.73 秒进入。普通话口型需结合真机声音延迟听审。
- D01、D02、D04、T02、T04 以动作相近的入出点交叠循环。D05 选抬下巴段往返循环。D03 为单次回头整理衣领。
- T09 母片里筹码变成两叠扑克。前 12 帧保留新拍抬眼，后 18 帧切旧 A 版推筹手部特写，以 insert.mp4 为剪辑输入。
- T12 逆剪至翻腕阶段，只有收到公开事件后才由牌桌展示真实牌面。T14 裁去母片中的固定牌点。不要把母片直接投放。T11 从 B2 的 0.4 秒处起取，压至 36 帧，无声短版。
- 运行用 Theora 无声视频，声音独立。manifest.json 的 runtime 从项目根目录解析，preview、clean、score 从郑浩南素材库目录解析。voice 对应 voice-mimo-full 同名 WAV，voice_ms 从视频起点计。不得叠播混音预览和干声。
- 每个编号目录内保留 recipe.json、edit.json 与转码。prompt.txt 为实际提交文本。早期补剪仅归档，见 archive/first-edit.mp4、alternate.json 与 scripts/cinema/zheng-cuts-first.json。第一次返回 1008 的 15 个任务已补拍成功，当前版本不再使用 alternate.mp4。

## 离线重建

项目根目录执行下列命令。需要 Python 3、FFmpeg、ffprobe，完整 FFmpeg 可用 FFMPEG 环境变量指定。所有操作仅重建制作区，不触发付费任务。

```sh
python3 scripts/cinema/finish-zheng-motion.py
python3 scripts/cinema/zheng-library.py --reel
```

[H3 手册](../../../h3-production.md)记录账户与参考素材规则。原始分镜由 scripts/cinema/zheng-motion.mjs 保存。单项请求预检示例为 node scripts/cinema/character-h3.mjs --dry-run zheng-haonan h3-c07。生成包可在 zheng-library.py 后追加 --zip 与压缩包路径。
