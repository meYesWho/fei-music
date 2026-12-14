<p align="center">
  <img src="lib/assets/logo.png" alt="慧声飞扬 App 图标" width="120" height="120" />
</p>

<h1 align="center">慧声飞扬</h1>

<p align="center">
  <strong>一个精致的第三方音乐客户端</strong>
  <br />
  基于 Flutter 构建 · 支持多平台 · Material You 设计
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.11+-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.11+-0175C2?logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Version-9.1.1-4CAF50" alt="Version" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" alt="Android" />
  <img src="https://img.shields.io/badge/Platform-iOS-000000?logo=apple&logoColor=white" alt="iOS" />
  <img src="https://img.shields.io/badge/Platform-Windows-0078D6?logo=windows&logoColor=white" alt="Windows" />
  <img src="https://img.shields.io/badge/Platform-macOS-000000?logo=apple&logoColor=white" alt="macOS" />
  <img src="https://img.shields.io/badge/Platform-Linux-FCC624?logo=linux&logoColor=black" alt="Linux" />
  <img src="https://img.shields.io/badge/Platform-Web-4285F4?logo=google-chrome&logoColor=white" alt="Web" />
</p>

---

## 📖 简介

本地定制及后续更新维护请先阅读：[本地定制与上游更新记录](LOCAL_CUSTOMIZATIONS.md)。

慧声飞扬是一款功能丰富的 **第三方音乐播放器**，使用 Flutter 框架构建，支持 Android、iOS、Windows、macOS、Linux 及 Web 六大平台。它提供跨平台音乐搜索、在线播放、歌词展示、下载缓存等完整的音乐体验，并采用 Material You 设计语言，支持深色模式和高度自定义主题。

> 🔌 该项目通过第三方 API 获取音乐数据，仅供学习交流使用。

---

## 📸 预览

以下为 Android 模拟器运行当前页面的截图，按手机、平板与车机尺寸渲染；采集时通过真实接口播放周杰伦《晴天》，使用真实封面与同步歌词。

| 手机首页 | 手机播放 | 手机歌词 |
|:-------:|:-------:|:-------:|
| ![手机首页](screenshots/home.png) | ![手机播放](screenshots/phone-player.png) | ![手机歌词](screenshots/phone-lyrics.png) |

| 我的 · 彩色入口 | 设置 | 极光登录 |
|:--------------:|:----:|:--------:|
| ![我的](screenshots/library.png) | ![设置](screenshots/settings.png) | ![登录](screenshots/login.png) |

### 平板歌词播放

![平板歌词播放](screenshots/tablet-lyrics.png)

### 1024 × 634 横屏播放

![横屏播放](screenshots/tablet-reference.png)

### 车机首页

![车机首页](screenshots/car-home.png)


---

## ✨ 核心功能

### 🎵 音乐播放

- **多音质切换** — 标准 (128K) / 高品质 (320K) / 无损 (FLAC) 三种音质
- **智能降级** — 播放失败时自动降级到更低音质重试，保证播放连续性
- **后台播放** — 支持 Android 通知栏控制及锁屏播放
- **播放模式** — 列表循环 / 随机播放 / 单曲循环
- **倍速播放** — 支持 0.5x ~ 3.0x 变速播放
- **音频均衡器** — 7 种预设音效（流行、摇滚、人声、低音、古典、电子、平板）
- **低音增强** — 0~100% 强度可调
- **定时停止** — 支持按时间或当前歌曲播放完毕后自动停止

### 🎤 歌词

- **逐字歌词** — 支持 KRC 格式的逐字高亮歌词
- **歌词翻译** — 支持翻译和罗马音显示
- **桌面歌词** — 桌面端悬浮歌词窗口
- **歌词交互** — 双击跳转进度 / 长按复制 / 字体大小可调
- **本地歌曲歌词** — 优先读取同名 LRC 和内嵌时间歌词，缺失时自动联网匹配并缓存，后续可离线显示

#### 本地歌曲如何显示歌词

