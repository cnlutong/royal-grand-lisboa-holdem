# 音画和触感复验

2026-12-26，基准 `51112634` 加本地 S1–S3 改动。macOS 27.3 arm64，Godot 4.8.stable.official.6b1d9928d 无头模式，FFmpeg 9.1，Python 3.15.2。输入限于项目音库与合成快照。未生成、改写、变速或截短音频文件。以下 `logs/` 指本轮隔离证据目录。

## 选句与听审

[逐条核验表](takes.md) 包含七人各七类动作两条，以及荷官七句。读 840 个角色 WAV 的实际帧数与采样率，共 280 条满足短句时间窗。入选的 98 条角色句长 0.430–1.680 秒，常规上限 1.1 秒，全押上限 1.7 秒。无满幅或空音频。表内 RMS 和端点均取自源 PCM。游戏按原速与原始取样起点播放，互斥使用原 Voice 总线。

- 代理按角色、事件和台词编号逐组听审，审听副本以原速单声道 16 kHz 输出，片间留空 150 ms。先核对清单、文件与动作，再检查读音、首尾、语言和明显失真。未用自动通过代替真人评价。
- 李国荣 V31 的「不跟」听似「是跟」，换用 V30 和 V32。陈瑶 V27 齿音含混，换用 V29 和 V28。荷官 flop-0 首字不清，使用 flop-2。山鸭在全押时长内只有 V37 和 V86，V37 前半句听似「还投什么」，后半句「全押」清楚。V86 是角色化口语「都给我上」。这两条及日语音色须重点真人复核，屏幕仍由行动快照明确显示全押。
- FFmpeg EBU R128 逐句测量的响度中位数按编号 0–6 分别为 −24.8、−23.9、−22.9、−23.6、−24.2、−19.9、−20.0 LUFS，荷官 −13.7 LUFS。极速仅播放时对角色 5、6 减 4 dB，荷官减 10 dB，叠加用户独立音量。正常模式和语聊混音不变。短语统计仅作校准，不能推断耳机和手机外放效果。

## 执行与结果

在已导入资源、独立项目名、用户目录及 loopback 的隔离副本执行。每场景独立进程，超时 90 秒，逐一核对退出码、脚本错误及通过标记。

```bash
python3 scripts/check-fast-voices.py --loudness
for scene in fast_audio turn_haptics table_sound table_motion dealer room_transition cast table_pilot
do
  godot --headless --path client-godot "res://tests/$scene.tscn"
done
for option in --paced --paced-alt
do
  godot --headless --path client-godot res://tests/fast_audio.tscn -- "$option"
done
```

|范围|结果与证据|
|---|---|
|V01|正常桌演出、轮换、静态和音效状态回归通过。角色库 474 段影片、840 WAV，荷官 12 个片段并跨待机循环。见 `logs/media-{cast,dealer,table_sound,table_motion,table_pilot,room_transition}.log`。首次建桌旧载荷缺 config，`media-home-red.log` 记录 5 项连锁失败，修复后房间过场 0 失败。|
|V02–V04|旧逻辑收到极速快照后 4 项失败，见 `logs/media-fast_audio-red.log`。修复后 `media-fast_audio-smoke.log` 通过 98 句两轮轮换、0/50/100 音量、总静音、游戏语音开关、全押跟注、迟到、抢占、座位替换、恢复、后台、下手和 20 次跨模式组件循环。极速片源请求和 SFX 启动为 0。模拟故障分别记录 muted、busy、late、preempted、missing。独立检查极速播放未改写正常口型轮换或重复冷却。|
|V03|最初 SceneTreeTimer 在忙碌主机将 1,800 ms 窗提前到实际 1,672 ms，导致山鸭 V37 未收到 finished，见 `logs/media-fast_audio-red-clock.log`。改用单调时钟，保留原始判定和时长。两轮各 49 次按 1,200/1,800 ms 间隔注入，98/98 收到原速完成信号，零漏句和抢占。见 `media-fast_audio--paced.log` 与 `media-fast_audio--paced-alt.log`。|
|D04|两档对有效回合和最后 5 秒去重。无时限、预选已提交、旁观、关闭、离线、后台和同轮刷新均做断言。见 `logs/media-turn_haptics.log`。使用探针记录调用，不触发测试主机振动。|

无头信号和素材听审均不能替代真人听审、真机振感、真实设备解码计数、口型与双端语聊。以上缺口须按 Q2、Q3、Q5 独立验收。荷官所需 `manifest.json` 和 `99/*.wav` 为原项目本地素材，干净检出若缺失请先恢复本地素材依赖。缺资源时运行时只保留文字并记录诊断。
