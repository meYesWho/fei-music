import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 缓存读取结果。
class CacheResult<T> {
  const CacheResult({required this.data, required this.isStale});

  final T data;

  /// 是否已超过 TTL（过期）。
  final bool isStale;
}

/// 统一数据缓存服务。
///
/// 缓存载体为 SharedPreferences + JSON（决策1）。每条缓存存储为：
/// `{ "savedAt": <毫秒时间戳>, "payload": <任意 JSON> }`
///
/// 核心方法 [swr] 封装 stale-while-revalidate 模式：先返回缓存立即显示，
/// 后台静默刷新，失败时降级到缓存。该模式推广自 AuthController 已有的
/// 「先缓存后刷新 + 失败降级」逻辑。
class CacheService {
  CacheService();

  static const _savedAtKey = 'savedAt';
  static const _payloadKey = 'payload';
  static const _accessedAtKey = 'accessedAt';
  static const maxBytes = 20 * 1024 * 1024;
  static const maxEntries = 400;
  static const retention = Duration(days: 30);
  static Future<void> _mutations = Future<void>.value();

  // Serialize mutations across service instances (including page-local ones).
  static Future<T> _mutate<T>(Future<T> Function() action) {
    final result = _mutations.then((_) => action());
    _mutations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  static bool _managed(String key) => key.startsWith('cache_');

  /// Retain stale data briefly for offline fallback, then evict least-used data.
  Future<void> maintain() => _mutate(() async {
    final prefs = await SharedPreferences.getInstance();
    await _prune(prefs);
  });

  static Future<void> _prune(SharedPreferences prefs) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entries = <({String key, int bytes, int accessedAt})>[];
    var bytes = 0;
    for (final key in prefs.getKeys().where(_managed).toList()) {
      final value = prefs.get(key);
      if (value is! String) {
        await prefs.remove(key);
        continue;
      }
      try {
        final json = jsonDecode(value);
        if (json is! Map ||
            json[_payloadKey] is! Map ||
            json[_savedAtKey] is! int) {
          await prefs.remove(key);
          continue;
        }
        final savedAt = json[_savedAtKey] as int;
        if (now - savedAt > retention.inMilliseconds || savedAt > now + 60000) {
          await prefs.remove(key);
          continue;
        }
        final accessed = json[_accessedAtKey];
        final size = utf8.encode(key).length + utf8.encode(value).length;
        entries.add((
          key: key,
          bytes: size,
          accessedAt: accessed is int ? accessed : savedAt,
        ));
        bytes += size;
      } catch (_) {
        await prefs.remove(key);
      }
    }
    if (bytes <= maxBytes && entries.length <= maxEntries) return;
    entries.sort((a, b) => a.accessedAt.compareTo(b.accessedAt));
    var count = entries.length;
    for (final entry in entries) {
      if (bytes <= maxBytes && count <= maxEntries) break;
      await prefs.remove(entry.key);
      bytes -= entry.bytes;
      count--;
    }
  }

  // ===== key 命名规范 =====
  // 首页（匿名可访问，登出不清理）：cache_home
  // 歌单详情：cache_playlist_{playlistId}
  // 专辑详情：cache_album_{albumId}
  // 歌手详情：cache_artist_{artistId}
  // 用户信息：cache_user_{userId}
  // 用户歌单列表：cache_user_playlists_{userId}

  /// 用户相关缓存 key 前缀，登出时按前缀清理。
  static const _userCachePrefixes = <String>[
    'cache_user_',
    'cache_playlist_',
    'cache_album_',
    'cache_artist_',
  ];