1. 在 Android 的「我的 → 本地音乐」中授权读取音频并扫描歌曲。
2. 播放歌曲时，先尝试读取可访问的同名 `.lrc` / `.LRC` 文件和音频内嵌时间歌词；LRC 支持 UTF-8、带 BOM 的 UTF-16 和 GBK 编码。
3. 没有可用时间歌词时，先读取已缓存的匹配结果，再按歌曲名、歌手和时长联网查找歌词。成功匹配后自动保存，下次播放无需再次联网。

匹配依赖音频标签；标签缺失时会尝试从文件名识别。信息不足或找不到对应录音时不会强行套用其他版本的歌词。网络请求失败不会缓存为空结果，下次播放会重试；只有普通文本内嵌歌词时，会在没有匹配结果的情况下展示该文本。Android 的文件访问权限可能影响同目录 LRC 的读取。

### 🔍 搜索与发现

- **多平台搜索** — 支持酷狗 + 网易云音乐双源搜索
- **搜索建议** — 实时搜索联想
- **热搜关键词** — 分类展示热门搜索
- **搜索历史** — 本地保存，支持标签式快捷搜索
- **每日推荐** — 个性化歌曲推荐
- **推荐歌单** — 热门歌单浏览
- **FM 电台** — 推荐电台 + 分类电台

### 📚 音乐库管理

- **歌单管理** — 创建 / 收藏 / 重命名 / 排序 / 批量删除
- **歌单分享** — 一键复制歌单歌曲列表到剪贴板
- **歌单导入** — 通过 ID 导入他人歌单
- **跨平台歌单导入** — 在「我的」粘贴 QQ 音乐 / 网易云歌单分享链接，可新建或选择目标歌单，查看导入进度和未匹配结果
- **歌单内搜索** — 快速查找歌单中的歌曲
- **收藏歌曲** — 我喜欢 / 收藏管理
- **云盘** — 个人云盘音乐存储
- **专辑商店** — 新专辑浏览

#### 导入 QQ 音乐自建歌单

1. 在 QQ 音乐中把要导入的歌单设为公开，使用「分享」复制歌单链接或整段分享文本。
2. 登录慧声飞扬并使用酷狗账号，打开「我的 → 导入 QQ / 网易云歌单」，粘贴内容后点击「解析歌单」。
3. 确认歌单名称和歌曲数量，选择新建歌单或已有的自建歌单，再点击「开始导入」。
4. 完成后查看新增、已存在、未匹配及请求失败的数量；未匹配和失败歌曲可以展开查看。可停止导入，也可重新导入以重试失败项。

QQ 导入支持短链接和歌单详情链接，直接读取公开歌单并分页获取歌名、歌手和时长，再匹配到当前曲库。目标歌单已有歌曲按 hash 跳过，源歌单中同名但不同歌手的歌曲会分别匹配。私密、失效或不可读取的歌单会提示错误；部分歌曲不可读取时会显示原始数量与可读取数量的差异。网易云分享链接继续使用服务器解析。

### 📥 下载与缓存

- **下载管理** — 支持并发下载、断点续传、进度追踪
- **播放缓存** — 自动缓存播放过的歌曲，LRU 策略上限 300MB
- **数据缓存** — SWR（Stale-While-Revalidate）策略，分级 TTL
- **缓存可视化** — 数据缓存 / 下载 / 播放缓存大小查看与清理

### 🎨 个性化

- **Material You** — 支持 Dynamic Color，8 种预设种子色
- **深色模式** — 跟随系统或手动切换
- **自定义背景** — 支持从相册选取图片作为全局背景，可调透明度
- **自定义 API** — 支持配置自定义 API 地址

### 📊 数据统计

- **播放历史** — 最近播放歌曲记录（最近 500 首）
- **播放统计** — 累计播放次数、听歌时长
- **Top 榜单** — 最常听歌手 / 歌曲 Top 10

---

## 🏗️ 技术栈

| 类别 | 技术 |
|---|---|
| **框架** | Flutter (SDK ^3.11.5) |
| **语言** | Dart |
| **音频播放** | `just_audio` — 低延迟音频引擎 |
| **后台播放** | `audio_service` — 通知栏控制 & 后台保活 |
| **音频焦点** | `audio_session` — 系统级音频焦点管理 |
| **HTTP** | `http` (API 请求) + `dio` (文件下载) |
| **持久化** | `shared_preferences` — 设置 & 缓存 |
| **状态管理** | `ChangeNotifier` + `AnimatedBuilder`（原生方案） |
| **路由** | Navigator 1.0 |
| **设计系统** | Material 3 (Material You) |
| **代码规范** | `flutter_lints` |

