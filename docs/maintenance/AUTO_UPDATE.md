# Android 自动更新配置

记录日期：2026-10-27。源码保持私有，公开仓库只分发安装包、用户可读的更新说明与更新清单。

## 当前接线

- 私有源码：`meYesWho/fei-music`。
- 公开安装包：<https://github.com/meYesWho/fei-music-releases>。
- 更新清单：<https://github.com/meYesWho/fei-music-releases/releases/latest/download/update.json>。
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

不要放到公开仓库的文件或移动应用里。此 Secret 尚未由本次工作代填；没有配置时，私有 Release 仍会上传安装包，公开同步步骤会明确失败。

## 首次启用与后续发布

现有旧安装包关闭了更新检查，不能靠服务器配置让它自己开启。需要先保存并提交当前更新接线，构建一次新 APK，手动安装这一版；之后才能收到后续版本提示。

后续例如发布 `v9.0.7`：

1. 同步修改 `pubspec.yaml` 为 `9.0.7+907`、`AppConfig.appVersion` 为 `9.07`、`appVersionCode` 为 `907`，更新关于页说明并提交推送。版本码必须比已发布版本大。
2. 在私有源码仓库创建并正式发布 `v9.0.7` Release，写面向用户的说明；保存草稿不会分发。也可推送匹配标签或手动运行指定标签。
3. Actions 固定源码提交构建；成功包上传私有 Release，再用 `RELEASES_TOKEN` 上传公开仓库。
4. 公开上传只包含白名单安装包；过滤私有仓库的自动生成说明及私有仓库链接，不上传源码。需要特别保密的内容也不要写进用户更新说明或版本标题。
5. 只有 Android APK 成功时生成 `update.json`，且清单最后上传；新公开 Release 使用草稿暂存，完成后发布。失败平台跳过。无 Android 成功包的 Release 不设为最新更新。
6. 检查公开 Release 下是否有 `app-release.apk` 与 `update.json`，再用上一版本的 App 手动检查。旧版本补发不会把更新源降级；预发布不进入稳定更新清单。

公开安装包仓库的标签指向它自己的占位提交，不能据此取源码；安装包对应的源码 SHA 以私有仓库同名标签及 Actions 记录为准。

## 签名必须固定

包名当前为 `com.hoilai.mm.music`，覆盖更新同时要求包名一致、签名证书一致、Android 版本码递增。仅下载地址正确不能保证覆盖安装。

此次实际校验发现：

- 已发布 v9.0.2 的 GitHub APK 使用 debug 证书 SHA-256：`cb1c65ea2b59a5223c13ca51a95423e95eb4c99dc607c7ec892df102b56b1ccb`。
- 本机 APK 使用另一张 debug 证书 SHA-256：`3a4478fbbc0c8f79e6cf86bb14724c70d1589107196f8a57997238af58023385`。

两者不能互相覆盖安装。CI 的 debug keystore 缓存也不是长期签名备份。正式分发前应确定一套长期保存的 keystore，并在本机与 CI 统一使用。若无法找回旧版证书，首次切换新证书通常需要卸载旧版，可能丢失本地数据；先备份或导出需要的内容。

私有源码仓库 Actions Secrets 支持现有四项：

| 名称 | 内容 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 选定 keystore 文件的 Base64 |
| `ANDROID_KEYSTORE_PASSWORD` | keystore 密码 |
| `ANDROID_KEY_ALIAS` | 密钥别名 |
| `ANDROID_KEY_PASSWORD` | 密钥密码 |

本机使用被 Git 忽略的 `android/key.properties` 指向同一 keystore；不要提交文件或密码。不配置时当前流程仍回退 debug 签名，不应把这种回退当成已解决长期更新兼容。

## 代码位置及验证

- 检查源、仓库固定值：`lib/config/app_config.dart`。
- HTTPS 清单读取、整数版本码比较、下载地址限定：`lib/services/app_update_service.dart`。
- 自动检查：`lib/ui/pages/home_page.dart`；手动入口：`lib/ui/pages/about_page.dart`。
- 生成清单：`.github/scripts/create_update_manifest.py`，校验标签、pubspec 与 AppConfig 版本一致，附带 APK 大小与 SHA-256（当前浏览器下载路径不执行应用内摘要校验）。
- 镜像发布：`.github/scripts/publish_public_release.py`、`.github/workflows/flutter-ci.yml`。
- 公开发布串行执行，拒绝私有草稿，预发布不生成稳定清单。发布工具来自 workflow 提交，应用元数据来自被打包提交，因此新 workflow 手动补发旧标签也能读取旧版本。

本次临时检查放在 `/tmp/kgka-auto-update/`，不随仓库分发。新逻辑已做清单/版本/错误/下载地址校验测试与发布边界测试；后续修改应重新检查。国内网络访问 GitHub 可能失败；如需提高可达性，应单独配置受控下载站或 CDN，再明确调整当前下载地址白名单。
