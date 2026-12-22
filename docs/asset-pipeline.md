# 资产管线（scripts/）

所有产物都写入 `client-godot/assets/`。Blender 脚本均以无界面模式运行：

```bash
/opt/homebrew/bin/blender --background --python scripts/<script>.py -- <参数>
```

> [!WARNING]
> Blender 脚本里的 `PROJECT_ROOT` 目前写死为 `/Users/tong/Documents/Projects/dp`。换机器或换目录时要先修改各脚本顶部的这个常量。

## 总流程

```mermaid
flowchart TD
    A["character-bible.md 人设"] --> B["renders/ 四视图"]
    B --> C["多视图生 3D 服务"]
    C --> D["docs/characters/raw_glb/hero_id.glb"]
    D -->|rig-hero-humanoid.py| E["assets/models/hero_id.glb"]
    E -->|build-all-heroes-mixamo.py| F["assets/animations/hero_id_anims.glb"]
    E -->|build-hero2-mixamo-library.py| F
    G["build-hero-props.py / build-hero2-fan-prop.py"] --> H["assets/models/prop_*.glb"]
    I["scripts/voices/script.json"] -->|voices/generate.mjs| J["packages/client/public/voices/*.m4a"]
    J -->|convert-voices-godot.mjs| K["assets/voices/（未纳入 git）"]
    L["AI 生成的视频"] -->|convert-cutin-video.sh| M["assets/videos/cutin/*.ogv"]
```

## 1. 角色模型：绑骨与表情

| 脚本 | 输入 | 输出 |
| --- | --- | --- |
| `rig-hero-humanoid.py` | `docs/characters/raw_glb/hero_<id>.glb` | `client-godot/assets/models/hero_<id>.glb` 及贴图 |

- 减面（约 48k 三角面），保留 PBR 贴图
- 生成 Godot `SkeletonProfileHumanoid` 标准骨骼（含锁骨和手指），以及头发、耳环等次级骨骼
- 合成表情 BlendShape：`Blink_L/R`、`Smile`、`Smirk`、`MouthOpen`、`BrowUp`、`BrowFurrow`
- 参数：`-- 2` 指定角色（默认只处理 2 号），`-- all` 处理全部，`--no-render` 跳过校验图渲染

## 2. 角色动画（Mixamo 重定向）

| 脚本 | 适用角色 | 输出 |
| --- | --- | --- |
| `build-all-heroes-mixamo.py` | 0、1、3、4、5、6、7、99 | `assets/animations/hero_<id>_anims.glb` |
| `build-hero2-mixamo-library.py` | 2（蝶姐，带折扇握持） | `assets/animations/hero_2_anims.glb` |
| `retarget-mocap-to-humanoid.py` | 任意 | 把任意 FBX / BVH 动捕重定向成单个片段：`--input`、`--clip`、`--out`、`--hero-rig` |

- Mixamo FBX 源文件目录通过环境变量 **`MIXAMO_FBX_DIR`** 指定。脚本的默认值指向一个临时目录，换机器后基本不存在，务必显式设置。
- `build-all-heroes-mixamo.py -- 0 1 3` 只处理指定角色，`-- all` 或不带参数处理全部。

## 3. 道具

| 脚本 | 输出 |
| --- | --- |
| `build-hero-props.py` | 0、1、3、4、5、6、7、99 号的专属道具 `prop_*.glb`（雪茄筹码、武士刀、左轮、扑克扇等） |
| `build-hero2-fan-prop.py` | 蝶姐折扇 `prop_butterfly_fan.glb` |

道具原点与 Godot 中右手 `RightHandGrip` 的挂点坐标系一致，可以直接挂到 `BoneAttachment3D` 上。

## 4. 语音

1. **生成**（小米 MiMo TTS）：台词与声线描述在 `scripts/voices/script.json`，参考声线在 `scripts/voices/refs/`。

   ```bash
   MIMO_API_KEY=你的密钥 node scripts/voices/generate.mjs [--force] [--only=4,99]
   ```

   只重新生成改动过的台词，结果写入 `packages/client/public/voices/<id>/`（需要 macOS `afconvert`）。TTS 原始输出缓存在 `scripts/voices/.masters/`（未纳入 git，重新生成要再次调用 API，不要随意删除）。角色可用 `"voice": "99"` 复用其他角色的声线。

2. **转成 Godot 格式**：

   ```bash
   node scripts/convert-voices-godot.mjs [--force]
   ```

   输出 `client-godot/assets/voices/<id>/*.ogg` 和 `manifest.json`。

> [!NOTE]
> 语音的权威来源仍在 legacy 网页客户端目录 `packages/client/public/voices/`，所以这个目录不能删。

## 5. Cut-In 视频

```bash
./scripts/convert-cutin-video.sh <input.mp4> <hero_id> [kind=ult|allin|win|win3|win4|lose] [src_duration=3.5] [speed=1.0] [start_sec=0]
```

去掉音轨，裁成 9:16（720×1280 @ 24fps），转码为 Ogg Theora，输出 `client-godot/assets/videos/cutin/hero_<id>_<kind>.ogv`。生成视频用的首帧图和 Prompt 见 `docs/characters/cutin_poc/`。

## 无法重新生成的资产

以下资产的生成脚本（旧的 three.js 程序化建模管线 `export-godot-3d-assets.mjs`）已经删除，文件本身仍在使用，当作**固定资产**维护：

- `client-godot/assets/models/hero_poses.json`（被 `HeroRig3D.gd` 读取）
- `client-godot/assets/textures/{bill,wing,chip,card_back}.png`

如需追溯原脚本，可在 git 历史中查看提交 `938b779`。
