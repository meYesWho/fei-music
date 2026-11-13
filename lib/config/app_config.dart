import 'package:shared_preferences/shared_preferences.dart';

/// 下载文件的保存位置。
///
/// 只描述“往哪儿存”的用户意图，实际物理路径由 `DownloadService` 按平台解析。
enum DownloadLocation {
  /// 公共 Music 目录（系统媒体库、车机、其他播放器可直接识别）。
  music,

  /// 公共 Download 目录（旧版本默认位置）。
  download,

  /// 用户自行选择的目录。
  custom;

  static DownloadLocation fromStorage(String? value) {
    return switch (value) {
      'download' => DownloadLocation.download,
      'custom' => DownloadLocation.custom,
      _ => DownloadLocation.music,
    };
  }

  String get storageValue => name;

  String get title => switch (this) {
    DownloadLocation.music => '公共 Music 目录',
    DownloadLocation.download => '公共 Download 目录',
    DownloadLocation.custom => '自定义目录',
  };
}

class AppConfig {
  const AppConfig._();

  static const appName = '慧声飞扬';
  static const appVersion = '9.3.2';
  static const appVersionCode = '932';
  static const updatesEnabled = true;

  /// 快速更新直链（CDN/直链下载，比 GitHub Releases 更快）。
  /// 留空时更新弹窗不显示「快速更新」按钮；填入后自动出现。
  /// 注意：链接若带 expire_at 签名参数会过期，过期后点击将返回 403。
  static const fastUpdateUrl =
      'https://env-00jy726lv6ad.normal.cloudstatic.cn/'
      '慧声飞扬_v9.3.0_930_6c05aa6-dirty_1112-1534_kugouCompat_arm64_release.apk'
      '?expire_at=1794472957&er_sign=7f2436dd4316bab1e78301eb18ddbe57';

  static const releasesRepository = 'meYesWho/fei-music-releases';
  static const updateManifestUrl =
      'https://github.com/$releasesRepository/releases/latest/download/update.json';
  static const updateReleaseApiUrl =
      'https://api.github.com/repos/$releasesRepository/releases/latest';

  static const _defaultApiBaseUrl = 'https://music.api.hoilai.cn';
  static const _customBaseUrlKey = 'settings.custom_api_base_url';

  static const apiBaseUrl = String.fromEnvironment(
    'KA_MUSIC_API_BASE_URL',
    defaultValue: _defaultApiBaseUrl,
  );

  static const debugLyrics = bool.fromEnvironment(
    'KA_MUSIC_DEBUG_LYRICS',
    defaultValue: true,
  );

  // ===== 缓存与下载配置 =====
  /// 数据缓存目录名 / 下载目录名 / 播放缓存目录名
  static const cacheDirName = 'ka_music_cache';

  /// 下载子目录名。放置在各平台公共目录下（如 Android 的 Music/慧声飞扬）。
  static const downloadDirName = '慧声飞扬';

  /// 旧版本使用的下载子目录名，仅用于升级时把老文件迁移到新位置。
  static const legacyDownloadDirName = 'KA Music';

  static const playCacheDirName = 'ka_music_play_cache';

  /// 数据缓存 TTL（分级）
  static const homeCacheTtl = Duration(minutes: 30); // 首页推荐
  static const playlistDetailTtl = Duration(hours: 24); // 歌单/专辑详情
  static const userProfileTtl = Duration(hours: 24); // 用户信息+歌单列表

  /// 播放缓存大小上限（超过则按 LRU 清理），下载不设上限（用户主动管理）
  static const playCacheMaxBytes = 300 * 1024 * 1024; // 300MB

  /// 下载并发数
  static const maxConcurrentDownloads = 3;

  // ===== 下载位置 =====
  static const _downloadLocationKey = 'settings.download_location';
  static const _customDownloadPathKey = 'settings.download_custom_path';

  static DownloadLocation _downloadLocation = DownloadLocation.music;
  static String? _customDownloadPath;

  /// 用户选择的下载位置。
  static DownloadLocation get downloadLocation => _downloadLocation;

  /// 用户自定义的下载根目录（仅 [DownloadLocation.custom] 时生效）。
  static String? get customDownloadPath => _customDownloadPath;

  /// 从本地存储恢复下载位置设置。
  static Future<void> loadDownloadLocation() async {
    final prefs = await SharedPreferences.getInstance();
    _downloadLocation = DownloadLocation.fromStorage(
      prefs.getString(_downloadLocationKey),
    );
    final custom = prefs.getString(_customDownloadPathKey)?.trim();
    _customDownloadPath = (custom == null || custom.isEmpty) ? null : custom;
    // 自定义位置缺少路径时回落默认目录，避免解析出空路径。
    if (_downloadLocation == DownloadLocation.custom &&
        _customDownloadPath == null) {
      _downloadLocation = DownloadLocation.music;
    }
  }

  /// 保存下载位置设置。切换到 [DownloadLocation.custom] 前必须提供路径。
  static Future<void> saveDownloadLocation(
    DownloadLocation location, {
    String? customPath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = customPath?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      _customDownloadPath = trimmed;
      await prefs.setString(_customDownloadPathKey, trimmed);
    }
    _downloadLocation = location == DownloadLocation.custom &&
            _customDownloadPath == null
        ? DownloadLocation.music
        : location;
    await prefs.setString(_downloadLocationKey, _downloadLocation.storageValue);
  }

  /// User-configured API base URL override. When non-null, takes precedence
  /// over the compile-time `apiBaseUrl`.
  static String? _customBaseUrl;

  /// The effective API base URL (custom if set, otherwise the default).
  static String get effectiveBaseUrl => _customBaseUrl ?? apiBaseUrl;

  /// Whether the user has set a custom API base URL.
  static bool get hasCustomBaseUrl => _customBaseUrl != null;

  /// The custom API base URL, or null if using the default.
  static String? get customBaseUrl => _customBaseUrl;

  /// The default (built-in) API base URL.
  static String get defaultApiBaseUrl => apiBaseUrl;

  /// Load the custom API base URL from persistent storage.
  static Future<void> loadCustomBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_customBaseUrlKey);
    if (stored != null && stored.trim().isNotEmpty) {
      _customBaseUrl = stored.trim();
    }
  }

  /// Save a custom API base URL. Pass `null` or empty to reset to default.
  static Future<void> saveCustomBaseUrl(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = url?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed == apiBaseUrl) {
      _customBaseUrl = null;
      await prefs.remove(_customBaseUrlKey);
    } else {
      _customBaseUrl = trimmed;
      await prefs.setString(_customBaseUrlKey, trimmed);
    }
  }

  static Uri apiUri(String path, [Map<String, Object?> query = const {}]) {
    final base = Uri.parse(effectiveBaseUrl);
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    final normalizedBasePath = base.path.endsWith('/')
        ? base.path
        : '${base.path}/';

    return base.replace(
      path: '$normalizedBasePath$cleanPath',
      queryParameters: {
        for (final entry in query.entries)
          if (entry.value != null && entry.value.toString().isNotEmpty)
            entry.key: entry.value.toString(),
      },
    );
  }
}
