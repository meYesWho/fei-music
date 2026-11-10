import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/app_config.dart';
import '../models/music_models.dart';

/// 下载任务类型。
enum DownloadTaskKind { download, playCache }

/// 内部待执行任务。
class _PendingTask {
  _PendingTask({
    required this.kind,
    required this.song,
    required this.quality,
    required this.url,
    required this.completer,
    this.onProgress,
  });

  final DownloadTaskKind kind;
  final Song song;
  final AudioQuality quality;
  final String url;
  final Completer<String> completer;
  final void Function(int received, int total)? onProgress;
}

/// 歌曲下载服务（IO 层 + dio 下载 + 并发管理）。
///
/// 下载到持久目录（用户主动下载），播放缓存到临时目录（系统可清理）。
/// 两者共享并发上限，用户主动下载优先。
class DownloadService {
  DownloadService();

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(minutes: 10),
  ));
  final Map<String, CancelToken> _cancelTokens = {};
  final int _maxConcurrent = AppConfig.maxConcurrentDownloads;
  int _running = 0;
  final List<_PendingTask> _queue = [];
  final Map<String, _PendingTask> _pendingTasks = {};

  /// 持久下载目录。
  ///
  /// Android 优先使用系统公共下载目录（/storage/emulated/0/Download/KA Music），
  /// 需要存储权限；其他平台或获取失败时回退到应用文档目录。
  Future<Directory> downloadDir() async {
    if (Platform.isAndroid) {
      try {
        // Android 11+ 需要 MANAGE_EXTERNAL_STORAGE 权限才能写入公共目录
        // Android 10 及以下需要 WRITE_EXTERNAL_STORAGE
        final hasPermission = await _requestStoragePermission();
        if (hasPermission) {
          final dir = Directory('/storage/emulated/0/Download/${AppConfig.downloadDirName}');
          if (!dir.existsSync()) {
            await dir.create(recursive: true);
          }
          return dir;
        }
      } catch (e) {
        debugPrint('[KA Music] Failed to access public Download dir: $e');
      }
    }
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/${AppConfig.downloadDirName}');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 请求存储写入权限。
  Future<bool> _requestStoragePermission() async {
    if (Platform.isAndroid) {
      // Android 11+ (API 30+): 需要 MANAGE_EXTERNAL_STORAGE
      if (await Permission.manageExternalStorage.isGranted) {
        return true;
      }
      // 先尝试请求普通写入权限（Android 10 及以下）
      if (await Permission.storage.isGranted) {
        return true;
      }
      // 请求 manageExternalStorage（Android 11+）
      final status = await Permission.manageExternalStorage.request();
      if (status.isGranted) return true;
      // 回退请求普通存储权限
      final storageStatus = await Permission.storage.request();
      return storageStatus.isGranted;
    }
    return true;
  }

  /// 临时播放缓存目录。
  Future<Directory> playCacheDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/${AppConfig.playCacheDirName}');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 保留可读名称，并以歌曲身份及音质隔离文件，避免同名歌曲覆盖。
  String fileNameFor(Song song, AudioQuality quality) {
    final ext = quality == AudioQuality.lossless ? 'flac' : 'mp3';
    final safeArtist = _sanitizeFileName(song.artist);
    final safeTitle = _sanitizeFileName(song.title);
    final name = (safeArtist.isNotEmpty && safeTitle.isNotEmpty)
        ? '$safeArtist-$safeTitle'
        : song.hash.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final identity = sha256.convert(utf8.encode(song.hash)).toString();
    final prefix = String.fromCharCodes(name.runes.take(40));
    return '$prefix-$identity-${quality.apiValue}.$ext';
  }

  /// 移除文件名中不合法的字符。
  String _sanitizeFileName(String name) {
    // 替换文件系统不允许的字符：\ / : * ? " < > |
    return name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceFirst(RegExp(r'^_+'), '')
        .replaceFirst(RegExp(r'_+$'), '')
        .trim();
  }

  /// 缓存 key：{hash}_{quality.apiValue}
  String cacheKeyFor(Song song, AudioQuality quality) {
    final safeHash = RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(song.hash)
        ? song.hash
        : 'hash.${sha256.convert(utf8.encode(song.hash))}';
    return '${safeHash}_${quality.apiValue}';
  }

  /// 下载到持久目录（用户下载）。支持断点续传。
  ///
  /// [onProgress] 回调 (received, total)。返回最终文件路径。
  Future<String> download({
    required Song song,
    required AudioQuality quality,
    required String url,
    required void Function(int received, int total) onProgress,
  }) async {
    final completer = Completer<String>();
    final task = _PendingTask(
      kind: DownloadTaskKind.download,
      song: song,
      quality: quality,
      url: url,
      completer: completer,
      onProgress: onProgress,
    );
    _enqueue(task);
    return completer.future;
  }

  /// 下载到临时缓存目录（播放缓存）。无进度上报（静默）。
  Future<String> cacheForPlayback({
    required Song song,
    required AudioQuality quality,
    required String url,
  }) async {
    final completer = Completer<String>();
    final task = _PendingTask(
      kind: DownloadTaskKind.playCache,
      song: song,
      quality: quality,
      url: url,
      completer: completer,
    );
    _enqueue(task);
    return completer.future;
  }

  String _taskIdentity(_PendingTask task) =>
      '${task.kind.name}:${cacheKeyFor(task.song, task.quality)}';

  void _enqueue(_PendingTask task) {
    final identity = _taskIdentity(task);
    final existing = _pendingTasks[identity];
    if (existing != null) {
      existing.completer.future.then<void>(task.completer.complete,
        onError: (Object error, StackTrace stack) {
          task.completer.completeError(error, stack);
        });
      return;
    }
    _pendingTasks[identity] = task;
    // 用户下载优先：插入队列头部之后（在其它下载任务之后、播放缓存之前）
    if (task.kind == DownloadTaskKind.download) {
      // 插入到第一个 playCache 任务之前
      final firstPlayCache = _queue
          .indexWhere((t) => t.kind == DownloadTaskKind.playCache);
      if (firstPlayCache >= 0) {
        _queue.insert(firstPlayCache, task);
      } else {
        _queue.add(task);
      }
    } else {
      _queue.add(task);
    }
    _processQueue();
  }

  Future<void> _processQueue() async {
    if (_running >= _maxConcurrent) return;
    if (_queue.isEmpty) return;

    final task = _queue.removeAt(0);
    _running++;

    try {
      final path = await _executeTask(task);
      task.completer.complete(path);
    } catch (error) {
      task.completer.completeError(error);
    } finally {
      _pendingTasks.remove(_taskIdentity(task));
      _running--;
      _processQueue();
    }
  }

  Future<String> _executeTask(_PendingTask task) async {
    final key = cacheKeyFor(task.song, task.quality);
    final fileName = fileNameFor(task.song, task.quality);
    final dir = task.kind == DownloadTaskKind.download
        ? await downloadDir()
        : await playCacheDir();
    final targetPath = '${dir.path}/$fileName';
    final partPath = '$targetPath.part';
    final cancelToken = CancelToken();
    _cancelTokens[key] = cancelToken;

    try {
      // 断点续传：检查已有 .part 文件大小
      int startOffset = 0;
      final partFile = File(partPath);
      if (partFile.existsSync()) {
        startOffset = await partFile.length();
      }

      await _receiveAudio(task, partFile, startOffset, cancelToken);
      if (cancelToken.isCancelled) throw cancelToken.cancelError!;
      await partFile.rename(targetPath);

      return targetPath;
    } finally {
      _cancelTokens.remove(key);
    }
  }

  /// Validate response metadata before opening a partial file. A resumed body is
  /// staged separately so bad ranges and failed responses cannot damage it.
  Future<void> _receiveAudio(
    _PendingTask task,
    File partFile,
    int startOffset,
    CancelToken cancelToken,
  ) async {
    var response = await _dio.get<ResponseBody>(
      task.url,
      options: Options(
        responseType: ResponseType.stream,
        headers: {
          HttpHeaders.acceptEncodingHeader: 'identity',
          if (startOffset > 0) HttpHeaders.rangeHeader: 'bytes=$startOffset-',
        },
        validateStatus: (status) => status == 200 || status == 206 || status == 416,
      ),
      cancelToken: cancelToken,
    );
    // A stale or oversized partial must not be published on a 416. Retry once
    // without Range and require a fresh, complete response.
    if (response.statusCode == 416 && startOffset > 0) {
      await response.data!.stream.listen(null).cancel();
      response = await _dio.get<ResponseBody>(
        task.url,
        options: Options(
          responseType: ResponseType.stream,
          headers: {HttpHeaders.acceptEncodingHeader: 'identity'},
          validateStatus: (status) => status == 200,
        ),
        cancelToken: cancelToken,
      );
    }

    var append = false;
    var expectedLength = int.tryParse(
      response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
    );
    var total = expectedLength ?? -1;
    if (response.statusCode == 206) {
      final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(
        response.headers.value(HttpHeaders.contentRangeHeader) ?? '',
      );
      final start = match == null ? null : int.parse(match[1]!);
      final end = match == null ? null : int.parse(match[2]!);
      final length = match == null ? null : int.parse(match[3]!);
      if (start != startOffset || end == null || length == null ||
          end < start! || end != length - 1 ||
          (expectedLength != null && expectedLength != end - start + 1) ||
          response.headers.value(HttpHeaders.contentEncodingHeader) != null) {
        await response.data!.stream.listen(null).cancel();
        throw const FormatException('Invalid audio Content-Range');
      }
      append = startOffset > 0;
      expectedLength = end - start + 1;
      total = length;
    } else if (response.statusCode != 200) {
      await response.data!.stream.listen(null).cancel();
      throw const FormatException('Incomplete audio response');
    }

    // For fresh responses keep received bytes resumable. For existing partials
    // keep the old bytes until the entire response has been validated.
    final staged = startOffset > 0;
    final receivingFile = staged ? File('${partFile.path}.response') : partFile;
    final sink = receivingFile.openWrite();
    var received = 0;
    try {
      await sink.addStream(response.data!.stream.map((chunk) {
        if (cancelToken.isCancelled) throw cancelToken.cancelError!;
        received += chunk.length;
        task.onProgress?.call((append ? startOffset : 0) + received, total);
        return chunk;
      }));
      await sink.close();
      if (cancelToken.isCancelled) throw cancelToken.cancelError!;
      if (received == 0 || (expectedLength != null && received != expectedLength)) {
        throw const FormatException('Incomplete audio body');
      }
      if (staged) {
        if (append) {
          final output = partFile.openWrite(mode: FileMode.append);
          try {
            await output.addStream(receivingFile.openRead());
          } finally {
            await output.close();
          }
        } else {
          await receivingFile.rename(partFile.path);
        }
      }
    } finally {
      await sink.close();
      if (staged && await receivingFile.exists()) {
        await receivingFile.delete();
      }
    }
  }

  /// 取消下载/缓存任务。
  Future<void> cancel(String cacheKey) async {
    final token = _cancelTokens[cacheKey];
    if (token != null && !token.isCancelled) {
      token.cancel();
    }
  }

  /// 删除文件（若存在）。
  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  /// 获取文件大小（字节），不存在返回 0。
  Future<int> fileSize(String path) async {
    final file = File(path);
    if (file.existsSync()) {
      return await file.length();
    }
    return 0;
  }

  /// 获取下载目录的总大小（字节）。
  Future<int> getDownloadDirSize() async {
    try {
      final dir = await downloadDir();
      if (!dir.existsSync()) return 0;
      var total = 0;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is File) {
          total += entity.lengthSync();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  /// 获取播放缓存目录的总大小（字节）。
  Future<int> getPlayCacheDirSize() async {
    try {
      final dir = await playCacheDir();
      if (!dir.existsSync()) return 0;
      var total = 0;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is File) {
          total += entity.lengthSync();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  /// 清空整个播放缓存目录。
  Future<void> clearPlayCacheDir() async {
    final dir = await playCacheDir();
    if (dir.existsSync()) {
      await for (final entity in dir.list()) {
        if (entity is File) {
          await entity.delete();
        }
      }
    }
  }

  /// LRU 清理播放缓存至 [maxBytes]（默认 [AppConfig.playCacheMaxBytes]）以下。
  ///
  /// [entries] 为当前缓存索引（按 cachedAt 升序排列）。
  /// [excludePaths] 中的文件跳过清理（如正在播放的文件）。
  Future<void> prunePlayCache(
    List<({String cacheKey, String filePath, DateTime cachedAt})> entries, {
    int? maxBytes,
    Set<String> excludePaths = const {},
  }) async {
    int totalSize = 0;
    final fileSizes = <String, int>{};
    for (final entry in entries) {
      final size = await fileSize(entry.filePath);
      fileSizes[entry.filePath] = size;
      totalSize += size;
    }

    final limit = maxBytes ?? AppConfig.playCacheMaxBytes;
    if (limit < 0) return; // 小于 0 代表无限制
    if (totalSize <= limit) return;

    // 按 cachedAt 升序删除最旧条目
    final sorted = List.of(entries)
      ..sort((a, b) => a.cachedAt.compareTo(b.cachedAt));

    for (final entry in sorted) {
      if (totalSize <= limit) break;
      if (excludePaths.contains(entry.filePath)) continue;
      final size = fileSizes[entry.filePath] ?? 0;
      await deleteFile(entry.filePath);
      totalSize -= size;
    }
  }

  /// 关闭 Dio（应用退出时调用）。
  void dispose() {
    _dio.close();
  }
}