  /// 读取缓存。无缓存返回 null。
  Future<CacheResult<T>?> read<T>(
    String key, {
    required T Function(Map<String, dynamic> json) decode,
    Duration ttl = const Duration(hours: 24),
  }) async {
    return _mutate(() async {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.get(key);
      if (raw == null) return null;
      try {
        if (raw is! String) throw const FormatException('Invalid cache');
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic> ||
            decoded[_payloadKey] is! Map<String, dynamic> ||
            decoded[_savedAtKey] is! int) {
          throw const FormatException('Invalid cache entry');
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        final savedAt = decoded[_savedAtKey] as int;
        if (now - savedAt > retention.inMilliseconds || savedAt > now + 60000) {
          await prefs.remove(key);
          return null;
        }
        final data = decode(decoded[_payloadKey] as Map<String, dynamic>);
        final lastAccess = decoded[_accessedAtKey];
        // Avoid a disk write every time a widget reads the same cache entry.
        if (_managed(key) &&
            (lastAccess is! int || now - lastAccess >= 300000)) {
          decoded[_accessedAtKey] = now;
          await prefs.setString(key, jsonEncode(decoded));
        }
        return CacheResult<T>(
          data: data,
          isStale: now - savedAt > ttl.inMilliseconds,
        );
      } catch (_) {
        if (_managed(key)) await prefs.remove(key);
        return null;
      }
    });
  }

  /// Cache persistence is best-effort: oversized data still reaches the UI.
  Future<void> write(String key, Map<String, dynamic> payload) =>
      _mutate(() async {
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now().millisecondsSinceEpoch;
        final wrapper = jsonEncode({
          _savedAtKey: now,
          _accessedAtKey: now,
          _payloadKey: payload,
        });
        if (_managed(key) &&
            utf8.encode(wrapper).length + utf8.encode(key).length > maxBytes) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, wrapper);
        }
        await _prune(prefs);
      });

  Future<void> remove(String key) => _mutate(() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  });

  /// Sign-out removes user caches, while anonymous home data remains available.
  Future<void> clearUserCache(String? userId) => _mutate(() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().toList()) {
      if (_userCachePrefixes.any(key.startsWith) ||
          key.startsWith('cache_vip_')) {
        await prefs.remove(key);
      }
    }
  });

  /// Actual UTF-8 data size, using the same key scope as clearAllCache.
  Future<int> getCacheSize() => _mutate(() async {
    final prefs = await SharedPreferences.getInstance();
    var total = 0;
    for (final key in prefs.getKeys().where(_managed)) {
      final value = prefs.get(key);
      if (value is String)
        total += utf8.encode(key).length + utf8.encode(value).length;
    }
    return total;
  });

  Future<int> getCacheCount() => _mutate(() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getKeys().where(_managed).length;
  });

  /// Downloads, local music, credentials and preferences are not data cache.
  Future<void> clearAllCache() => _mutate(() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where(_managed).toList()) {
      await prefs.remove(key);
    }
  });

  /// stale-while-revalidate 封装。
  ///
  /// 流程：
  /// 1. 读取缓存 → 若命中，立即 [onData](cached)（首屏优先显示，无感）。
  /// 2. 后台执行 [fetch]：
  ///    - 成功 → [write] 缓存 → [onData](fresh)（静默刷新界面）。
  ///    - 失败 → 若缓存存在（哪怕过期）则保持不报错（降级）；
  ///      若完全无缓存则调用 [onError]。
  /// 3. [forceRefresh] = true（下拉刷新）时跳过第 1 步的立即返回，
  ///    优先走 fetch，失败再回退缓存。
  Future<void> swr<T>({
    required String key,
    required Duration ttl,
    required Future<T> Function() fetch,
    required T Function(Map<String, dynamic> json) decode,
    required Map<String, dynamic> Function(T data) encode,
    required void Function(T data) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    // 1. 先读缓存（非强制刷新时立即返回显示）
    CacheResult<T>? cached;
    if (!forceRefresh) {
      cached = await read<T>(key, decode: decode, ttl: ttl);
      if (cached != null) {
        onData(cached.data);
      }
    } else {
      // 强制刷新也先读缓存作为降级兜底，但不立即显示
      cached = await read<T>(key, decode: decode, ttl: ttl);
    }

    // 2. 后台静默刷新
    try {
      final fresh = await fetch();
      try {
        await write(key, encode(fresh));
      } catch (_) {
        // Storage pressure must not turn a successful request into a failure.
      }
      onData(fresh);
    } catch (error) {
      if (cached != null) {
        // 有缓存（哪怕过期）则降级，不报错
        if (forceRefresh) {
          // 强制刷新模式下前面没有立即显示，这里补显示缓存
          onData(cached.data);
        }
      } else {
        // 完全无缓存，回调错误
        onError?.call(error);
      }
    }
  }
}
