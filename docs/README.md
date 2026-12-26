# 文档索引

| 文档 | 内容 |
| --- | --- |
| [下一阶段开发计划](implementation/table-next/README.md) | 正常与极速双模式、牌桌精修、七人牌风、阶段验收、并行分工与[新线程提示词](implementation/table-next/agent-prompt.md) |
| [architecture.md](architecture.md) | 系统总览：客户端、服务端、局域网发现与通信流程 |
| [backend.md](backend.md) | Rust 服务端：运行、环境变量、HTTP / WebSocket 协议、测试、Docker |
| [store-release.md](store-release.md) | 双平台首发、德国分级、打包和中英德商店文案 |
| [beta.md](beta.md) | 公测源站、Cloudflare Tunnel、日常检查和备份恢复 |
| [官网](../website/README.md) | Astro 静态官网与 Android 公测下载 |
| [client-godot.md](client-godot.md) | Godot 手游客户端：代码结构、本地运行、iOS / Android 导出 |
| [voice-chat.md](voice-chat.md) | LiveKit 语音配置、多人联调、上线验收 |
| [asset-pipeline.md](asset-pipeline.md) | 资产管线：角色绑骨、Mixamo 动画、道具、语音、Cut-In 视频 |
| [legacy-web.md](legacy-web.md) | Legacy 网页版（React 客户端 + Node 服务端）的说明与用法 |
| [人物素材制作清单](characters/cinema-v1/production.md) | [逐件进度表](characters/cinema-v1/assets.csv) · [郑浩南八图](characters/cinema-v1/standard/zheng-haonan/index.html) |
| [电影版人物设定集 · 最后一排](characters/cinema-v1/index.html) | [五人群像](characters/cinema-v1/preview.png)、定妆原图、角色档案与演出指引 |
| [characters/character-bible.md](characters/character-bible.md) | 旧版角色设定归档，已退役 |

## 目录约定

```text
docs/
├── *.md                         工程文档（本索引所列）
└── characters/
    ├── character-bible.md       角色设定集
    ├── renders/hero_<id>_<name>/ A-Pose 前/后/左/右四视图（多视图生 3D 的输入）
    ├── raw_glb/hero_<id>.glb    多视图生成的原始高模（rig-hero-humanoid.py 的输入）
    └── cutin_poc/hero_<id>/     Cut-In 视频实验：首帧图、生成 Prompt、原始视频
```

> [!NOTE]
> `docs/characters/` 下的二进制文件是**资产源文件**，被 `scripts/` 中的管线直接读取，请勿随意移动或改名。

## 文档维护规则

- 新增或删除脚本、改动端口 / 协议 / 环境变量、调整目录结构时，同步更新对应文档。
- 工程文档统一放在 `docs/` 根目录，美术与素材类放在 `docs/characters/`。
- 不再使用的模块不要直接删除文档，先在文档和根 README 中标记为 Legacy。
