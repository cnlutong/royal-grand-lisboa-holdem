# 玩家角色在 Godot 中的使用

第七位是[三下有芽](production/yume/review.md)，编号 6。日语实装 120 句（含澳门旅拍 V121–V130），覆盖 17 类事件，其余与第六位规格一致。

第六位是[深田很美](production/fukada/review.md)，编号 5，日语，6 张图、72 条基础短片、120 条对白、6 条音乐与拟音、3 条立绘、2 条过场。普通行动 2 秒，全押和大额加注 3 秒，基础视频 24 fps 原速。角色馆的全押已并入演出，另有人物介绍。新增角色用单角色流程，避免旧五人批处理覆盖当前运行清单。

## 原五人历史记录

[完整素材清单](cast-complete.csv) · [运行清单](../../../client-godot/assets/voices/cast.json) · [播放控制](../../../client-godot/scripts/autoload/CinemaCast.gd) · [轮换规则](../../../client-godot/scripts/fx/CastRotation.gd) · [牌桌事件](../../../client-godot/scripts/fx/FxDirector.gd)

客户端复用现有角色编号，0 郑浩南、1 山鸭、2 陈瑶、3 大润发、4 李国荣。已有账号保留数字选择，1–4 的角色外观与声音随客户端更新。旧编号 5–7 迁移至 0。荷官莉莎使用编号 99，详见[荷官动作与循环](dealer/README.md)。

每人 17 张图、66 条视频、120 条普通话、6 条音乐及拟音，共 209 项。另加每人 3 条有声立绘，每人共 212 项，五人合计 1,060 项。郑浩南的 C03 沿用 B2 原片和混音，13/30 秒起声。

## 体验入口

[主页与选人页有声立绘](portrait-intros.md) 在原五人基础库上额外增加 15 条，具体绑定和触发以该文档为准。

- 首页点击角色查看动态立绘。角色馆切换角色后，可用图鉴、神态、演出、全押、台词反复预览。演出包含出场、对决及主题曲。预览视频使用独立轮换池，不消耗牌桌演出冷却。
- 游戏设置和桌内设置均可关闭角色演出，保留静态肖像。角色语音可独立关闭。主动试听及审片不受自动演出开关限制。
- 普通行动与全押共用桌面上部的荷官位置和人物尺度，头像标记行动人。荷官背景持续循环，发牌和翻牌等事件在同帧优先于普通行动，下一次玩家行动可以接管画面。荷官动作不会打断全押特写。轮到本人操作、新一手和离桌时取消当前演出。结算筹码立即飞向赢家，下一手由服务器决定。

## 播放规则

| 场景 | 选择与退让 |
| --- | --- |
| 日常动作 | 按角色和事件分别洗牌，多版本动作加入静态间隔。等待开局时约每 15 秒轮一席。本人思考提示仅在高压跟注、持续轮到自己 3 秒后尝试。 |
| 小赢、小输 | 分别间隔至少 5 手，在荷官区域播放。 |
| 大额加注、全押、重结算 | 全桌同时满足间隔 8 手及 60 秒，同角色同事件至少 20 手。大额加注门槛为 15 个大盲。全押每人 6 版、单条不超过 2 秒。冷却时全押和重结算使用普通动作或短句。 |
| 结算 | 主池与边池派彩合计减本人本手投入。持平静默，净胜负达 10 个大盲为大赢或大输，净赢达 50 个大盲为史诗胜利。输光且无待补码时优先离场。本人已弃牌则看首池赢家。 |
| 语音 | 单通道。日常语音全桌间隔 3.5 秒，同角色间隔 8 秒。随机池跨轮避开上一条。固定口型采用片段指定的录音、延时和语速，同类上一句相同且未过 60 秒时留白。 |

轮换状态保留在当前客户端进程内。角色馆可检查全部图片、台词和特殊演出，日常动作与待机由牌局触发。部分对决、登场和主题曲只在角色馆预览，避免占用实战时间。

## 新增角色

在项目中调用 [$dp-character](../../../.agents/skills/dp-character/SKILL.md)，附上人物简介和参考图。新人物使用独立档案与单角色导入命令。下方批处理只负责原五人。

## 更新与回归

在仓库根目录执行以下命令，使用本地成片与已生成的语音，不请求生成服务。Godot 命令以 4.8 为例。

```sh
python3 scripts/cinema/install-cast.py
godot --headless --path client-godot --import
godot --headless --path client-godot res://tests/cast.tscn
godot --headless --path client-godot res://tests/zheng_voice.tscn
godot --headless --path client-godot res://tests/portraits.tscn -- --full
godot --headless --path client-godot res://tests/dealer.tscn
ops/android-beta.sh
```

自动化覆盖资源加载、视频启播、语音时长、跨轮去重、全押合并、冷却、输入优先、胜负分级和角色馆切换。发布前在目标手机检查首帧耗时、边缘裁切、音画同步及长局温升。资源包验证不包含签名安装与真机帧率测试。

## 进出房竖屏过场

五位玩家各有独立的 `room_in.ogv` 和 `room_out.ogv`，每段按原速截取 2 秒，576×1024，24 帧/秒，无音轨。保留游戏已有的入座语音。全屏居中等比裁切，点击或返回键跳过，关闭角色演出时不播放。离桌前记录当前角色，服务端确认离桌成功才播放。创建房间和快速开始都先播放进场动画，播完或跳过后再请求建房，快速开始随后自动发牌。加入已有房间时牌桌可在过场期间更新，轮到本人操作立即收起。自动恢复入桌不重播。

`node scripts/cinema/cast-888.mjs --rooms --offline` 检查分镜和参考图。当前临时版用 `python3 scripts/cinema/room-cuts.py --doorway-only` 从第一批母片截取门口区域，排除错误桌面。新版同场景任务的每条母片在角色目录的 `rooms/holdem/room_in` 或 `rooms/holdem/room_out` 下。人物、桌沿和筹码在同一个镜头中生成，剪辑只做原速截取和等比裁切。审片时检查德州扑克道具、人物与桌面的接触、镜头移动时的视差和手机窄屏构图。已有母片时直接运行 `python3 scripts/cinema/room-cuts.py`，需要带 libtheora 的 ffmpeg。以下命令使用本地模拟牌桌验证并录制预览。

```sh
godot --headless --path client-godot res://tests/room_transition.tscn
godot --path client-godot --resolution 430x932 --fixed-fps 30 --write-movie /tmp/rooms.avi res://tests/room_transition.tscn -- --reel
```
