# Android 自动更新配置

记录日期：2026-10-28。源码保持私有，公开仓库只分发安装包、用户可读的更新说明与更新清单。源码仓库是否公开与 Android 安装签名兼容无关。

## 当前接线

- 私有源码：`meYesWho/fei-music`。
- 公开安装包：<https://github.com/meYesWho/fei-music-releases>。
- 酷狗更新清单：`update.json`，APK 为 `app-release.apk`。
- 酷我更新清单：`update-kuwo.json`，APK 为 `app-kuwo.apk`。
- 两个 Android flavor 分别选择自己的清单与包名，共用公开 Release 仓库。
- `lib/config/app_config.dart` 开启检查并固定公开仓库；应用里不保存 GitHub Token，不读取原作者的版本 API。
- Android 首页启动后后台检查，发现更高版本码时展示更新提示；「设置 → 关于 → 检查更新」支持手动检查。网络失败不等于已经最新，手动检查会显示失败。
- 点击更新打开浏览器下载公开 APK，安装由用户在系统界面确认。本次没有实现静默安装或 iOS/Windows 自动更新。

## 强制更新

- Android 启动时先读取公开更新清单。只有存在更高 `versionCode` 且 `forceUpdate` 为 `true` 时，才会阻止登录、播放和其他应用功能，并显示不能通过返回键关闭的更新页。
- 正式发布或推送版本标签时，公开清单默认启用强制更新；Actions 手动运行 **Analyze & Build Android** 时也默认勾选 `force_update`。手动运行时取消勾选并对同一标签重新运行可关闭。强制标记不会要求已安装该版本或更高版本的用户降级。
- 强制更新页提供下载及重新检查。Android 安装仍由系统确认；从浏览器返回后会重新检查安装结果。首次检查遇到网络错误时允许正常启动，强制更新不能在离线状态下阻止使用。
- 新的启动拦截只包含在带有此实现的客户端中；发布强制标记前，先确保目标 APK 已发布，且用户已有可检查更新的客户端版本。
- v9.0.6 会作为首个启用启动拦截的版本。9.0.5 及更旧版本在获得 9.0.6 安装包与强制清单后才会被要求更新；当前版本不会被追溯锁定。

## 必须由仓库拥有者配置的 Secret

1. GitHub → Settings → Developer settings → Personal access tokens → Fine-grained tokens，新建专用 Token。
2. Resource owner 选 `meYesWho`；Repository access 只选 `fei-music-releases`；Repository permissions 中 **Contents = Read and write**。Metadata 只读为系统默认；设置合适的过期时间并按时更新。
3. 回到**私有源码仓库** → Settings → Secrets and variables → Actions → New repository secret。
4. Name 为 **`RELEASES_TOKEN`**，Secret 填上一步的 Token。

不要放到公开仓库的文件或移动应用里。2026-10-28 签名迁移前检查时，源码仓库仅配置了 `RELEASES_TOKEN`；迁移后的长期签名还必须配置下文四项 Android 签名 Secret。这两类 Secret 用途不同：前者用于上传公开安装包，后者用于保持安装签名一致。

## 首次启用与后续发布

现有旧安装包关闭了更新检查，不能靠服务器配置让它自己开启。需要先保存并提交当前更新接线，构建一次新 APK，手动安装这一版；之后才能收到后续版本提示。

后续例如发布 `v9.0.10`：

1. 同步修改 `pubspec.yaml` 与 `AppConfig.appVersion` 为标准 `major.minor.patch` 版本，更新 `appVersionCode`，并提交推送。版本码必须比已发布版本大。
2. 在私有源码仓库创建并正式发布 `v9.0.10` Release，写面向用户的说明；保存草稿不会分发。也可推送匹配标签或手动运行指定标签。
3. Actions 固定源码提交构建；成功包上传私有 Release，再用 `RELEASES_TOKEN` 上传公开仓库。
4. 公开上传只包含白名单安装包；过滤私有仓库的自动生成说明及私有仓库链接，不上传源码。需要特别保密的内容也不要写进用户更新说明或版本标题。
5. 只有 Android APK 成功时生成 `update.json`，且清单最后上传；新公开 Release 使用草稿暂存，完成后发布。失败平台跳过。无 Android 成功包的 Release 不设为最新更新。
6. 检查公开 Release 下是否有 `app-release.apk`、`update.json`、`app-kuwo.apk` 与 `update-kuwo.json`，再用两种上一版本的 App 手动检查。旧版本补发不会把对应品牌更新源降级；预发布不进入稳定更新清单。

公开安装包仓库的标签指向它自己的占位提交，不能据此取源码；安装包对应的源码 SHA 以私有仓库同名标签及 Actions 记录为准。

## 签名必须固定

包名当前为 `com.hoilai.mm.music`，覆盖更新同时要求包名一致、签名证书一致、Android 版本码递增。仅下载地址正确不能保证覆盖安装。

以下为 2026-10-28 签名迁移前，对旧公开安装包及 Actions 记录的实际校验：

