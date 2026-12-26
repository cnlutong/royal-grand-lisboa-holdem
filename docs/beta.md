# 皇家新葡京德扑公测运维

## 入口与边界

客户端通过 `wss://game.hjxpj.win/ws` 连接。根域和 www 已指向 [Astro 官网](../website/README.md)，源站端口为 13002。独立的 Cloudflare Tunnel `hjxpj-game-beta` 只将 `game.hjxpj.win` 的 `^/(ws|api/health)$` 转到 `http://127.0.0.1:13001`，其他路径返回 404。源站关闭局域网广播，不需要路由器端口映射。服务端协议版本为 2。

## 公测源站

Ubuntu 26.04 LTS 容器 `xpj` 位于 `10.0.0.70`。本机管理员连接信息单独存放在 `docs/private/beta-server.md`，该目录由 Git 忽略。发布文档时排除整个 private 目录。

| 组件 | 路径 | 运行身份 |
| --- | --- | --- |
| Rust 服务 | `/opt/hjxpj/bin/poker-server` | hjgame |
| SQLite 玩家库 | `/var/lib/hjxpj/players.sqlite3` | hjgame |
| 备份 | `/var/backups/hjxpj/` | hjgame |
| 隧道 | `/opt/hjxpj/bin/cloudflared` | hjtunnel |
| 隧道凭据 | `/etc/hjxpj/connector.token` | root 所有，hjtunnel 组只读 |
| 构建目录 | `/var/cache/hjxpj-build/` | hjbuild |

游戏和隧道由 systemd 管理，异常退出自动重启。服务定义见 [ops/systemd](../ops/systemd/)。容器的宿主机启动策略由虚拟化平台管理。

原 Mac 试运行数据保留在 `~/Library/Application Support/hjxpj/pilot`。切换时不导入自动测试账号。不要同时运行连接不同玩家库的两个隧道连接器。旧 3000 和 3001 服务不接入公测隧道。

## 日常检查

在公测服务器执行以下命令。备份任务每次执行完即退出，定时器应保持 active。

```sh
systemctl is-active hjxpj-game hjxpj-tunnel hjxpj-backup.timer
systemctl list-timers hjxpj-backup.timer
journalctl -u hjxpj-game -u hjxpj-tunnel -u hjxpj-backup -n 40 --no-pager
curl -fsS http://127.0.0.1:13001/api/health
curl -fsS http://127.0.0.1:13001/api/server-info
df -h /var
```

## 备份与恢复

每天 UTC 00、06、12、18 点生成 SQLite 在线快照，校验后保留最近 28 份，手动快照也计入。另有 Mac 异机副本。当前用户登录后，`win.hjxpj.snapshot` 每 6 小时用专用 SSH 账号 hjsnapshot 拉取最新快照。该账号的密钥限于执行 `ops/latest.py`。本机用 `ops/mirror.py` 校验后写入 `~/Library/Application Support/hjxpj/backups/`，每天保留一份，最多 28 天。Mac 关机、休眠或退出账号期间，异机拉取会暂停。通过 `launchctl print gui/$(id -u)/win.hjxpj.snapshot` 查看结果。

```sh
systemctl start hjxpj-backup.service
systemctl show hjxpj-backup.service -p Result
ls -lt /var/backups/hjxpj
```

恢复前确认无人对局。停止 hjxpj-tunnel、hjxpj-backup.timer、hjxpj-backup.service 和 hjxpj-game。保留原数据目录及二进制，创建属于 hjgame 的新数据目录，权限 0700。使用 `python3 ops/restore-accounts.py <选定快照> <停服后的最新数据库> <新目录>/players.sqlite3` 生成恢复副本，合并删除记录并撤销会话。若缺少最新删除记录，先核实备份后发生的删号，避免恢复已删除的玩家。检查后，设属主 hjgame、权限 0600。用 sqlite3 检查 PRAGMA integrity_check 和玩家数量。先启动游戏服务，在本机核对资料、手数和余额，再恢复备份定时器与隧道。失败时停服并切回原目录和二进制。恢复只包含持久化账号数据，登录会话与进行中的牌桌需重建。

## 回归测试

从仓库根目录运行，Node 测试依赖工作区安装的 npm 依赖。

