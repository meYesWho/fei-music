import 'dart:async';

import 'cache_service.dart';

/// Restores disk content first, then publishes independent sections as they arrive.
/// A failed section keeps its cached value and never discards other sections.
class CachedSectionLoader {
  CachedSectionLoader({
    required this.cache,
    required this.key,
    required this.defaults,
    required this.sources,
    this.validateCached,
  });

  final void Function(Map<String, dynamic>)? validateCached;
  final CacheService cache;
  final String key;
  final Map<String, dynamic> defaults;
  final Map<String, Future<Object> Function()> sources;

  Stream<Map<String, dynamic>> load({bool restoreCache = true}) async* {
    var data = Map<String, dynamic>.of(defaults);
    var hasData = false;
    if (restoreCache) {
      try {
        final cached = await cache.read<Map<String, dynamic>>(
          key,
          decode: (json) => json,
        );
        if (cached != null) {
          validateCached?.call(cached.data);
          data.addAll(cached.data);
          hasData = true;
          yield Map<String, dynamic>.of(data);
        }
      } catch (_) {
        // Disk failure must still allow network content to appear.
      }
    }
    final results = StreamController<MapEntry<String, Object>>();
    var remaining = sources.length;
    Object? lastError;
    for (final source in sources.entries) {
      Future<Object>.sync(source.value)
          .timeout(const Duration(seconds: 12))
          .then(
            (value) {
              results.add(MapEntry(source.key, value));
            },
            onError: (Object error, StackTrace stack) {
              lastError = error;
            },
          )
          .whenComplete(() {
            if (--remaining == 0) unawaited(results.close());
          });
    }
    if (remaining == 0) unawaited(results.close());
    var updated = false;
    await for (final result in results.stream) {
      data[result.key] = result.value;
      hasData = true;
      updated = true;
      yield Map<String, dynamic>.of(data);
    }
    if (!hasData && lastError != null) throw lastError!;
    if (updated) {
      try {
        await cache.write(key, data);
      } catch (_) {
        // Already published content remains usable if persistence fails.
      }
    }
  }
}