- 已发布 v9.0.5 的 APK 证书 SHA-256：`57a1fcc76acff3a5e39df59498ed20a5137ca055be7035d3e2d2e90c1ac867d8`。
- 已发布 v9.0.6 的 APK 证书 SHA-256：`83b178e6ff88f3c368a0c970a3b64e6b25c6c910367f656f649a19a41f024f3d`。
- 两者均为 debug 证书，但属于不同私钥，因此系统拒绝从 9.05 覆盖安装原 9.06。增加版本码、修改下载地址或将仓库公开均不能解决。
- [9.05 标签构建记录](https://github.com/meYesWho/fei-music/actions/runs/40486396284) 明确显示未配置签名 Secret，`android-debug-keystore-v1` 缓存未命中；结束时又因 `~/.android/debug.keystore` 路径不存在而未保存缓存。当前仓库缓存列表也没有该项。构建成功或存在 APK 附件不代表保留了签名私钥。

要保留 9.05 数据直接覆盖安装，必须恢复与其指纹对应的 keystore 私钥及密码；APK 中的公开证书无法还原私钥。如果没有其他备份，不能再生成同一签名。此时需要安排一次备份、切换签名及重新安装；卸载前先导出或备份本地数据，并确认账号内歌单与本地数据的区别。不要把“更换证书后能覆盖旧包”当成修复结果。

2026-10-28 已明确选择迁移到新的长期发布签名。新签名不能覆盖原 9.05 / 原 9.06，需要先备份本地数据，再完成一次重新安装；完成迁移后，未来版本统一使用该长期证书，保持包名一致且版本码递增即可覆盖更新。keystore 与恢复所需口令应单独备份，本机与 CI 使用同一文件；不要只依赖 Actions 缓存。

本次长期签名配置已完成：

- 新证书 SHA-256：`23967fe75436da5ab9d4627453a727a666dd9de6e45b1211179ebd38019eb6f5`，源码仅保存该公开指纹。
- 私钥保存在本机项目外的 `~/.local/share/fei-music-signing/release-20261028/`；`android/key.properties` 指向该文件，已被 Git 忽略。
- 独立恢复备份在 `~/Documents/慧声飞扬签名备份-20261028/` 和同名 ZIP，包含 keystore、口令及恢复说明。应再复制到离线安全位置，不要将该 ZIP 作为 Release 附件或提交源码。
- 私有源码仓库 `meYesWho/fei-music` 的以下四项 Actions Secrets 已配置，原 `RELEASES_TOKEN` 保留。今后无需每次生成或上传新密钥。
- 本次生成本地迁移包供备份数据后重新安装；没有替换公开 Release。签名保护与界面源码仍需正常提交推送，后续发布使用新提交及递增版本号，避免重打旧标签重新引入旧流程。

私有源码仓库 Actions Secrets 支持现有四项：

| 名称 | 内容 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 选定 keystore 文件的 Base64 |
| `ANDROID_KEYSTORE_PASSWORD` | keystore 密码 |
| `ANDROID_KEY_ALIAS` | 密钥别名 |
| `ANDROID_KEY_PASSWORD` | 密钥密码 |

酷我 flavor 默认沿用上面的现有签名配置。需要独立签名时，可额外配置 `ANDROID_KUWO_KEYSTORE_BASE64`、`ANDROID_KUWO_KEYSTORE_PASSWORD`、`ANDROID_KUWO_KEY_ALIAS`、`ANDROID_KUWO_KEY_PASSWORD` 和 `ANDROID_KUWO_CERTIFICATE_SHA256`。证书指纹取酷我长期发布 keystore 的 SHA-256，必须与实际上传 APK 的签名证书一致。

本机酷狗使用被 Git 忽略的 `android/key.properties`，酷我使用 `android/key.kuwo.properties`，都通过 `storeFile` 指向各自 keystore。固定指纹文件分别为 `android/release-certificate.sha256` 与 `android/release-certificate-kuwo.sha256`。不要提交密钥配置文件或密码，也无需将密码发到聊天中。

修复后的本地构建及 CI 已禁止 release 回退 debug 签名。缺少配置或证书与 `android/release-certificate.sha256` 不符时直接失败，上传前通过 `.github/scripts/verify_apk_signing.py` 再校验真实 APK。固定指纹对应迁移后的长期发布证书，与私钥一起确定后不再随构建或版本变化。校验通过只代表使用了该长期证书，不表示能覆盖迁移前使用其他证书的旧包。不要通过修改固定指纹绕过校验。

### 本次迁移验证

- 本机正式 906 包与仅供升级测试的 907 包均通过固定证书验签。
- 独立临时模拟器先安装新签名 906，再执行 `adb install -r` 覆盖为同签名 907，两次均成功，系统版本码确认为 907；用户原有模拟器未卸载或清空。
- [GitHub Actions 签名验证构建](https://github.com/meYesWho/fei-music/actions/runs/40653708688) 已成功，未指定发布标签，公开发布步骤跳过。已读取构建日志中的真实 APK 签名，指纹与本机新长期证书完全一致；新的本地防护代码仍需提交推送后上线。
- 新签名本地迁移包：`~/Documents/慧声飞扬安装包/慧声飞扬-9.06-长期签名.apk`。907 包仅为升级测试，不是公开版本。

## 代码位置及验证

- 检查源、仓库固定值：`lib/config/app_config.dart`。
- HTTPS 清单读取、整数版本码比较、下载地址限定：`lib/services/app_update_service.dart`。
- 自动检查：`lib/ui/pages/home_page.dart`；手动入口：`lib/ui/pages/about_page.dart`。
- 生成清单：`.github/scripts/create_update_manifest.py`，校验标签、pubspec 与 AppConfig 版本一致，附带 APK 大小与 SHA-256（当前浏览器下载路径不执行应用内摘要校验）。
- 镜像发布：`.github/scripts/publish_public_release.py`、`.github/workflows/flutter-ci.yml`。
- 公开发布串行执行，拒绝私有草稿，预发布不生成稳定清单。发布工具来自 workflow 提交，应用元数据来自被打包提交，因此新 workflow 手动补发旧标签也能读取旧版本。

本次临时检查放在 `/tmp/kgka-auto-update/`，不随仓库分发。新逻辑已做清单/版本/错误/下载地址校验测试与发布边界测试；后续修改应重新检查。国内网络访问 GitHub 可能失败；如需提高可达性，应单独配置受控下载站或 CDN，再明确调整当前下载地址白名单。
