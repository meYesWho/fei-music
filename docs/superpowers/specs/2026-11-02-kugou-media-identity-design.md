# 酷狗媒体源识别配置设计

## 目标

让 Android 车机和蓝牙接收端更稳定地把本应用识别为酷狗兼容的音乐媒体源，同时保留应用现有包名和桌面名称“慧声飞扬”。本次不修改 `applicationId`，也不伪装成酷狗官方包。

## 设计

媒体服务继续使用 `audio_service` 提供的 `MediaBrowserService`，并为服务声明稳定的酷狗兼容标签与媒体服务属性。播放中的歌曲继续通过 `MediaItem` 提供标题、歌手、专辑、时长和封面；补充酷狗车机常见的来源标识字段，避免接收端只能看到通用 Flutter 服务。

Android 原生层保留标准 `com.android.music.*` 广播和现有网易云、QQ、酷狗、酷我兼容广播。酷狗广播只在媒体元数据或播放状态真正变化时发送，字段名称保持现有车机兼容格式，避免歌词逐句更新触发误切歌。

应用通知渠道名称和用户可见应用名称保持现状，避免把产品显示名改成“酷狗音乐”。

## 验证

使用 Android debug 构建检查 Manifest 合并结果，确认媒体服务仍可导出并声明 `android.media.browse.MediaBrowserService`，且 Kotlin/Dart 静态分析通过。通过 `git diff --check` 检查配置文件格式。