---

## 📐 架构设计

```
┌─────────────────────────────────────┐
│              UI Layer               │
│   Pages · Widgets · AppTheme        │
├─────────────────────────────────────┤
│           Controllers               │
│   Auth · Player · Download · Theme  │  ← ChangeNotifier
├─────────────────────────────────────┤
│            Services                 │
│   MusicApi · CacheService           │
│   DownloadService · AudioHandler    │
├─────────────────────────────────────┤
│              Core                   │
│   ApiClient (HTTP + 重试 + Session) │
├─────────────────────────────────────┤
│             Config                  │
│   AppConfig · Models                │
└─────────────────────────────────────┘
```

- **分层清晰** — UI → Controller → Service → Core，单向依赖
- **手动 DI** — 构造函数注入，无第三方 DI 框架
- **SWR 缓存** — 先返回缓存数据，后台刷新，失败回退缓存
- **自动重试** — 网络请求指数退避重试（2 次，500ms/1s）
- **Session 管理** — `X-Kg-Session-Id` 持久化，自动恢复登录

---

## 🚀 快速开始

### 环境要求

- Flutter SDK（附带 Dart >= 3.11.5）
- Dart SDK >= 3.11.5
- Android Studio / VS Code
- 目标平台对应的 SDK

### 安装与运行

```bash
# 克隆仓库
git clone https://github.com/meYesWho/fei-music.git
cd fei-music

# 安装依赖
flutter pub get

# 运行（选择目标平台）
flutter run          # 自动检测设备
flutter run -d android
flutter run -d ios
flutter run -d windows
flutter run -d macos
flutter run -d linux
flutter run -d chrome
```

#### Android 快速调试

连接模拟器或设备后运行 `flutter run -d emulator-5554 --no-pub` 并保持进程运行，保存 Dart 文件时即可热重载；按 `R` 可热重启。只有需要验证安装包或发布时才运行 `flutter build apk`。避免反复执行 `flutter clean`，它会删除 Gradle 与 Flutter 构建缓存。

### 本地歌词回归测试

```bash
flutter test test/local_lyrics_test.dart
```

覆盖 LRC 编码、MP3 / FLAC 内嵌歌词、联网匹配、缓存离线复用、文件替换后缓存失效，以及同名翻唱和不同录音版本的排除。测试夹具为生成的短音频，不依赖个人音乐文件。

### 歌单导入回归测试

```bash
flutter test test/playlist_import_test.dart
```

覆盖 QQ 短链接跳转、分页、同名不同歌手、重复歌曲、停止导入、写入失败，以及新建歌单到显示导入结果的界面流程。自动化测试使用模拟服务，不会修改真实账号的歌单。

### 编译环境变量

| 变量 | 说明 | 默认值 |
|---|---|---|
| `KA_MUSIC_API_BASE_URL` | 自定义默认 API 地址 | `https://music.api.hoilai.cn` |
| `KA_MUSIC_DEBUG_LYRICS` | 启用歌词调试日志 | `true` |

```bash
# 编译时指定环境变量示例
flutter run --dart-define=KA_MUSIC_API_BASE_URL=https://your-api.com
```

---

## 📁 项目结构