```sh
(cd backend && cargo build --release --locked && cargo test --release --locked -- --include-ignored)
node ops/restart-test.mjs
node ops/check.mjs
npm test
```

并发用例使用独立内存数据库，24 桌共 48 个模拟玩家，每桌 12 手。重启测试只终止它自己创建的临时进程。发布前还应在正式签名的 Android 和 iOS 真机验证蜂窝网络、Wi-Fi 切换、后台恢复及重新登录，并根据预期人数做持续负载测试。


## 发布包

官网 Android 1.1.0 Beta 11 使用 versionCode 30，最低版本码 30。支持强制更新的官网客户端需升级，保留 Beta 10 及更早版本下载地址。官网文件名为 `DP-1.1.0-beta.11-arm64-ecb2d582f29d.apk`，包含 SHA-256 前十二位，避免下载缓存冲突。从仓库根目录运行 `ops/android-beta.sh`，脚本用本机发布证书签名，验证签名、对齐、资源依赖和包内禁用目录后写入 `client-godot/build/android/DP-1.1.0-beta.11-arm64.apk`、校验文件和 android.json。可通过 GODOT 与 ANDROID_BUILD_TOOLS 指定工具路径。发布材料仅在构建时读取。不要把本机私密目录纳入版本控制。

Beta 6 通过隔离工程导出 Android 全量 H.265 包，947 条影片中 425 条含 AAC-LC 原声。编码缓存与质量报告在 client-godot/build/hevc/full，构建需要提供 libx265 的 FFmpeg。参见[编码与真机测试说明](../scripts/cinema/hevc/README.md)。

官网 APK 从版本码 22 起在登录前检查 https://hjxpj.win/android.json。未登录时先确认年龄。若本机保存了登录凭据，则先检查更新，再恢复登录。恢复成功直接进入首页，凭据失效或切换账号时再确认年龄。低于 minVersionCode 时必须安装新包，达到最低版本但低于最新版本时可稍后更新。检查失败须重试。版本码 21 仅支持可选提示，更早版本需手动更新。Google Play 和 iOS 不启用这一流程。

后续发布时同步递增 Android 预设的 version/code 与 project.godot 的 config/apk_version_code，更新 version/name、config/version 和 ops/android-beta.sh 中的 APK 文件名。构建脚本核对包内版本，发布顺序见 website/README.md。

在指定测试设备上使用 `adb -s <设备序列号> install -r client-godot/build/android/DP-1.1.0-beta.4-arm64-13f8cc4dd9.apk` 保留数据升级。若签名不匹配，先查证原证书，避免卸载丢失数据。

Android 使用 arm64-v8a Release 构建，包名为 `com.royalgrandlisboa.holdem`。签名材料和使用说明位于本机私密目录，切勿将该目录打入安装包。后续更新沿用同一签名，每次提高版本号。iOS 导出 Xcode 工程后执行 `python3 ops/ios-plist.py <Info.plist路径>` 清理未使用的空权限声明，再通过 Xcode 构建。免签构建只用于编译检查。

在服务器的隔离测试库中延长并发测试可使用 `HJXPJ_SOAK_HANDS=1200 cargo test --release --locked --test e2e_ws -- --ignored`。手数须为正偶数以便验证轮流弃牌后各玩家的全局余额。

### Android 直装包体积检查

运行 `ops/android-beta.sh` 会在签名和资源校验后列出各类文件在 APK 内实际占用的 MiB。对比构建可设置 `ANDROID_OUTPUT_DIR="$PWD/client-godot/build/android/slim"`，保留原包与更新清单。直装包压缩原生库，安装时系统会解压，下载体积和安装占用不同。若原生库体积突然增大，检查 Android SDK 下是否有包含 llvm-strip 的 NDK，以及 Gradle 的 Unable to strip 警告。

更新角色视频后，可运行 `python3 scripts/cinema/slim-cuts.py` 试压。需要本地母片、ffprobe 和支持 libtheora 的 FFmpeg，可通过 FFMPEG 指定路径。脚本按 native-cuts.json 的剪辑信息从母片重编码，将结果暂存到 client-godot/build/slim-cuts。加上 `--install` 后，仅替换体积更小、分辨率和时长符合记录、与原游戏视频平均 SSIM 至少为 0.97 的片段，同时更新校验值。打包前等替换结束，并用 Godot 重新导入变更的图片。
