# 单角色制作命令

从仓库根执行，沿用 SKILL.md 中的 tool 和 slug。检查 Node 22.9+、Python 3、uv、FFmpeg、ffprobe、带 libtheora 的 FFmpeg 和 Godot 4.8。若 godot 不在 PATH，可设 engine="$HOME/Desktop/Godot.app/Contents/MacOS/Godot"。所有命令由 Codex 执行。不要让用户抄写模板。

## 本地准备

```sh
python3 "$tool" art "$slug" --only=P03,P01,P04
python3 "$tool" art "$slug"
python3 "$tool" plan "$slug"
```

plan 验证台词、动作和镜头差异，写入 motion/ 和 variants/ 下的 recipe.json、prompt.txt 与根部 h3.json。逐项核对语义差异。相同编号已提交时禁止悄悄改稿。参考图只用本角色 art 目录，确保生成素材可交给相应服务处理。MiMo 用 MIMO_API_KEY，888API 用 API888_KEY，脚本兼容项目原私密配置。--check 的文字应为 available，即使退出码为 0 也要读结果。

单条试片只填 identity、对应分镜和绑定台词。比如无对白下注只需 P04、P03 与 T07，执行 `python3 "$tool" plan "$slug" --only=T07`，后续每次 H3 命令也传 `--only=T07`。部分计划会保留已有索引，不能省掉提交范围。单拍 T11 时使用 C03 现有母片。只做静态图可直接运行 art 的指定编号检查。完整安装前仍需运行全量 plan。

## 声音

默认用 Sound 制作配音、音乐和拟音。将每条普通话原声按编号放到下述 raw 目录，再运行 voice。只在用户明确指定 MiMo 时使用以下 MiMo 2.5 工作流，除 --check 外会产生费用。首批三句用于检查音色。发现声线不一致时先修正设计，设计样音确认后保持不变。

```sh
node scripts/voices/cinema.mjs "$slug" --local-actor --check
node scripts/voices/cinema.mjs "$slug" --local-actor --audition
python3 "$tool" voice "$slug"
node scripts/voices/cinema.mjs "$slug" --local-actor
node scripts/voices/cinema.mjs "$slug" --local-actor --encore
python3 "$tool" voice "$slug"
```

MiMo 首批会保存 voice-mimo/design.wav，后续沿用同一原创音色。前 60 句和后 60 句分别存 voice-mimo-full 与 voice-encore，raw 中的录音和哈希一起保留。voice 命令仅整理现有原声、响度和静音。重录仅归档目标原声、哈希和对应成品，再用 --ids=V34 等单项操作，V61 起加 --encore。已用于口型的台词变更后必须复核相关镜头。不要批量清空已有录音。

## H3 生成和剪辑

```sh
node scripts/cinema/cast-888.mjs --actor="$slug" --offline
node scripts/cinema/cast-888.mjs --actor="$slug"
```

第一条离线核对引用。第二条联网读取单价、余额、待提交量，不下单。基础 71 条母片共 247 秒，T11 不下单。有声立绘 3 条共 12 秒，房间 2 条共 8 秒。全新角色预计 76 个 H3 任务、267 秒。各批按实时报价和剩余任务分别设上限，扣除已用金额，语音与其他服务单算。

先试拍，检查手部接触、脸部尺度和口型。每次使用当前批次已授权的剩余额度。只补单条时用 --only 指定，勿执行全批命令。

```sh
node scripts/cinema/cast-888.mjs --actor="$slug" --only=T07,C03 --submit --max-cny="${pilot_cap:?}"
python3 "$tool" cut "$slug" --only=T07,C03,T11
```

样片通过后再完成全批。cut 只在本地重剪指定成片，base 包含所有变体。已有母片无需再次提交。

```sh
node scripts/cinema/cast-888.mjs --actor="$slug" --submit --max-cny="${cap:?}"
python3 "$tool" cut "$slug" --only=base
```

- 只查已提交任务用 --resume 替代 --submit，不新下单。轮询每次最长 45 分钟。空回执先对账。报价变化、余额不足或持续失败时停止新下单。
- 检查 master.mp4 和同目录的 OGV。新档案的 cuts.json 示例为 `{"C03":{"first":4,"delay":0.32},"T07B":{"first":6}}`。需要特写时可加 crop 数组，依次填偶数像素宽、高、左、上，保持目标比例且不得低于输出分辨率。first 是母片起始帧，从 0 算，delay 是相对成片的开口秒数。默认从首帧取，T11 取 C03 母片末段。配音默认延迟 0.35 秒，按实际口型调整，完整对白后留 0.05 秒。不要加速、补帧或倒放。母片不足先检查源文件，录音过长就改短并复核口型。
- 旧 cast-finish.py 会变速，native-cuts.py 是五人批处理，均不用于新角色。不要用旧 install-cast.py 覆盖运行清单。

## 基础安装

```sh
python3 "$tool" status "$slug"
python3 "$tool" audit "$slug"
python3 "$tool" install "$slug"
```

