# 牌桌实时语音

入座后默认只听。短点自己头像看资料，按住约 200 毫秒开始发言，松开停止。右上角麦克风可以选择「自由麦」持续收音，切回「按键说话」立即闭麦。麦克风和本人头像绿圈代表本机正在发音频。首次授权过程中若系统打断触摸，请再次按住。离座、切到后台或游戏连接断开时退出语音并恢复按键模式。

## 安装和运行

在项目根目录执行 `scripts/setup-livekit.sh`，然后用 Godot 4.8 打开项目完成导入。脚本校验 [Godot LiveKit v0.4.0](https://github.com/NodotProject/godot-livekit/releases/tag/v0.4.0) 的 SHA-256。二进制文件放在忽略提交的 client-godot/addons/godot-livekit 下。可用 LIVEKIT_ZIP 指定已下载的发布包。缺少插件时牌局仍可正常进行。

Android arm64 执行 `scripts/setup-livekit.sh --android`，使用 Gradle 和 JDK 17。v0.4.0 发布包的三个 Android 原生库只有 4 KB 对齐，安装脚本会单独从 [上游固定提交](https://github.com/NodotProject/godot-livekit/commit/8dab473a1210041f02ebbba0fa4cbe3213d94d6d) 编译支持 16 KB 的 arm64 版本，给 NDK 30 的 bindgen 指定 API 24。准备好 Git、SCons、CMake、Ninja、Rustup、Cargo 和 NDK，设置 ANDROID_NDK_ROOT（本机使用 30.0.16248370）。安装脚本将同一 NDK 的 libc++_shared.so 放入项目本地 Gradle 模板的 src/main/jniLibs/arm64-v8a。重装模板后再次执行脚本，避免 Godot 默认 C++ 运行库缺少插件所需符号。可用 LIVEKIT_ANDROID_BUILD 指定专用的绝对路径缓存源码及构建结果。首次编译需要联网和数 GB 临时空间。使用 `python3 ops/check-voice-android.py 文件.apk` 验证库加载段对齐、C++ 符号、Java 类和插件资源，另外用 zipalign 检查 APK 对齐。

脚本默认查找 macOS 的 Godot 4.8 导出模板，也可以用 GODOT_TEMPLATES_DIR 指定包含 android_source.zip 的目录。无需手动复制 libwebrtc.jar。iOS 使用 Play and Record，导出后检查麦克风用途说明和三个 LiveKit framework。

### 原生音轨释放、接收队列与发布协商

`scripts/build-livekit-ffi.sh` 对应 C++ SDK v1.13.1 固定的 [Rust 源码](https://github.com/livekit/rust-sdks/blob/88705b15086ecbe2c26ee91ede6203f974a0fc62/livekit-ffi/src/room_apis/server/room.rs)。关房时取出音轨索引，只在句柄仍存在时原子替换为占位符，释放锁后再销毁旧对象。客户端先行释放的句柄不会再次删除。音轨关闭后仍保留专用占位符，迟到的音视频流监听器会立即收到关闭通知。注册监听器时先原子追加，再检查句柄是否已释放。保留 SDK 的异常释放告警。升级插件后重新核对 Rust 提交、补丁和动态库 ABI。

`scripts/patches/livekit-audio-queue.patch` 修正原生队列满时与读取线程之间的竞争。写入失败后重新确认是否还有空位，避免在读线程已取走一帧时继续淘汰。Godot 按音轨订阅的默认接收队列为 16 帧，每帧约 10 毫秒，容量与播放缓冲区的目标时长一致。正常接收不等待队列填满。关闭时按写端、读端的顺序加锁清空队列，写入端在锁内检查关闭状态，防止清空后再写回旧帧。持续过载时仍淘汰最早的音频，保留溢出告警。此处容量不代表端到端延迟。

按键松开、切回按键模式和 SDK 重连时会发送静音通知。退出频道时则立即停采集和音频处理，直接断开连接，再释放本地音轨引用，避免向即将销毁的发布对象排队发送静音事件。

`scripts/patches/livekit-offer-close.patch` 在每个 PeerTransport 上记录关闭状态。销毁原生连接前取消尚未完成的发布协商、移除发送回调并唤醒等待应答的任务。应用本地 SDP 前再次检查关闭状态。正常连接上的协商错误仍会向上返回。信令恢复期间只要底层连接没有关闭，就可以继续协商。

安装脚本在 macOS 上重建 iOS arm64 真机库，Apple Silicon 还重建 macOS arm64 库。`--android` 额外重建 Android arm64 库。其余平台包括 iOS 模拟器仍用原版。首次构建需要 Git、Rustup、Rust 1.100.1、CMake、Clang 和对应平台工具链，macOS 需 Xcode。默认在 ~/.cache/dp-livekit 下按补丁摘要隔离源码，复用编译缓存，可设置 LIVEKIT_FFI_CACHE。Android 公测脚本会校验补丁和已装库的摘要，可用 `scripts/build-livekit-ffi.sh --verify-android` 单独校验。旧安装需要重跑安装脚本。

## 本地验证

安装 livekit-server 后，依次在不同终端运行以下命令。开发密钥仅限本机测试。

```bash
livekit-server --dev --bind 127.0.0.1 --port 17880
```

```bash
cd backend
PLAYER_DB=:memory: PORT=17300 LIVEKIT_URL=ws://127.0.0.1:17880 \
  LIVEKIT_API_KEY=devkey LIVEKIT_API_SECRET=secret cargo run --bin poker-server
```

```bash
DP_TEST_VOICE=1 godot --headless --path client-godot res://tests/voice_chat.tscn
```

测试在临时数据库注册两个账号，检查短点、按住和松手、自由麦、离座拒签、频道轮换、退避重试和失焦停麦。测试将项目自带的 V51 配音作为输入，在独立音频总线上检查收到非静音信号，确认停止发送后恢复静音。

- 在上述测试命令前加 `DP_VOICE_FULL=1`，用同一进程内 9 个 LiveKit 客户端检查 72 路订阅。
- 加 `DP_VOICE_CYCLES=1`，可与满桌测试同时启用。连续 5 次失焦、恢复、按键发言，检查播放器、总线和效果器数量，并从按下发话开始记录对端订阅和解码出非静音样本的时间。3 秒内未订阅或 4 秒内未收到非静音样本会失败。这是本地测试超时上限，不代表可接受的通话延迟。
- 模拟语音不可用时，将测试服务器的 PORT 改成 17301，LIVEKIT_URL 改成没有监听的 ws://127.0.0.1:17881。测试命令加 `DP_VOICE_OUTAGE=1`，确认重试间隔递增且可以正常离桌。
- 保持本地 LiveKit 运行，给 `bash scripts/test-network-recovery.sh network_recovery weak_link` 传入上面的三个 LIVEKIT 变量，可验证真实游戏连接断开、恢复后仍处于闭麦状态。

### 满桌负载回归

使用上面的两个本地服务，运行 `python3 scripts/test-voice-load.py`。通过 GODOT 指定 Godot 可执行文件。可选 `--workers 4` 增加四个忙循环进程，默认不额外占用 CPU。脚本结束时会回收这些进程。测试要求九人、72 路订阅、五次恢复和离座隔离全部完成。音频队列溢出、无效音轨静音或取消静音事件、发布协商失败、FFI 重复释放和脚本断言都会使测试失败。

加 `--fast-exit` 会先连续 20 次在麦克风发布后立即模拟失焦退出，再重新入桌验证实际传声。要稳定触发竞争，在已应用补丁的 Rust SDK 源码目录运行 `cargo test --locked --release -p livekit --features rustls-tls-native-roots --lib rtc_engine::`。测试专用代码在创建 offer 与应用本地 SDP 之间强制关闭连接，并覆盖协商任务等待锁时退出的情况。

要验证原生队列的并发读写和容量边界，在已应用补丁的 Rust SDK 目录中使用构建脚本相同的 Rust 工具链和 PROTOC，运行 `cargo test --locked --release -p libwebrtc --lib audio_stream::tests`。运行 `cargo test --locked --release -p livekit-ffi --lib track_watchers_follow_handle_lifetime` 验证重复注册、先释放后注册与占位符的处理。

### 断开 LiveKit 信令

保留本机 LiveKit 的 17880 端口，把上述游戏服务器的 LIVEKIT_URL 改为 `ws://127.0.0.1:17882` 并重启。在项目根目录运行以下两条命令。Python 3 脚本会在回环地址代理信令。第一条断开已有连接，第二条还会在 800 毫秒内拒绝重连，以覆盖 SDK 从恢复升级到完整重连的路径。具体重试时序以 SDK 日志为准。

```bash
DP_SIGNAL_OUTAGE_SECONDS=0 python3 scripts/test-voice-reconnect.py
python3 scripts/test-voice-reconnect.py
```

测试会检查重连中闭麦、原有房间对象和本地音轨复用、对端重新收到非静音样本及离座隔离。出现重复释放句柄警告或脚本断言时退出码非零。代理不会干扰媒体 UDP，也不模拟蜂窝网络切换。测完后将游戏服务器指回 17880。

无头音频驱动无法验证人声和回声。用两台手机测试时，应把游戏和语音地址改成设备可访问的地址。用耳机和扬声器分别检查双向通话、拒绝及重新授权、锁屏、网络切换和同桌玩家离开后恢复通话。

## 断开时的 WebSocket 写入告警

本地压测结束后运行 `python3 scripts/check-voice-disconnects.py /tmp/livekit.log`，传入本次 LiveKit Server 1.14.1 的完整 `--dev` 文本日志。脚本只做离线检查，不改日志或服务端配置。日志可能含信令和网络地址，请勿公开。

[LiveKit 服务端](https://github.com/livekit/livekit/blob/v1.14.1/pkg/service/rtcservice.go) 并发接收请求和写回响应。客户端按[官方流程](https://docs.livekit.io/intro/basics/connect/)主动断开时，最后一次写入可能碰上已关闭的连接。脚本只将同一 connID 已收到 CLIENT_INITIATED / DISCONNECT、标记 closedByClient=true 且记录 RTC session finishing 的 `broken pipe` 和 `websocket: close sent` 归为退出时写入。三个事件与告警的时间差均须在一秒以内，这是本地回归的判断窗口。其他 WebSocket 响应写入失败会列出行号并返回非零。遇到持续通话中断或重连失败，仍需结合客户端和网络日志排查。

### 可选的自建 LiveKit Server 补丁

在自建环境中可用 `scripts/build-livekit-server.sh` 构建 LiveKit Server 1.14.1。需要 Go 1.26.9 或兼容工具链、Git、curl、tar 和 shasum。脚本校验上游源码摘要，在临时目录应用 `scripts/patches/livekit-server-ws-close.patch`，运行关闭握手、写入及消息队列相关测试，最后输出当前平台的二进制路径。默认位置为 `~/.cache/dp-livekit/server-1.14.1/livekit-server-dp`，可用 LIVEKIT_SERVER_OUT 指定目录。原版服务、手机端 SDK 和 LiveKit Cloud 不受影响。

本地验证时将上面启动命令中的 `livekit-server` 换为脚本输出的绝对路径，将标准输出与错误输出重定向到独立日志。回归完成后运行 `python3 scripts/check-voice-disconnects.py --strict-close-sent /tmp/livekit.log`，此模式下即使退出时出现一次 `websocket: close sent` 也会失败。

补丁在回复客户端关闭帧之前标记连接状态，避免响应队列继续写入。若已开始的响应与关闭握手竞争，仅在已标记客户端关闭且错误匹配 [Gorilla ErrCloseSent](https://pkg.go.dev/github.com/gorilla/websocket#ErrCloseSent) 时记为调试事件 `response overtaken by client close`。其他写入失败仍会告警。上线需在目标系统构建并单独部署自建服务，不要在生产使用开发模式。升级服务端时重新核对上游逻辑与补丁，切回官方二进制即可回退。

## 服务端配置

在 Rust 游戏服务进程设置 LIVEKIT_URL（手机可访问的 wss 地址）、LIVEKIT_API_KEY、LIVEKIT_API_SECRET。仓库的 systemd 单元可从 /etc/hjxpj/livekit.env 读取这三项。只给管理员读取该文件的权限。使用 LiveKit Cloud 或自建服务，自建时需确保媒体端口及 TURN 可用。不要把密钥放到游戏客户端。未配置时服务器不下发 voiceEpoch，客户端不连接语音服务。

客户端通过现有游戏连接请求 `voice:token`。服务端从当前连接绑定的真人座位确定身份，只授予本桌订阅和麦克风发布权限。入房凭证有效期 60 秒。已签发凭证的连接离开、断开或被替换时，服务端切换语音频道，其他人会短暂重连，旧凭证不能加入新频道。游戏 WebSocket 不传音频。应用未实现录音存储。SDK 最终断开或首次连接失败后，客户端重新申领凭证的重试间隔从 2 秒递增至 30 秒，牌局快照不会提前触发重试。正式启用前根据实际语音服务商、地区、处理与留存配置更新隐私说明和商店申报。

## 上线前核对

- 游戏服务启动时读取一次配置，修改后重启生效。缺项或地址校验失败时记录警告并关闭语音，牌局仍可运行。仅 localhost、127.0.0.1 和 [::1] 可用 ws 或默认开发凭证。其他地址包括局域网手机联调均使用 wss 和独立凭证。地址中不要带用户名、密码、查询参数或片段。本地校验不检查证书或实际连通性。
- 对照 [LiveKit 令牌与权限](https://docs.livekit.io/frontends/reference/tokens-grants/)，60 秒有效期只限制首次入房。自建服务移除参与者不会使旧令牌立即失效。验收时保留离座者的旧连接，确认其无法获得新频道凭证，且在座客户端已完成切换。
- 自建时按 [部署指南](https://docs.livekit.io/transport/self-hosting/deployment/) 和 [端口说明](https://docs.livekit.io/transport/self-hosting/ports-firewall/) 核对可信证书、ICE 和 TURN。默认信令端口 7880 放在 TLS 代理后。核对媒体 UDP 50000–60000 或配置的 UDP 复用端口，以及 TCP 7881。只有游戏 WebSocket 或信令连通无法证明双向音频可用。在限制 UDP 的网络上验证 TURN/TLS 回退。
- [LiveKit 默认重连流程](https://docs.livekit.io/intro/basics/connect/) 支持自动恢复。游戏会话与座位仍有效时，交给 SDK 执行信令恢复、ICE 重启或完整重连。收到重连事件时停止采集、取消待处理的授权，恢复后保持按键模式。插件重复发出 connected 时复用原有本地音轨，完整重连由 SDK 重新发布。离桌、频道更换、游戏连接断开或切后台仍走原有退出逻辑。需要在 Wi-Fi 和蜂窝网络间切换，实测恢复时长和首句是否丢失。
- 客户端使用 [NodotProject 社区插件](https://github.com/NodotProject/godot-livekit#android-and-ios)。按 [Godot 音频输入说明](https://docs.godotengine.org/en/stable/classes/class_projectsettings.html#class-projectsettings-property-audio-driver-enable-input) 验收权限。系统禁止录音时可能只返回静音，不能用图标或播放状态证明对方能听见。

## 公测服的自建语音

公测服使用带仓库补丁的 LiveKit 1.14.1。先在 Linux amd64 上用 `scripts/build-livekit-server.sh` 构建，或在通过测试后将最后一步改为 `CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -mod=readonly -buildvcs=false -trimpath -o livekit-server ./cmd/server` 交叉编译。

- 将二进制和 `ops/livekit-ports.sh` 安装到 `/opt/hjxpj/bin/`，文件名分别为 `livekit-server` 和 `livekit-ports.sh`。安装 Ubuntu 的 miniupnpc、iproute2 和 python3，创建无登录权限的系统用户 hjvoice。
- 将 `ops/livekit.yaml` 安装到 `/etc/hjxpj-voice/livekit.yaml`。仅在服务器生成随机的 API Key 和 API Secret，写入同目录下的 keys.yaml，属主 hjvoice，权限 0600。游戏服务用同一组密钥，配置在 root 专用的 `/etc/hjxpj/livekit.env`，权限 0600。禁止将这两个文件复制到仓库或网站。
- Cloudflare Tunnel 仅将语音域名的 `^/rtc(/v1)?(/validate)?$` 路由到 `http://127.0.0.1:7880`。游戏端使用 `LIVEKIT_URL=wss://voice.hjxpj.win`。管理接口不对外提供。信令经过隧道，媒体通过 ICE 直连，语音参与者能看到公网地址。
- 将 ops/systemd 中的 hjxpj-ice.service、hjxpj-ice.timer 和 hjxpj-livekit.service 安装到 /etc/systemd/system。执行 `systemctl daemon-reload` 和 `systemctl enable --now hjxpj-ice.timer hjxpj-livekit.service`。默认网关必须支持 UPnP 并持有公网 IPv4。每五分钟续租 UDP 7882 和 TCP 7881，租期一小时。公网地址变化会重启 LiveKit，正在通话的用户需重新连接。未配置 TURN/TLS，限制直连的网络可能无法通话。
- 用 `systemctl show -p Result hjxpj-ice.service` 检查续租结果，正常时该 oneshot 单元运行结束后是 inactive。用 `upnpc -l` 核对两条 HJXPJ LiveKit 规则。用隔离的游戏进程和内存数据库运行本页的语音测试，确认收到非静音音频，再在无活跃房间时重启游戏服务。
- 停用时先移走游戏服务的 livekit.env 并重启游戏服务，然后执行 `systemctl disable --now hjxpj-ice.timer hjxpj-livekit.service`。映射会在租期结束后失效。若需立即清理，先确认规则的目标仍是本机，再执行 `upnpc -d 7882 UDP` 和 `upnpc -d 7881 TCP`。
