import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/music_models.dart';
import '../services/download_service.dart';
import '../services/music_api.dart';

/// 下载状态枚举。
enum DownloadStatus { notDownloaded, downloading, downloaded, failed }

/// 批量下载结果统计。
class BatchDownloadResult {
  const BatchDownloadResult({
    required this.enqueued,
    required this.skipped,
    required this.failed,
  });

  /// 成功加入下载队列的歌曲数。
  final int enqueued;

  /// 跳过的歌曲数（已下载或已在下载中）。
  final int skipped;

  /// 加入队列失败（无播放地址/网络错误）的歌曲数。
  final int failed;

  /// 已加入队列（含已下载与失败）的总处理数量。
  int get total => enqueued + skipped + failed;
}

/// 下载条目。
class DownloadEntry {
  const DownloadEntry({
    required this.song,
    required this.quality,
    required this.status,
    this.progress = 0,
    this.filePath,
    this.error,
    this.downloadedAt,
  });

  final Song song;
  final AudioQuality quality;
  final DownloadStatus status;
  final double progress;
  final String? filePath;
  final String? error;
  final DateTime? downloadedAt;

  DownloadEntry copyWith({
    DownloadStatus? status,
    double? progress,
    String? filePath,
    String? error,
    DateTime? downloadedAt,
  }) {
    return DownloadEntry(
      song: song,
      quality: quality,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      filePath: filePath ?? this.filePath,
      error: error,
      downloadedAt: downloadedAt ?? this.downloadedAt,
    );
  }
}

/// 播放缓存条目。
class PlayCacheEntry {
  const PlayCacheEntry({
    required this.cacheKey,
    required this.song,
    required this.quality,
    required this.filePath,
    required this.size,
    required this.cachedAt,
  });

  final String cacheKey;
  final Song song;
  final AudioQuality quality;
  final String filePath;
  final int size;
  final DateTime cachedAt;
}

/// 下载与播放缓存控制器。
///
/// 管理用户主动下载（持久目录）和播放缓存（临时目录）。
/// 下载状态通过 [DownloadStatus] + [entryFor] 查询，UI 用 AnimatedBuilder 监听。
class DownloadController extends ChangeNotifier {
  DownloadController(this._service, this._api);

  final DownloadService _service;
  final MusicApi _api;

  static const _downloadsIndexKey = 'ka_music_downloads_index';
  static const _playCacheIndexKey = 'ka_music_play_cache_index';
  static const _playCacheLimitKey = 'settings.play_cache_limit';

  final Map<String, DownloadEntry> _downloads = {}; // key = hash
  final Map<String, PlayCacheEntry> _playCache = {}; // key = hash_quality
  bool _initialized = false;

  int _playCacheLimit = 300 * 1024 * 1024; // 默认 300MB
  int get playCacheLimit => _playCacheLimit;