```
lib/
├── main.dart                 # 应用入口
├── assets/
│   └── logo.png              # 慧声飞扬 App 图标
├── config/
│   └── app_config.dart       # 全局配置（API 地址、缓存大小等）
├── core/
│   └── api_client.dart       # HTTP 客户端（重试、Session）
├── controllers/
│   ├── auth_controller.dart  # 登录认证
│   ├── player_controller.dart# 播放引擎
│   ├── download_controller.dart # 下载管理
│   └── theme_controller.dart # 主题管理
├── models/
│   ├── music_models.dart     # 音乐领域模型
│   └── app_version.dart      # 版本更新模型
├── services/
│   ├── music_api.dart        # API 接口封装
│   ├── cache_service.dart    # 数据缓存（SWR）
│   ├── download_service.dart # 文件下载服务
│   ├── music_audio_handler.dart # 后台音频服务
│   └── ...                   # 其他服务
└── ui/
    ├── app_theme.dart        # 主题定义
    ├── adaptive_layout.dart  # 响应式布局
    ├── pages/                # 页面
    │   ├── home_page.dart    # 首页
    │   ├── player_page.dart  # 播放器
    │   ├── library_page.dart # 我的
    │   ├── search_page.dart  # 搜索
    │   └── ...               # 其他页面
    └── widgets/              # 可复用组件
        ├── mini_player.dart  # 迷你播放栏
        ├── artwork.dart      # 封面组件
        └── ...               # 其他组件
```

---

## 仓库打包与版本发布

仓库地址：https://github.com/meYesWho/fei-music

- 推送到 `main` 后会运行 Android、Windows、iOS 并行打包流程，失败平台不阻断成功包的发布。
- 也可在仓库 **Actions** 中选择工作流，点击 **Run workflow** 手动打包。
- 完成后进入该次运行的 **Artifacts**，下载 `fei-music-release-apk`、`fei-music-windows-x64` 或 `fei-music-unsigned-ios`。
- 发布 Release、推送版本标签或手动指定 `release_tag` 时，成功包先上传本仓库，再同步到公开的 [安装包仓库](https://github.com/meYesWho/fei-music-releases)。公开仓库不存放应用源码。
- Android 启动时检查公开 `update.json`，也可在「设置 → 关于 → 检查更新」手动检查。详情见 [自动更新配置](docs/maintenance/AUTO_UPDATE.md)。

版本对应关系：

| 应用显示 / 发布标签 | pubspec.yaml 版本 | AppConfig.appVersionCode |
| --- | --- | --- |
| 9.0.0 / v9.0.0 | 9.0.0+900 | 900 |
| 9.0.1 / v9.0.1 | 9.0.1+901 | 901 |
| 9.0.2 / v9.0.2 | 9.0.2+902 | 902 |
| 9.0.9 / v9.0.9 | 9.0.9+909 | 909 |
| 9.1.0 / v9.1.0 | 9.1.0+910 | 910 |
| 9.1.1 / v9.1.1 | 9.1.1+911 | 911 |

发布前同步修改 `pubspec.yaml`、`lib/config/app_config.dart` 的 `appVersion` 和 `appVersionCode`。版本号统一使用 `major.minor.patch` 格式，Android 系统版本名称与应用内显示保持一致。

Android 使用同一份 Flutter 源码构建 `kugouCompat` 与 `kuwoCompat` flavor，分别生成酷狗包 `com.kugou.android` 和酷我包 `cn.kuwo.player`。两者默认沿用当前可用的长期发布签名。需要独立签名时，可为酷我配置 `ANDROID_KUWO_KEYSTORE_BASE64`、`ANDROID_KUWO_KEYSTORE_PASSWORD`、`ANDROID_KUWO_KEY_ALIAS`、`ANDROID_KUWO_KEY_PASSWORD`、`ANDROID_KUWO_CERTIFICATE_SHA256`，本地对应 `android/key.kuwo.properties` 和 `android/release-certificate-kuwo.sha256`。酷狗沿用现有 `ANDROID_KEYSTORE_*` secrets、本地 `android/key.properties` 与固定指纹。两个 flavor 都会校验实际证书，签名文件与密码不提交源码。

签名迁移前，原 9.05 和原 9.06 的公开包误用了不同的 debug 证书，后者无法覆盖前者；原私钥未能找回，现已选择迁移到新的长期签名。新签名包同样不能覆盖这两个旧包，需要先备份本地数据，再完成一次重新安装；此后同包名、同长期证书且版本码递增的新版本才能正常覆盖更新。更改固定指纹不会让旧包变得兼容。iOS 产物沿用未签名方式，安装前需自行签名。

---

## 📄 许可证

本项目仅供学习交流使用，请勿用于商业用途。

---

<p align="center">
  <sub>慧声飞扬 · 小飞、神仙小慧 · Built with Flutter</sub>
</p>
