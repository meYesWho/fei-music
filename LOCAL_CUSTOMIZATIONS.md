# 本地定制与上游更新记录

记录日期：2026-10-27（Asia/Shanghai）。本文用于后续维护和合并开源项目更新；需求发生变化时应同步修订。

## 代码与发布基线

- 当前仓库：`https://github.com/meYesWho/fei-music.git`，分支 `main`。
- 当前已提交基线：`94a61a6f09c7290217073d1906b18f7df7c6afcc`。
- 已发布标签：[v9.0.2](https://github.com/meYesWho/fei-music/releases/tag/v9.0.2)，指向上述提交。
- 该发布包含 Android APK；Windows 和 iOS 在本次云端构建中失败，未生成对应附件。
- 当前只配置了 `origin`，尚未配置独立的 `upstream`。后续更新前应先确认真正的上游仓库地址及目标版本。
- **工作区最新界面与已发布 v9.0.2 不完全相同。** 下节的三个界面文件尚未提交，也未补发到 Release。版本仍是 `9.0.2+902`；应用内沿用现有显示约定 `9.02`，版本码 `902`。

## v9.0.2 之后的本地改动（尚未提交）

| 文件 | 最新修改与应保留的行为 |
| --- | --- |
| `lib/ui/pages/player_page.dart` | 用户否定了 v9.0.2 新加的大专辑卡片。恢复之前的简洁排布，移除整块外框、音质大框及添加/下载按钮底框。短屏封面在左、三个快捷操作在右；较高的平板布局为封面在上、操作行在下。仅优化封面本体：短屏上限 156dp、圆角 14/20dp、单层柔和黑阴影。 |
| `lib/ui/pages/settings_page.dart` | 横屏模式、车机模式、播放面板入口直接放设置首页。顺序为：我的信息 → 个性化 → 布局（三项）→ 播放 → 缓存 → 应用。播放面板入口仍打开现有左右位置/宽度设置页。 |
| `lib/ui/pages/appearance_settings_page.dart` | 个性化二级保留皮肤与背景、字体大小、液态玻璃动效；移除重复的布局三项。 |
| `lib/controllers/local_music_controller.dart` | 四个 Android 专属权限/扫描/封面方法增加 `kIsWeb` 短路判断。这是界面修改前就存在的独立未提交改动，未包含在 v9.0.2 提交内，维护时应单独审查。 |

这次回调只调整封面区和设置入口；歌词渲染、歌词页控制尺寸、底部进度及播放控制的位置没有随之改动。后续优化封面时不要恢复用户已否定的大卡片方案。

### 可恢复补丁

补丁均相对于上述 `94a61a6` 基线生成，**不含本文和 README 的文档改动**：

- [界面改动快照](docs/maintenance/2026-10-27-ui.patch)：上述三个界面文件。
- [独立本地音乐兼容改动](docs/maintenance/2026-10-27-local-music-web-guard.patch)：上述控制器文件。

SHA-256：

```text
5de0a8fcfd243091dd8b978628502f914ca541cfd332af4e2f27a3b51f5d8d8c  2026-10-27-ui.patch
efb32c67aaa72f56c185fb3ae683b2d6c9b90f9be356252888f6f34289ddd6d7  2026-10-27-local-music-web-guard.patch
```

补丁是此日期的恢复快照，不是每次更新都应重新执行的脚本。当前工作区已经包含这些修改，不能重复应用。只有在干净的 `94a61a6` 检出中需要恢复时，才运行：

```sh
git apply --check docs/maintenance/2026-10-27-ui.patch
git apply docs/maintenance/2026-10-27-ui.patch
git apply --check docs/maintenance/2026-10-27-local-music-web-guard.patch
git apply docs/maintenance/2026-10-27-local-music-web-guard.patch
```

## 已提交定制与合并重点

下表记录需要保留的本地行为，方便解决冲突。它是维护索引，不表示每项都是原项目没有的功能。

| 范围 | 维护约定 | 主要代码位置 |
| --- | --- | --- |
| 全屏宽屏播放 | 横屏、平板与车机统一为左侧封面/进度/操作，右侧完整歌词；歌曲信息只出现一次；歌词底部另留 16dp 间距。 | `lib/ui/pages/player_page.dart` |
| 控制按钮 | 封面页播放/暂停基准 78dp、切歌 60dp，小屏按可用宽度缩放；手机歌词页原尺寸保留。循环模式在播放控制行前端，评论放进度条末尾。评论图标 16dp，点击区域 44×48dp，优先突出进度条。 | `lib/ui/pages/player_page.dart` 中 `_Controls`、`_ProgressCommentButton` |
| 更多菜单与音质 | 保持各屏幕布局的功能入口一致；已移入“…”的项目不再重复铺在歌词区。音质使用区分品质的颜色，保留切换回调。 | `lib/ui/pages/player_page.dart` |
| 宽屏播放列表 | 横屏/平板使用侧边播放队列，显示当前歌曲和列表位置，保留 FM 行为；手机继续原有队列方式。 | `lib/ui/widgets/playback_queue_sheet.dart`、`lib/ui/pages/player_page.dart` |
| 车机浏览侧栏 | 侧栏以歌曲信息、实时歌词、进度及操作为主；信息/歌词区域可打开完整播放页，收藏及播放按钮各自独立响应。搜索按钮已放大。 | `lib/ui/pages/app_shell.dart`、`lib/ui/widgets/car_left_player_panel.dart`、`lib/ui/widgets/car_panel_lyrics.dart` |
| 车机窄面板 | 按 SafeArea 后实际可用宽度适配；五按钮放不下时，主行保留上一首/播放/下一首，模式和队列换到次行，保留 48dp 点击区域及短窗口滚动兜底。 | `lib/ui/widgets/car_left_player_panel.dart` |
| 面板位置与宽度 | 左右位置可切换；宽度设置范围 26%–66%，步长 1%，默认 34%。实际显示还受最小可用宽度限制，小屏可能大于所选百分比。 | `lib/controllers/theme_controller.dart`、`lib/ui/pages/playback_panel_settings_page.dart`、`lib/ui/pages/app_shell.dart` |
| 个人信息 | 入口名为“我的信息”，包含 VIP、听歌时长、播放统计、播放历史；退出登录是内容末项，不强制钉在屏幕底部。 | `lib/ui/pages/account_settings_page.dart` |
| 播放页二级设置 | 智能音质、启动播放、恢复上次列表、连接音频设备自动播放、屏幕常亮、非高亮歌词模糊、歌词页播放控制。保留既有互斥与持久化行为。 | `lib/ui/pages/playback_settings_page.dart`、`lib/controllers/player_controller.dart` |
| 个性化 | 皮肤管理已有外观模式，不另外重复增加同类入口；字体、玻璃动效仍在个性化二级。布局三项以当前设置首页为准。 | `lib/ui/pages/appearance_settings_page.dart`、`lib/ui/pages/personalization_settings_page.dart` |
| 音乐游戏移除 | 播放页与设置不再展示音乐游戏入口，后续合并不要重新带回。 | 相关历史提交 `1b0b366`，以及当前播放/设置页 |

现有偏好键应保持兼容，特别是 `theme.car_panel_on_right`、`theme.car_panel_width_fraction`、`theme.landscape_enabled`、`theme.car_mode_enabled` 和 `settings.lyric_scale`；更名时需要迁移旧值。

## 下载位置改造（2026-11-11，未提交）

下载目录从 `Download/KA Music` 改为公共媒体目录，并支持用户自定义，目的是让下载的歌能被系统播放器、车机和其他 App 直接识别，也方便通过电脑导出。

| 项 | 行为约定 |
| --- | --- |
| 默认位置 | Android `Music/慧声飞扬`；iOS 应用文档目录（已开启文件共享，可在「文件」App 看到）；桌面 `~/Music/慧声飞扬` |
| 可选位置 | 公共 Music 目录 / 公共 Download 目录 / 自定义文件夹，存于 `settings.download_location` 与 `settings.download_custom_path` |
| 回退链 | 首选目录不可写 → 公共 Music 目录 → 应用专属文档目录。回退结果在设置页顶部显式提示，不静默 |
| 升级迁移 | 启动时把 `Download/KA Music` 与 `文档目录/KA Music` 的文件搬到当前目录，并按「旧路径 → 新路径」重写 `ka_music_downloads_index`。索引存的是绝对路径，**不做迁移会导致已下载歌曲全部失联** |
| 权限时机 | 启动与设置页预览只读取已授予权限，不弹授权框；仅在真正下载或用户主动切换位置时请求 |
| 媒体库 | Android 下载完成后调用 `MediaScannerConnection.scanFile`（通道 `kgka_music_hl/local_music` 的 `scanFile`），否则系统播放器与车机要等下次全盘扫描才可见 |
| 切换语义 | 切换位置时询问「移动 / 仅切换」：移动会搬文件并更新索引；仅切换时旧文件留在原处且仍可播放，目录占用统计只反映新目录 |

主要代码位置：`lib/services/download_service.dart`（目录解析、可写探测、`migrateFiles`）、`lib/controllers/download_controller.dart`（启动迁移、索引重写、`setDownloadLocation`）、`lib/config/app_config.dart`（`DownloadLocation` 枚举与持久化）、`lib/ui/pages/download_location_page.dart`（设置页）、`lib/services/media_scanner.dart`、`MainActivity.kt` 的 `scanFile` 分支、`ios/Runner/Info.plist` 的 `UIFileSharingEnabled`。

回归测试：`test/download_location_migration_test.dart`。

## 构建与发布约定

- CI Flutter 固定为 `3.47.7`，依赖以 `pubspec.lock` 为准。
- 入口：`.github/workflows/flutter-ci.yml`；iOS 复用 `.github/workflows/ios-build.yml`。
- 发布新 Release（`published`）、推送 `v*` 标签或手动指定 `release_tag` 均支持发布流程。普通分支 push 可以构建，但没有发布标签时不会附加到 Release。
- 各平台独立构建；成功包上传到对应标签的 Release，失败平台跳过。上传需校验标签仍指向构建提交，避免安装包与源码不一致。
- 一定核对 Release 的 **Assets** 真正出现包；Actions 总状态可能因 Windows/iOS 失败而呈红色，应分别查看 Android 与发布上传 job。
- iOS 产物按未签名处理；没有有效签名不能作为普通可安装 IPA 宣称交付。
- 当前缺少完整 Android release 签名配置，构建回退 debug 签名。后续配置正式签名时，应留意与已安装版本的签名兼容性。
- 发布新版本时同步 `pubspec.yaml`、`lib/config/app_config.dart`、关于页更新说明及 Git 标签；只创建新标签不会自动修改应用内版本。

### v9.0.2 已知平台构建问题

[构建记录](https://github.com/meYesWho/fei-music/actions/runs/40452089002)：Android 与发布上传成功，Windows/iOS 失败。

- Windows：当前 MSVC 与插件依赖的实验性协程头不兼容，报 `STL1011` / `experimental/coroutine`。
- iOS：CocoaPods sandbox 与 `Podfile.lock` 不同步。
- 本地 Android 构建还提示 `permission_handler_android` 需要 compileSdk 37，现有 compileSdk 36 在此次构建中仍成功。这是待处理提示，不是本次 APK 失败。

以上问题尚未修复；失败平台按用户要求跳过，后续需要该平台时再单独处理并验证。

### 后续新增：公开安装包更新源（尚未提交）

用户选择源码私有、安装包公开。已新增 `meYesWho/fei-music-releases`，应用更新检查改为它的 `update.json`，恢复关于页手动检查，并新增仅同步二进制与说明的发布脚本。详细配置、版本规则、首次手动安装和签名差异见 [自动更新配置](docs/maintenance/AUTO_UPDATE.md)。`RELEASES_TOKEN` 由用户自行配置；完整自动发布要在提交新 workflow 后再验证。

前文两个日期补丁只包含封面/设置回调及独立 Web 判断，**不包含自动更新接线、发布脚本或文档**。当前工作区新增的更新逻辑需要另行保存到 Git，不能只依靠这两个历史补丁恢复。

### 后续新增：车机侧栏自适应背景（尚未提交）

车机浏览侧栏不再使用固定浅色底，复用全屏歌词播放页的歌曲封面背景：随当前歌曲换封面，沿用玻璃动效开关、渐变遮罩和缺封面渐变兜底。该效果仅作用于侧栏，浏览区域继续跟随原主题。侧栏文字、歌词和控制按钮使用适合深色背景的局部配色，布局、点击区域及面板位置/宽度行为保留。

共享组件为 `lib/ui/widgets/player_artwork_background.dart`，由 `lib/ui/pages/player_page.dart` 与 `lib/ui/widgets/car_left_player_panel.dart` 使用。后续合并不要再分别维护两份背景实现。切歌换封面、玻璃开关、无封面和窄侧栏安全区均有本次临时检查；历史日期补丁不包含这次背景改动。

## 后续合并上游的步骤

1. 先看本文及 `git status`。把当前源码、文档、补丁保存到本地提交或单独备份，再更新依赖和拉取上游；工作区未保存时不要直接覆盖。
2. 确认真正上游地址后再添加 `upstream`。当前仓库只有 `origin`，不要把自己的发布仓库误当成独立上游。
3. 从已保存的本地定制版本创建集成分支（例如 `codex/upstream-sync-YYYYMMDD`），先 fetch、查看差异，再合并明确的上游版本。
4. 冲突时按上表保留最新产品行为，不整文件覆盖播放页、设置页或发布工作流。日期补丁仅帮助比较或恢复基线，不要盲目套到新上游。
5. 做重点验证，再打包。确认通过后合并回日常分支，并更新本文的基线、待办和发布状态。

## 验证基线与快速复查

2026-10-27 实际完成的验证：

- v9.0.2 发布前：现有 77 项测试通过，4 种窄车机侧栏边界检查通过。
- 最新封面/设置回调后：10 种播放页尺寸检查通过（竖屏、窄屏、平板双方向、普通横屏、大小车机、极小屏、矮横屏、大字体安全区），包含入口可达、切歌、进度及菜单检查。
- 最新三个界面文件 `dart analyze` 无错误，仅设置页原有两个 RadioListTile 弃用提示；`git diff --check` 通过。
- 最新 Android release APK 构建成功，约 29.3MB，已安装并打开到模拟器。

临时布局测试及截图位于当时机器的 `/tmp/kgka-wide-v9/`，不属于仓库，可能被系统清理。合并后必须重新验证，不能把本文当成新代码已经通过的证明。

常规检查：

```sh
flutter pub get --enforce-lockfile
dart analyze --no-fatal-warnings
flutter test --no-pub
git diff --check
flutter build apk --release --no-pub
```

界面验收重点：手机封面与歌词页各自尺寸；横屏/平板左右分栏；车机 26%/66% 与左右切换；侧边系统安全区；歌曲队列与 FM；评论、循环模式、音质和“…”入口；设置首页三项可直达。

本地曾出现 Flutter analyze 的 LSP Unicode 路径初始化异常（工作目录含中文），当时独立 `dart analyze` 正常。若复现应先核查工具和路径，不要据此改动业务代码。

## 本记录的维护方式

- 最新三个界面文件、独立兼容改动及这份文档/补丁目前均需后续保存进 Git；本次仅记录，没有新增代码提交或发布。
- 后续提交完成时，在本文记下提交号并移除“尚未提交”的过时状态；日期补丁继续作为历史快照保留。
- 需求发生调整时，优先修改本文件的最新约定，避免把已被用户否定的视觉方案当作保留目标。