  Future<void> setPlayCacheLimit(int limitInBytes) async {
    _playCacheLimit = limitInBytes;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_playCacheLimitKey, limitInBytes);
    notifyListeners();
    await _prunePlayCache(excludePaths: const {});
  }

  /// 启动时加载索引并校验文件存在性。
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();
    _playCacheLimit = prefs.getInt(_playCacheLimitKey) ?? (300 * 1024 * 1024);
    await AppConfig.loadDownloadLocation();
    // 必须在读取索引之前迁移：索引里存的是绝对路径。
    await _migrateLegacyDownloads();
    await _loadDownloads();
    await _loadPlayCache();
    // 启动时 LRU 清理播放缓存
    await _prunePlayCache(excludePaths: const {});
  }

  /// 把旧版本下载目录（Download/KA Music、文档目录/KA Music）里的文件
  /// 迁移到当前下载目录，并同步修正索引中的绝对路径。
  ///
  /// 不做迁移的话，升级后索引里的老路径全部失效，已下载歌曲会「消失」。
  Future<void> _migrateLegacyDownloads() async {
    Directory target;
    List<Directory> legacyDirs;
    try {
      // 启动阶段不弹权限框：没授权时按“已生效的回退目录”迁移，
      // 保证 docs/KA Music 里的旧文件不会因升级而失联。
      target = await _service.resolveDownloadDir(requestPermission: false);
      legacyDirs = await _service.legacyDownloadDirs();
    } catch (error) {
      debugPrint('[KA Music] Legacy migration skipped: $error');
      return;
    }

    final mapping = <String, String>{};
    for (final legacy in legacyDirs) {
      if (legacy.path == target.path || !legacy.existsSync()) continue;
      try {
        final moved = await _service.migrateFiles(legacy, target);
        if (moved.isNotEmpty) mapping.addAll(moved);
      } catch (error) {
        debugPrint('[KA Music] Legacy migration failed: $error');
      }
    }
    if (mapping.isEmpty) return;

    await _rewriteIndexPaths(_downloadsIndexKey, mapping);
    debugPrint(
      '[KA Music] Migrated ${mapping.length} download(s) to ${target.path}',
    );
  }

  /// 按 旧路径 → 新路径 映射修正已持久化的索引，避免重新扫描。
  Future<void> _rewriteIndexPaths(
    String key,
    Map<String, String> mapping,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return;
      var changed = false;
      for (final item in list) {
        if (item is! Map) continue;
        final path = item['filePath'];
        if (path is String && mapping.containsKey(path)) {
          item['filePath'] = mapping[path];
          changed = true;
        }
      }
      if (changed) await prefs.setString(key, jsonEncode(list));
    } catch (error) {
      debugPrint('[KA Music] Rewrite index failed: $error');
    }
  }

  // ===== 下载位置 =====

  /// 用户当前选择的下载位置。
  DownloadLocation get downloadLocation => AppConfig.downloadLocation;

  /// 用户自定义目录（未设置时为 null）。
  String? get customDownloadPath => AppConfig.customDownloadPath;

  /// 当前实际生效的目录，以及是否因权限/不可写发生了回退。
  ///
  /// 只读取已授予的权限，不会在打开设置页时弹出授权框。
  Future<({String configuredPath, String effectivePath, bool isFallback})>
  downloadDirectoryStatus() async {
    final configured = await _service.configuredDownloadPath() ?? '';
    final effective =
        (await _service.resolveDownloadDir(requestPermission: false)).path;
    return (
      configuredPath: configured,
      effectivePath: effective,
      isFallback: configured.isNotEmpty && configured != effective,
    );
  }

  /// 切换下载位置。
  ///
  /// [moveFiles] 为 true 时把已有下载移动到新目录并更新索引；
  /// 为 false 时仅切换新下载的位置，旧文件留在原处且仍可播放。
  Future<({String targetPath, int movedCount, DownloadLocation applied})>
  setDownloadLocation(
    DownloadLocation location, {
    String? customPath,
    bool moveFiles = true,
  }) async {
    final before = await _service.downloadDir();
    await AppConfig.saveDownloadLocation(location, customPath: customPath);
    final after = await _service.downloadDir();

    var moved = 0;
    if (moveFiles && before.path != after.path) {
      final mapping = await _service.migrateFiles(before, after);
      moved = mapping.length;
      if (mapping.isNotEmpty) {
        for (final entry in _downloads.entries.toList()) {
          final newPath = mapping[entry.value.filePath];
          if (newPath != null) {
            _downloads[entry.key] = entry.value.copyWith(filePath: newPath);
          }
        }
        await _persistDownloads();
      }
    }
    notifyListeners();
    return (
      targetPath: after.path,
      movedCount: moved,
      applied: AppConfig.downloadLocation,
    );
  }

  // Older versions could index several tracks/qualities against one filename.
  // Its actual identity is unknowable; leave the file on disk but drop aliases.
  Set<String> _sharedIndexPaths(List<dynamic> list) {
    final seen = <String>{};
    final shared = <String>{};
    for (final item in list.whereType<Map<String, dynamic>>()) {
      final path = item['filePath'] as String?;
      if (path != null && !seen.add(path)) shared.add(path);
    }
    return shared;
  }

  Future<void> _loadDownloads() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_downloadsIndexKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return;
      final sharedPaths = _sharedIndexPaths(list);
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final song = Song.fromCache(
          (item['song'] as Map).cast<String, dynamic>(),
        );
        final quality = AudioQuality.fromApiValue(item['quality'] as String?);
        final filePath = item['filePath'] as String?;
        if (filePath == null || sharedPaths.contains(filePath)) continue;
        // 校验文件存在性
        if (!await _service.fileSize(filePath).then((s) => s > 0)) continue;
        final downloadedAtStr = item['downloadedAt'] as String?;
        _downloads[song.hash] = DownloadEntry(
          song: song,
          quality: quality,
          status: DownloadStatus.downloaded,
          filePath: filePath,
          downloadedAt: downloadedAtStr != null
              ? DateTime.tryParse(downloadedAtStr)
              : null,
        );
      }
    } catch (_) {}
  }

  Future<void> _loadPlayCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playCacheIndexKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return;
      final sharedPaths = _sharedIndexPaths(list);
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final filePath = item['filePath'] as String?;
        if (filePath == null || sharedPaths.contains(filePath)) continue;
        // 校验文件存在性
        final size = await _service.fileSize(filePath);
        if (size == 0) continue;
        final song = Song.fromCache(
          (item['song'] as Map).cast<String, dynamic>(),
        );
        final quality = AudioQuality.fromApiValue(item['quality'] as String?);
        final cacheKey = _service.cacheKeyFor(song, quality);
        final cachedAtStr = item['cachedAt'] as String?;
        _playCache[cacheKey] = PlayCacheEntry(
          cacheKey: cacheKey,
          song: song,
          quality: quality,
          filePath: filePath,
          size: size,
          cachedAt: cachedAtStr != null
              ? DateTime.tryParse(cachedAtStr) ?? DateTime.now()
              : DateTime.now(),
        );
      }
    } catch (_) {}
  }

  Future<void> _persistDownloads() async {
    final prefs = await SharedPreferences.getInstance();
    final list = _downloads.values
        .where((e) => e.status == DownloadStatus.downloaded)
        .map((e) => {
              'song': e.song.toCache(),
              'quality': e.quality.apiValue,
              'filePath': e.filePath,
              'downloadedAt': e.downloadedAt?.toIso8601String(),
            })
        .toList();
    await prefs.setString(_downloadsIndexKey, jsonEncode(list));
  }

  Future<void> _persistPlayCache() async {
    final prefs = await SharedPreferences.getInstance();
    final list = _playCache.values
        .map((e) => {
              'cacheKey': e.cacheKey,
              'song': e.song.toCache(),
              'quality': e.quality.apiValue,
              'filePath': e.filePath,
              'size': e.size,
              'cachedAt': e.cachedAt.toIso8601String(),
            })
        .toList();
    await prefs.setString(_playCacheIndexKey, jsonEncode(list));
  }

  // ===== 查询 =====

  /// 返回本地文件路径：优先已下载 > 播放缓存（按当前音质）。无则 null。
  String? localPathFor(Song song, AudioQuality quality) {
    final key = _service.cacheKeyFor(song, quality);
    // 优先已下载（同音质）
    final download = _downloads[song.hash];
    if (download?.status == DownloadStatus.downloaded &&
        download?.filePath != null &&
        _service.cacheKeyFor(download!.song, download.quality) == key) {
      return download.filePath;
    }
    // 其次播放缓存
    final cache = _playCache[key];
    if (cache != null) {
      return cache.filePath;
    }
    return null;
  }

  bool isDownloaded(Song song) =>
      _downloads[song.hash]?.status == DownloadStatus.downloaded;

  DownloadEntry? entryFor(Song song) => _downloads[song.hash];

  List<Song> get downloadedSongs => _downloads.values
      .where((e) => e.status == DownloadStatus.downloaded)
      .map((e) => e.song)
      .toList();

  List<DownloadEntry> get downloadEntries =>
      _downloads.values.toList();

  List<PlayCacheEntry> get playCacheEntries => _playCache.values.toList();

  /// 获取下载目录大小（字节）。
  Future<int> getDownloadDirSize() => _service.getDownloadDirSize();

  /// 获取播放缓存目录大小（字节）。
  Future<int> getPlayCacheDirSize() => _service.getPlayCacheDirSize();

  // ===== 下载操作 =====

  /// 用户主动下载歌曲。
  Future<void> download(Song song, AudioQuality quality) async {
    final hash = song.hash;
    final existing = _downloads[hash];
    if (existing?.status == DownloadStatus.downloading) return;
    if (existing?.status == DownloadStatus.downloaded) return;

    _downloads[hash] = DownloadEntry(
      song: song,
      quality: quality,
      status: DownloadStatus.downloading,
      progress: 0,
    );
    notifyListeners();

    try {
      final playUrl = await _api.songUrl(song, quality: quality);
      if (playUrl.url.isEmpty) {
        throw Exception('这首歌暂时没有可播放地址');
      }
      await _transfer(song, quality, playUrl.url);
    } catch (error) {
      _downloads[hash] = DownloadEntry(
        song: song,
        quality: quality,
        status: DownloadStatus.failed,
        error: error.toString(),
      );
      notifyListeners();
    }
  }

  /// 批量下载：把一组歌曲一次性加入现有下载队列。
  ///
  /// - 已下载、正在下载的歌曲自动跳过；
  /// - 播放地址解析失败或无地址的歌曲进入失败列表，可单独重试；
  /// - 地址解析采用有限并发（4 路），避免一次性发起大量请求；
  /// - 文件传输复用 [DownloadService] 的并发队列（上限
  ///   [AppConfig.maxConcurrentDownloads]），支持进度与断点续传。
  Future<BatchDownloadResult> enqueueBatch(
    List<Song> songs,
    AudioQuality quality,
  ) async {
    const urlConcurrency = 4;
    var enqueued = 0;
    var skipped = 0;
    var failed = 0;
    var cursor = 0;

    Future<void> worker() async {
      while (cursor < songs.length) {
        final song = songs[cursor++];
        final hash = song.hash;
        final existing = _downloads[hash];
        if (existing?.status == DownloadStatus.downloading ||
            existing?.status == DownloadStatus.downloaded) {
          skipped++;
          continue;
        }

        _downloads[hash] = DownloadEntry(
          song: song,
          quality: quality,
          status: DownloadStatus.downloading,
          progress: 0,
        );
        notifyListeners();

        try {
          final playUrl = await _api.songUrl(song, quality: quality);
          if (playUrl.url.isEmpty) {
            _downloads[hash] = DownloadEntry(
              song: song,
              quality: quality,
              status: DownloadStatus.failed,
              error: '这首歌暂时没有可播放地址',
            );
            notifyListeners();
            failed++;
            continue;
          }
          enqueued++;
          unawaited(_transfer(song, quality, playUrl.url));
        } catch (error) {
          _downloads[hash] = DownloadEntry(
            song: song,
            quality: quality,
            status: DownloadStatus.failed,
            error: error.toString(),
          );
          notifyListeners();
          failed++;
        }
      }
    }

    final workerCount = songs.length < urlConcurrency
        ? songs.length
        : urlConcurrency;
    await Future.wait(
      [for (var i = 0; i < workerCount; i++) worker()],
    );
    return BatchDownloadResult(
      enqueued: enqueued,
      skipped: skipped,
      failed: failed,
    );
  }

  /// 文件传输（播放地址已解析）。成功后写入已下载索引，失败进入失败列表。
  Future<void> _transfer(Song song, AudioQuality quality, String url) async {
    final hash = song.hash;
    try {
      final path = await _service.download(
        song: song,
        quality: quality,
        url: url,
        onProgress: (received, total) {
          final progress = total > 0 ? received / total : 0.0;
          final entry = _downloads[hash];
          if (entry?.status == DownloadStatus.downloading) {
            _downloads[hash] = entry!.copyWith(progress: progress);
            notifyListeners();
          }
        },
      );
      _downloads[hash] = DownloadEntry(
        song: song,
        quality: quality,
        status: DownloadStatus.downloaded,
        progress: 1,
        filePath: path,
        downloadedAt: DateTime.now(),
      );
      notifyListeners();
      await _persistDownloads();
    } catch (error) {
      _downloads[hash] = DownloadEntry(
        song: song,
        quality: quality,
        status: DownloadStatus.failed,
        error: error.toString(),
      );
      notifyListeners();
    }
  }

  /// 移除一条失败记录（从失败列表清除）。
  void removeFailed(Song song) {
    final entry = _downloads[song.hash];
    if (entry?.status != DownloadStatus.failed) return;
    _downloads.remove(song.hash);
    notifyListeners();
  }

  /// 取消下载。
  Future<void> cancelDownload(Song song) async {
    final hash = song.hash;
    final entry = _downloads[hash];
    if (entry?.status != DownloadStatus.downloading) return;
    final key = _service.cacheKeyFor(song, entry!.quality);
    await _service.cancel(key);
    _downloads.remove(hash);
    notifyListeners();
  }

  /// 删除单个已下载歌曲。
  Future<void> deleteDownload(Song song) async {
    final hash = song.hash;
    final entry = _downloads[hash];
    if (entry?.filePath != null) {
      await _service.deleteFile(entry!.filePath!);
    }
    _downloads.remove(hash);
    notifyListeners();
    await _persistDownloads();
  }

  /// 清空所有已下载歌曲。
  Future<void> clearAllDownloads() async {
    for (final entry in _downloads.values) {
      if (entry.filePath != null) {
        await _service.deleteFile(entry.filePath!);
      }
    }
    _downloads.clear();
    notifyListeners();
    await _persistDownloads();
  }

  // ===== 播放缓存 =====

  String? _activePlayCacheKey;

  /// 取消当前正在进行的后台播放缓存传输（切歌时调用，避免快速切歌浪费流量）。
  Future<void> cancelActivePlayCache() async {
    final activeKey = _activePlayCacheKey;
    if (activeKey == null) return;
    _activePlayCacheKey = null;
    final isManualDownload = _downloads.values.any(
      (entry) =>
          entry.status == DownloadStatus.downloading &&
          _service.cacheKeyFor(entry.song, entry.quality) == activeKey,
    );
    if (!isManualDownload) {
      await _service.cancel(activeKey);
    }
  }

  /// 后台缓存当前播放歌曲（稳定播放后调用）。url 来自 songUrl 结果。
  Future<void> cacheForPlayback(
    Song song,
    AudioQuality quality,
    String url,
  ) async {
    if (_playCacheLimit <= 0) return;
    final key = _service.cacheKeyFor(song, quality);
    // 已有缓存或已下载/正在下载则跳过
    if (_playCache[key] != null) return;
    final downloadStatus = _downloads[song.hash]?.status;
    if (downloadStatus == DownloadStatus.downloading ||
        downloadStatus == DownloadStatus.downloaded) {
      return;
    }

    if (_activePlayCacheKey != null && _activePlayCacheKey != key) {
      await cancelActivePlayCache();
    }
    _activePlayCacheKey = key;

    try {
      final path = await _service.cacheForPlayback(
        song: song,
        quality: quality,
        url: url,
      );
      final size = await _service.fileSize(path);
      if (size <= 0) return;
      _playCache[key] = PlayCacheEntry(
        cacheKey: key,
        song: song,
        quality: quality,
        filePath: path,
        size: size,
        cachedAt: DateTime.now(),
      );
      notifyListeners();
      await _persistPlayCache();
      // LRU 清理
      await _prunePlayCache(excludePaths: {path});
    } catch (_) {
      // 播放缓存失败静默忽略
    } finally {
      if (_activePlayCacheKey == key) {
        _activePlayCacheKey = null;
      }
    }
  }

  /// 清空所有播放缓存。
  Future<void> clearPlayCache() async {
    await _service.clearPlayCacheDir();
    _playCache.clear();
    notifyListeners();
    await _persistPlayCache();
  }

  /// 删除单首播放缓存。
  Future<void> deletePlayCache(Song song, AudioQuality quality) async {
    final key = _service.cacheKeyFor(song, quality);
    final entry = _playCache[key];
    if (entry != null) {
      await _service.deleteFile(entry.filePath);
      _playCache.remove(key);
      notifyListeners();
      await _persistPlayCache();
    }
  }

  Future<void> _prunePlayCache({Set<String> excludePaths = const {}}) async {
    final entries = _playCache.values
        .map((e) => (
              cacheKey: e.cacheKey,
              filePath: e.filePath,
              cachedAt: e.cachedAt,
            ))
        .toList()
      ..sort((a, b) => a.cachedAt.compareTo(b.cachedAt));

    await _service.prunePlayCache(
      entries,
      maxBytes: _playCacheLimit,
      excludePaths: excludePaths,
    );

    // 清理后校验索引，移除已删除的条目
    final toRemove = <String>[];
    for (final entry in _playCache.values) {
      final size = await _service.fileSize(entry.filePath);
      if (size == 0 && !excludePaths.contains(entry.filePath)) {
        toRemove.add(entry.cacheKey);
      }
    }
    if (toRemove.isNotEmpty) {
      for (final key in toRemove) {
        _playCache.remove(key);
      }
      notifyListeners();
      await _persistPlayCache();
    }
  }
}
