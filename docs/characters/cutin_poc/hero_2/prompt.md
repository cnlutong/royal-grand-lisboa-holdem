# 2 号角色 · 蝶姐（血蝶夫人）视频 Cut-In 试点方案

## 1. 输入素材
- **首帧图（强烈推荐直接作 I2V 首帧）**：`docs/characters/cutin_poc/hero_2/start_frame.jpg`（9:16 竖屏、新葡京黑金莲花夜景、蝶姐执血蝶折扇回眸、底部预留 Godot 字幕安全区）
- **人物正面一致性参考（如果平台支持多图参考 / 角色锁定）**：`docs/characters/renders/hero_2_die_jie/front.png`

---

## 2. 图生视频 Prompt（直接复制使用）

### 中文版（适合即梦 Seedance / 可灵 Kling / 海螺 / 万相 Wan）
> 次世代三渲二动漫游戏必杀特写动画（《绝区零》《女神异闻录5》风格），9:16 竖屏，丝滑 24fps 电影级运镜，澳门新葡京暗红黑金霓虹夜景光影。
> 镜头从首帧的低角中近景开始：蝶姐在鎏金血蝶折扇后露出一抹慵懒危险的红唇冷笑，血红狐狸眼眸骤然闪过一道炽烈红芒；紧接着她手腕优雅利落地向外猛然一挥折扇，宽大的绯红金边丝绸水袖与脸侧微卷鬓发随风猎猎翻飞，黑金镂空高开衩旗袍在流光中勾勒出迷人轮廓。
> 折扇划开的瞬间，扇面上的血蝶刺绣化作漫天发光的半透明绯红血蝶与金色彼岸花瓣，从她周身爆发式盘旋升腾，形成一道极具压迫感的血蝶龙卷风暴直扑镜头！摄影机随折扇挥动快速贴身弧线推进并轻微倾斜，漫天黑金赌场筹码与金粉余烬在暗红霓虹中四散飞溅。
> 人物头部与面部始终保持在画面中上部清晰聚焦，画面底部 28% 保持深暗红黑烟雾虚化。全程严格禁止出现任何文字、字幕、汉字、英文或水印。

### 英文版（适合 Veo / Runway / Kling 英文模式 / Sora）
> High-impact next-gen 3D cel-shaded anime game ultimate cut-in animation (Zenless Zone Zero / Persona 5 Royal style), vertical 9:16, fluid 24fps cinematic camera, dramatic Macau Grand Lisboa crimson-and-gold Art-Deco neon night lighting.
> Seamlessly starting from the input frame: the alluring femme fatale crime boss smiles wickedly behind her gilded crimson folding fan as her garnet-red fox eyes flash with a razor-sharp crimson glint. With lethal grace, she sweeps the open butterfly fan rapidly outward toward the camera; her crimson gold-trimmed flared water-sleeves, red tassel earrings, and wavy black cheek locks whip dynamically in the wind while her obsidian-black gold-brocade qipao catches the neon rim light.
> The sweeping fan unleashes an explosive swarm of radiant, translucent crimson blood-butterflies and glowing golden spider-lily petals that erupt from the fan and spiral fiercely around her shoulders toward the viewer in a hypnotic vortex, blasting luxury casino poker chips and golden sparks across the frame as the camera performs a swift dynamic push-in with subtle Dutch tilt.
> Keep her face, garnet eyes, and beauty mark sharply framed in the upper-middle safe zone; keep the bottom 28% dark smoky crimson-black vignette. Strictly no text, no letters, no logos, no UI, no watermarks.

---

## 3. 生成参数建议
- **画幅**：`9:16` 竖屏
- **时长**：`3s ~ 5s`（最终转码裁成 `2.8s ~ 3.4s` 节奏最凌厉）
- **声音**：随意（转码脚本会自动剥离音轨，由游戏内 `AudioManager` 精准播蝶姐原声配音 + 血蝶振翅音效）

---

## 4. 一键转码并进入 Godot 实机验证（已默认开启 2 号英雄视频热插拔！）

1. 将生成的 `.mp4` 转为 Godot 4 原生无声 `.ogv`：
   ```bash
   ./scripts/convert-cutin-video.sh /path/to/diejie_ult.mp4 2 ult 3.4 1.12 0
   ```
   - 输出至 `client-godot/assets/videos/cutin/hero_2_ult.ogv`；
   - `HeroCutInStage.gd` 已为 **2 号英雄（蝶姐）** 启用自动双轨切换：检测到 `hero_2_ult.ogv` 时自动切入高燃全屏 AI 视频 Cut-In，未放入视频时自动无缝回退到升级后的实时 3D 人形骨骼 + 血蝶折扇必杀演出！
2. 在 Godot 打开 `client-godot`，进入 **角色与形象馆（Lobby）**，选中 **2 号 · 蝶姐**，即可依次测试：
   - **站姿 / 表情 / 绝招**：全新 Humanoid `AnimationTree` + 血蝶折扇挂件 + 面部 BlendShape 眨眼/挑眉/邪魅笑 + 二级物理发丝耳坠 + 实时视线追踪；
   - **大招**：双轨全屏必杀演出！
