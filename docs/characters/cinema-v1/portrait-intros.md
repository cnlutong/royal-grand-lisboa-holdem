# 主页与选人页 · 有声立绘

[15 条连播审片](portrait-intros.mp4) · [运行绑定](../../../client-godot/assets/voices/portraits.json) · [验收测试](../../../client-godot/tests/portraits.gd)

每位人物原有 P01、P01B、P02 各对应一条 4 秒表演。主页在两张立绘之间轮换，选人页使用 P02。主页首次登录、选人页进入、点选、滑动换人、保存返回主页和点击静止人物时播放一次。点击播放中的人物可提前收起。离桌返回主页不强制开演。关闭角色演出时保留静态立绘与可独立关闭的语音。

| 角色 | 主页 P01 | 主页 P01B | 选人 P02 |
| --- | --- | --- | --- |
| 郑浩南 | 有我在，别慌。 | 我陪你走这一趟。 | 跟我走。 |
| 山鸭 | 兄弟，走着！ | 有事我顶着！ | 算我一个！ |
| 陈瑶 | 您来得正好。 | 你眼光不错。 | 陈瑶，幸会。 |
| 大润发 | 来得正是时候。 | 坐近点，好说话。 | 买卖好谈。 |
| 李国荣 | 那就一起吧。 | 听，开场了。 | 我是李国荣。 |

## 画面与声音

按原画中央区域制作 9:16 输入，保持机位与原姿，原画边缘保留在完整画布。H3 依据同一人物的 MiMo 选中台词生成口型。整条视频使用同一个画幅和位置基准，起止过渡段再用光流将视频对齐原画，减少脸部与眼镜重影。使用 30 fps、120 帧，第 1 和第 120 帧回到同一立绘。运行时立绘与视频共用归一化裁切、遮罩与 UI 图层。解码未就绪时保留原画，结束后清空视频纹理。切换角色时丢弃上一段画面、配乐及绑定台词。

Godot 使用无声 OGV 加两条独立音轨。配乐来自角色自己的 M01 或 M02，音量降低 15 dB，结束前淡出。口型使用原干声，默认在第 350 毫秒进入。开口晚的镜头采用单独的 timing.json，例如郑浩南 P02 先侧头，2.07 秒时才起声。山鸭 P01B 和大润发 P02 复用本条视频里的手部动作回到原姿。preview.mp4 已混音，可直接审片。连播在每条首尾额外停留 0.4 秒，便于检查接缝。

## 复用

新增角色完成基础导入后，在 production/角色代号/portrait-directions.json 中以 P01、P01B、P02 为键分别填写 voice 和 gesture。voice 取该角色 select 池内的独立编号，gesture 针对对应原图姿势设计。按需指定 --only=角色代号_P01,角色代号_P01B,角色代号_P02，避免操作不相关角色。

```sh
python3 scripts/cinema/portrait-intros.py
node scripts/cinema/cast-888.mjs --portraits --offline
node scripts/cinema/cast-888.mjs --portraits
```

第三条查询报价与余额。付费生成使用 --portraits --compact --only=指定镜头 --submit 和 --max-cny=本次获准限额。中断后用 --resume 查询，空任务文件先对账。每个镜头的源片、原画参考、提示词、干声、剪辑检查和预览均在 production/角色代号/portraits/立绘编号/ 下。

```sh
uv run --python 3.12 --with opencv-python-headless python scripts/cinema/portrait-finish.py
python3 scripts/cinema/portrait-review.py
godot --headless --path client-godot --import
godot --headless --path client-godot res://tests/portraits.tscn -- --full
godot --headless --path client-godot res://tests/cast.tscn
```

重复剪辑已完成项目时，在 portrait-finish.py 后添加角色代号与编号，如 shan-ya_P01B。检查 check.json 中的首尾均值误差、峰值、干声偏移、相关度。数值用于排查异常，仍需观看表情、手指、衣服与背景的一致性。运行资源清单与牌桌 66 条视频独立，原有动态立绘仍可在神态中预览。