audit 验 204 项基础素材。install 复制到 Godot，合并 voices/cast.json 和 scripts/cinema/native-cuts.json（含帧数、起点、延时、文件摘要），在 Characters.gd 的 FIGHTERS 和 Rust backend/crates/poker-core/src/bot.rs 的 BOT_NAMES 末尾按相同顺序追加姓名，room.rs 从数组长度取得角色数。防止覆盖已有角色，保留荷官 99。遇到重名、编号漂移或覆盖冲突先排查。串行安装。更新服务端源码后仍需部署匹配版本才能联机使用，不自动发布。不要改 Legacy Node 服务端。

## 有声立绘制作

已安装角色可从这里开始。新角色使用 init 创建的 portrait-directions.json，旧五人已有对应动作与回执。先按 art.md 填好三条，核对角色代号。以下命令限定一个角色，禁止省略付费命令的 --only。用单个编号也可补拍。已存在的任务优先 --resume。保留任务号及已批准素材，改稿前先核对现有绑定。

```sh
shots="${slug}_P01,${slug}_P01B,${slug}_P02"
python3 scripts/cinema/portrait-intros.py --actor "$slug"
node scripts/cinema/cast-888.mjs --portraits --only="$shots" --offline
node scripts/cinema/cast-888.mjs --portraits --only="$shots"
```

确认本次授权覆盖生成费用后再执行下单命令。portrait_cap 为本批核准的剩余额度。新角色优先用单条 P01 试片，再扣除已用金额继续。不要沿用基础批次的费用上限。

```sh
node scripts/cinema/cast-888.mjs --portraits --compact --only="$shots" --submit --max-cny="${portrait_cap:?}"
```

离线剪辑与单角色审片如下。首次批量处理传入三个编号。若只补缺项，仅传需要剪辑的编号，显式传入会重新剪辑。遇到失败先查 master.mp4 和 check.json，避免重交已付款任务。

```sh
uv run --python 3.12 --with opencv-python-headless python scripts/cinema/portrait-finish.py "${slug}_P01" "${slug}_P01B" "${slug}_P02"
python3 scripts/cinema/portrait-review.py --actor "$slug"
```

检查 production/角色代号/portrait-intros.mp4 和各条 preview.mp4。Godot 使用静音 OGV 加独立配音、配乐，绑定在 assets/voices/portraits.json。剪辑细节见 [有声立绘制作与回归](../../../../docs/characters/cinema-v1/portrait-intros.md)。

## 房间过场

先安装基础包。新角色填好 room-directions.json，旧五人已有内置动作，单独重剪旧角色时需先建立同名文件并按实片填写 first。始终同时传 --rooms 与 --actor，禁止对旧五人整批下单。只补一条时，给每条 node 命令追加 `--only="${slug}_room_in"` 或对应出房编号，并缩小 cut 范围。

```sh
node scripts/cinema/cast-888.mjs --rooms --actor="$slug" --offline
node scripts/cinema/cast-888.mjs --rooms --actor="$slug"
node scripts/cinema/cast-888.mjs --rooms --actor="$slug" --submit --max-cny="${room_cap:?}"
python3 "$tool" cut "$slug" --only=room_in,room_out
```

逐条审看 rooms/holdem/编号/master.mp4，选好 first 再剪。cut 校验后写入 client-godot/assets/cast/角色代号/ 下对应 OGV，已有同名成片先归档。RoomTransition 按文件名读取，不放进动作池。缺少新版母片时保留当前可用版本。

## 完整验收

```sh
python3 "$tool" verify "$slug"
engine="${engine:-godot}"
"$engine" --headless --path client-godot --import
"$engine" --headless --path client-godot res://tests/portraits.tscn -- --full
"$engine" --headless --path client-godot res://tests/cast.tscn
"$engine" --headless --path client-godot res://tests/room_transition.tscn
"$engine" --headless --path client-godot res://tests/zheng_voice.tscn
cargo test --manifest-path backend/Cargo.toml --workspace
```

verify 核对运行文件、轮换池、语音事件、剪辑摘要、编码、尺寸、立绘绑定和审片记录，另查两条过场。历史五人按旧清单验收。逐条目视确认演出和同步。检查 Godot 测试输出及退出码，核对静音、切人、资源包和真实画幅。若已有对应 Android 包，执行 python3 ops/check-android.py 加 APK 路径。检查新增编号与账号兼容性，明确哪些测试及真机验证尚未做。

## 个别轮换台词缺录

保留完整 120 句台本。服务明确阻止生成某段时，停止该段，禁止替换为其他角色的录音。仅在不影响任何绑定镜头且每类仍有至少两句时，可在 character.json 的 excluded_voice_ids 明列缺录编号。audit、install、verify 只排除明列项，status 仍显示实际缺录。同步核对游戏回归和 APK 清单，交付时报告实际数量和缺录编号。默认仍按完整清单制作。
