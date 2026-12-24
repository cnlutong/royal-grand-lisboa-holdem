# 郑浩南 ALL IN · 888API 与官方 B2

[游戏尺寸有声连播](game-review.mp4) · [同步原速与半速](compare.mp4) · [未经时间重剪的母片对照，静音](masters.mp4) · [四个时点](frames.jpg)

| 样本 | 母片 | 两秒版 | 费用 |
|---|---|---|---|
| A 官方 B2 | [1344×768](../master.mp4) | [游戏现用](../b2/zheng-allin-b2.mp4) | 历史样片 |
| B 888API | [1344×768](768P/master.mp4) | [较早开口](768P/game.mp4) | ¥0.22 |
| C 888API | [2560×1440](2K/master.mp4) | [推筹和开口重叠](2K/game.mp4) | ¥0.34 |

三版沿用同一[原提示词](../prompt.txt)、T09、T11 和 reference.wav。每条请求 4 秒，实际收到 107 帧、24 fps。两家独立生成，表演、构图与运镜都有差别，不能单独归因于分辨率。两份 request.json 记录发送设置与四个本地文件的校验值，不含临时上传链接。768P 用固定型号和 ratio，显式传 resolution 返回 HTTP 400。账单的 size 标签为 720x1280，但文件实测为 1344×768 横幅。

两秒版各选 60 帧，按 30 fps 播放。B 的 V34 在 100 毫秒进入，A 与 C 均为 433 毫秒。三版共用 B2 底轨。游戏尺寸对照先解码实际 1024×576 Theora，再另加标题条，未改动客户端。B 抬眼与喊声紧贴，C 双手提离桌面后收回，A 抬眼更有停顿，喊声和手势更容易分辨。常规选 768P，优先在提示词内安排景别与落幅。

从项目根目录运行 python3 scripts/cinema/compare-zheng-888.py 可离线重建。node scripts/cinema/zheng-888.mjs 默认只报价。密钥读取 API888_KEY 或 Git 忽略的 docs/private/888api.env。已有母片不会二次提交。生成默认仅 768P，同一对比实验中额外生成 2K 需要显式 --include-2k。任务号在 docs/private 内。来源见 [888API 文档](https://888api.xin/docs)。
