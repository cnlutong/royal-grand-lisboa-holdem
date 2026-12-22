# 0 号角色 · 龙哥（濠江龙头）视频 Cut-In 实验方案

## 1. 输入素材
- **首帧图（强烈推荐直接作 I2V 首帧）**：`docs/characters/cutin_poc/hero_0/start_frame.jpg`（9:16 竖屏、已带新葡京夜景与背上暗金盘龙、底部预留 Godot 字幕安全区）
- **人物正面一致性参考（如果平台支持多图参考/角色锁定）**：`docs/characters/renders/hero_0_long_ge/front.png`

---

## 2. 图生视频 Prompt（直接复制使用）

### 中文版（适合即梦 Seedance / 可灵 Kling / 海螺 / 万相 Wan）
> 次世代三渲二动漫游戏必杀特写动画（《绝区零》《女神异闻录5》风格），9:16 竖屏，丝滑 24fps 高燃电影运镜。
> 镜头从首帧的低机位背后 3/4 视角猛然开始：龙哥嘴角带自信冷笑，顺势大幅度 180 度霸气旋身正对镜头，象牙白条纹长风衣下摆随着急转剧烈猎猎飞扬，露出内搭解开两扣的黑丝绸衬衫与粗重黄金古巴链、盘龙金坠；摄影机顺势贴身低角环绕急推至中近景仰拍。
> 转身瞬间他左手潇洒弹飞燃烧的古巴雪茄、火星四溅，右手猛力朝镜头方向虚握挥出；他风衣背上的暗金盘龙仿佛苏醒破衣而出，化作一条炽热发光的巨型液态黄金中国龙，伴随暗红火焰余烬环绕他双肩盘旋昂首冲向镜头咆哮，漫天豪华赌场筹码与金粉火星爆发飞散！
> 人物头部与面部始终保持在画面中上部清晰聚焦，琥珀金双瞳闪过锐利金芒，画面底部保持深暗红黑烟雾虚化。全程严格禁止出现任何文字、字幕、汉字、英文或水印。

### 英文版（适合 Veo / Runway / Kling 英文模式 / Sora）
> High-impact next-gen 3D cel-shaded anime game ultimate cut-in animation (Zenless Zone Zero / Persona 5 Royal style), vertical 9:16, crisp anime shading, explosive Macau Grand Lisboa crimson-and-gold neon night lighting.
> Starting seamlessly from the input frame: the mature charismatic Macau boss swiftly executes a powerful, fluid 180-degree spin to face the camera head-on as the low-angle camera whips rapidly around him and pushes in to a heroic low-angle medium close-up. His ivory-white pinstripe long coat billows dramatically outward with centrifugal momentum, revealing his unbuttoned black silk shirt, thick 24K gold Cuban chain and round gold dragon medallion.
> Mid-turn, he flicks away his glowing Cuban cigar in a burst of orange embers and thrusts his commanding right hand powerfully toward the camera. Simultaneously, the golden dragon embroidery on his coat awakens and erupts into a massive, radiant translucent golden Chinese dragon made of liquid gold energy and crimson sparks, coiling fiercely around his shoulders and lunging with a roar toward the viewer as luxury poker chips and golden sparks explode across the frame.
> Keep his scarred face and blazing amber-gold eyes sharply framed in the upper-middle safe zone; keep the bottom 30% dark smoky vignette. Strictly no text, no letters, no logos, no UI, no watermarks.

---

## 3. 生成参数建议
- **画幅**：`9:16` 竖屏
- **时长**：`3s ~ 5s`（最终转码裁成 `2.8s ~ 3.5s` 最干脆爽快）
- **声音**：随意（转码脚本会自动剥离音轨，由游戏内 `AudioManager` 精准播龙哥原声配音）

---

## 4. 一键转码并进入 Godot 实机测试

1. 确保已安装 `ffmpeg`（未安装则运行 `brew install ffmpeg`）。
2. 将生成的 `.mp4` 转为 Godot 4 原生无声 `.ogv`：
   ```bash
   ./scripts/convert-cutin-video.sh /path/to/longge.mp4 0 ult 3.2
   ```
   - 命名为 `ult`（`hero_0_ult.ogv`）会同时接管龙哥的 **All-In** 和 **高牌型胜利（Tier 2~4）** 全屏演出；
   - 如果只想先接管 All-In，把 `ult` 改成 `allin`（`hero_0_allin.ogv`）。
3. 在 Godot 打开 `client-godot`，进入**角色展示大厅（Lobby）**，选中 **0 号 · 龙哥**，直接点击右下角新增的 **「大招」** 按钮，即可一键实机试播全屏视频 Cut-In + 金色书法标题条 + 震屏 + 配音！
