# 双平台首发准备

Apple App Store 首发仅限德国（DE），免费。已在 [App 供应情况](https://appstoreconnect.apple.com/apps/6851778260/distribution/pricing/availability) 核对仅德国「App 发布时供应」，未勾选未来新增地区。定价基准为德国，€0.00。1.1.0（7）于 2026-12-24 已提交，[苹果审核记录](https://appstoreconnect.apple.com/apps/6851778260/distribution/reviewsubmissions/details/2eedcd43-3d43-471a-b130-fc968548ab41) 显示等待审核。已选择审核通过后自动发布，尚未上架。Google Play 暂不变更。

## 德国区 iOS 首发

- 已注册 `com.royalgrandlisboa.holdem` 并创建 [Royal Grand Lisboa Hold'em](https://appstoreconnect.apple.com/apps/6851778260/distribution/ios/version/inflight)，SKU 为 `RGL-HOLDEM-IOS`。已保存版本 1.1.0、卡牌游戏和娱乐场游戏分类、德语副标题、描述与关键词，明确提示游戏采用简体中文。候选构建号为 7。已上传两组各三张实机界面截图，来自隔离数据库的 Godot 渲染，未在真机上截取。
- 免费 App 协议有效。欧盟交易商声明尚待完成，先前流程要求名称证明。不要将验证材料写入仓库。
- 候选归档位于 `client-godot/build/ios7/build/RoyalGrandLisboaHoldem.xcarchive`。使用 Godot 4.8 在独立副本中去除 Beta 版本后缀，关闭 Wi-Fi 信息能力并去除局域网用途说明。正式版只连接公网，调试版仍支持局域网。导出 Xcode 工程后运行 `ops/ios-plist.py`。Release 归档使用 `CODE_SIGN_IDENTITY="Apple Development"` 配合自动签名，本地验签通过。已通过 Apple 云端分发签名并上传 1.1.0（7）。构建 5 和 6 不含年龄门槛，不用于首发。后续构建请递增构建号，勿直接使用旧版 iOS 开发预设中的构建号。
- 分级问卷计算为 18+。启动时在本地检查自报出生日期，不保存，不具备身份认证能力。隐私答复已发布。商务页面仍提示完成欧盟交易商合规，审核通过后仍需确认德国的实际供应状态。

## 先处理的事项

1. **账号与排期**。已有 Apple 账号，确认开发者计划有效、团队权限、协议和 App Store Connect 应用记录。本机仅检出 Apple Development 身份。先走 Xcode 归档、分发签名和 TestFlight。Google Play 尚未开户，按实际主体选择个人或组织。新个人账号需至少 12 名测试者连续加入封闭测试 14 天，在满足条件后申请生产权限。建议邀请 15 至 20 人，记录实测反馈和修复。[Google 官方测试说明](https://support.google.com/googleplay/android-developer/answer/14151465)
2. **德国**。在 App Store Connect 声明欧盟交易者身份，若为交易者，准备核验并公开地址、电话和邮箱。Google Play 按实际内容完成 IARC 问卷，核对德国 USK 结果。Apple 单独填写年龄分级。披露持续出现的模拟赌博、多人互动及实际出现的暴力、烟酒等内容。准备德语隐私说明与客服入口，核对运营主体、处理目的和依据、数据存储地点、跨境传输、保留期限及用户权利。[Apple 欧盟说明](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/) · [USK 分级](https://usk.de/en/home/age-classification-for-games-and-apps/games-and-apps-in-the-iarc-system/) · [Apple 分级](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)
3. **品牌与玩法**。创作者说明游戏为自创。现实中也有 [Grand Lisboa](https://www.sjmresorts.com/en/experience/top-things-do-macau)，创建正式应用记录前核查名称、图标、场景和素材权利，避免暗示官方合作。现有包名和品牌保留。确认所有入口均无充值、兑现、实物奖品、场外结算引导或真钱博彩广告。检查昵称等玩家可见内容的过滤、举报、屏蔽和客服处理流程。[Apple 1.2、5.2、5.3](https://developer.apple.com/app-store/review/guidelines/) · [Google 博彩政策](https://support.google.com/googleplay/android-developer/answer/9877032)
4. **账号与隐私**。已发布 [隐私政策](https://hjxpj.win/privacy/) 和 [支持页](https://hjxpj.win/support/)。构建 7 在登录页和我的账号提供隐私链接，账号页支持密码确认删除。Google Play 的独立网页删号入口仍待处理。删除前验证账号归属，注册邮箱未经验证，不能只凭填写邮箱删除。处理在桌结算、会话失效、主库删除、本机缓存及备份到期和恢复后的防回填。用隔离账号测试完整流程。[Apple 5.1.1](https://developer.apple.com/app-store/review/guidelines/) · [Google 删除要求](https://support.google.com/googleplay/android-developer/answer/13327111)
5. **数据申报**。按实际服务端及 SDK 数据流核对 Apple App Privacy 和 Google Data safety。已有邮箱、玩家 ID、昵称、角色、头像、参与手数、筹码和登录凭据处理，另核对网络日志、备份、第三方处理方和本地战绩。勿直接勾选不收集数据。
6. **提审验收**。准备无个人资料的可用审核账号，凭据只填入审核后台。验证手机、平板、切网重连、两台真机同桌、密码恢复和删除。提供真实对局截图，遮去邮箱和恢复码。当前界面为简体中文，英德文商店说明不代表游戏已翻译。

## 构建记录

- Google Play 独立预设沿用 com.royalgrandlisboa.holdem，版本 1.0.0，versionCode 2。公测 APK 版本码为 1。如需覆盖安装，先确认 Play 应用签名证书与官网 APK 一致。上传密钥与应用签名密钥用途不同。
- 在 Godot 4.8 安装 Android 构建模板。使用 JDK 17，默认 JDK 27 与该模板 Gradle 8.14.5 不兼容。可在本地 android/build/gradle.properties 中设置 org.gradle.java.home 指向 JDK 17。配置上传签名后从 client-godot 运行以下命令，勿提交凭据。

```sh
mkdir -p build/android
godot --headless --path . --export-release "Google Play" "$PWD/build/android/royal-grand-lisboa-holdem.aab"
```

- 本次在隔离副本关闭签名验证 Release 导出，检查归档完整性、arm64-v8a、安装时资源包和合并清单。最低 API 24，目标 API 36。导出后出现 Godot 退出阶段的 shutdown_adb_on_exit 设置错误。仍须签名并经 Play 内部测试安装，检查设备兼容性及资源加载。
- iOS 参照 [公测流程](beta.md) 清理空权限说明，检查正式版是否仍需 Wi-Fi 能力和局域网说明。复核隐私清单、加密出口申报和签名，再上传 TestFlight。

## 商店文案草稿

| 语言 | 标题 | 副标题 |
| --- | --- | --- |
| 简体中文 | 皇家新葡京德扑 | 好友开桌，机器人陪练 |
| English | Royal Grand Lisboa Hold'em | Private tables and bot play |
| Deutsch | Royal Grand Lisboa Hold'em | Pokerrunden mit Freunden |

**简体中文**

把六位房间号发给好友，约一桌德州扑克。自己设置人数、盲注和初始筹码，或先和机器人练习，试试不同的打法。五位角色各有专属语音和动作。需要联网和邮箱账号。仅使用虚拟筹码，不支持充值、提现或兑换奖品。

**English**

The game interface is in Simplified Chinese. Share a six-digit room code to play Texas Hold’em with friends. Choose the table size, blinds and starting stack, or practice against bots with a separate stack. Pick one of five characters with unique voices and animations. An internet connection and an email account are required. Virtual chips cannot be purchased, cashed out or exchanged for prizes.

**Deutsch**

Die Spieloberfläche ist auf vereinfachtem Chinesisch. Teile den sechsstelligen Raumcode mit Freunden und spielt gemeinsam Texas Hold’em. Lege die Spielerzahl, die Blinds und die Startchips fest oder übe mit separaten Chips gegen Bots. Wähle eine von fünf Figuren mit eigener Stimme und eigenen Animationen. Du brauchst eine Internetverbindung und ein Konto mit E-Mail-Adresse. Die virtuellen Chips lassen sich weder kaufen noch auszahlen oder gegen Preise eintauschen.

**英文审核备注草稿**

The interface is in Simplified Chinese. Sign in with the review credentials provided in App Store Connect. Tap 快速开始 · 练习 to practice against bots. To test multiplayer, tap 创建房间 and set the bot count to zero. On a second device with a separate account, tap 加入房间 and enter the six-digit room code. Practice chips are separate from the account balance. The game uses virtual chips only and offers no real-money wagering or rewards.
