# 莉莎 · 牌桌荷官

[待机与大厅循环](loop.mp4) 21.75 秒，静音。[操作与普通话配音](actions.mp4) 30 秒，按下表顺序串联。两段均为牌桌上部合成预览，实际游戏叠加手牌、公共牌、筹码、音效和界面。

| 事件 | 条数 | 语音 |
| --- | ---: | --- |
| deal 开局发牌 | 2 | 发牌 / 祝您好运 |
| flop 翻牌 | 2 | 翻牌 / 翻牌来了 |
| turn 转牌 | 2 | 转牌，两种语气 |
| river 河牌 | 2 | 河牌 / 最后一张 |
| win 本人独赢 | 1 | 恭喜您 |
| split 平分 | 1 | 平分底池 |
| wink 点击荷官 | 2 | 运气不错嘛 / 手气真好呢 |

## 播放规则

- 角色 ID 99。大厅和荷官共用固定机位，三个 8 秒原片各叠化 18 帧，组成 522 帧循环。操作只覆盖中央区域，背景继续播放。牌点与结算取自对局数据。
- FxDirector 监听发牌和公共牌事件，保留实时牌局节奏。新阶段可打断旧动作。玩家重要演出优先。仅单底池且没有玩家演出和语音占用时播报结果。点击冷却 3 秒。
- DealerStage 按事件轮换，读取 assets/voices/dealer-motion.json 的语音序号和延迟。关闭高画质时使用静态牌桌，隐藏牌桌时释放视频。静音和语音开关由 AudioManager 统一处理。

## 复用与验收

从项目根目录运行。已有 master.mp4 可直接离线重剪，FFMPEG 需支持 libtheora 和 libx264。

```sh
uv run --python 3.12 --with opencv-python-headless python scripts/cinema/dealer-edit.py room actions
uv run --python 3.12 --with opencv-python-headless python scripts/cinema/dealer-review.py
godot --headless --path client-godot res://tests/dealer.tscn
```

新镜头先修改 scripts/cinema/dealer-shots.py，再运行它写出参考图、分镜和原声。node scripts/cinema/cast-888.mjs --dealer --compact 仅检查队列，付费提交另加 --submit 和 --max-cny 预算。首批 888API H3 768P 共 72 秒，¥3.96。每次更换原片后，按实际口型校准 cuts，逐帧复查桌沿的手指、袖口、牌背和残留牌点，重新测循环接缝。loop.json 记录接缝和相邻帧的像素差。真机检查发热、切后台、连发公共牌和切换低画质。
