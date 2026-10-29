import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/cached_section_loader.dart';

class MemoryCache extends CacheService {
  Map<String, dynamic>? payload;
  Completer<void>? blockedWrite;
  @override
  Future<CacheResult<T>?> read<T>(
    String key, {
    required T Function(Map<String, dynamic>) decode,
    Duration ttl = const Duration(hours: 24),
  }) async => payload == null
      ? null
      : CacheResult(data: decode(payload!), isStale: true);
  @override
  Future<void> write(String key, Map<String, dynamic> payload) async {
    if (blockedWrite != null) await blockedWrite!.future;
    this.payload = payload;
  }
}

void main() {
  testWidgets('stalled section times out while successful data is persisted', (
    tester,
  ) async {
    final cache = MemoryCache();
    final slow = Completer<Object>();
    var finished = false;
    CachedSectionLoader(
      cache: cache,
      key: 'home',
      defaults: {},
      sources: {'daily': () async => 'ready', 'albums': () => slow.future},
    ).load().listen((_) {}, onDone: () => finished = true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 12));
    expect(finished, true);
    expect(cache.payload?['daily'], 'ready');
    slow.complete('late');
    await tester.pump();
    expect(cache.payload?.containsKey('albums'), false);
  });
  test(
    'invalid persisted section is discarded before merging network results',
    () async {
      final cache = MemoryCache()..payload = {'daily': null};
      final result = await CachedSectionLoader(
        cache: cache,
        key: 'home',
        defaults: {'daily': ''},
        validateCached: (json) {
          json['daily'] as String;
        },
        sources: {'daily': () async => 'fresh'},
      ).load().first;
      expect(result['daily'], 'fresh');
    },
  );
  test(
    'cold launch emits persisted content before any network result',
    () async {
      final cache = MemoryCache()..payload = {'daily': 'cached'};
      final network = Completer<Object>();
      final stream = CachedSectionLoader(
        cache: cache,
        key: 'home',
        defaults: {'daily': ''},
        sources: {'daily': () => network.future},
      ).load();
      expect(await stream.first, {'daily': 'cached'});
      network.complete('fresh');
    },
  );
  test(
    'fast section displays while another endpoint is stalled or fails',
    () async {
      final slow = Completer<Object>();
      final events = <Map<String, dynamic>>[];
      final done = Completer<void>();
      CachedSectionLoader(
        cache: MemoryCache(),
        key: 'home',
        defaults: {'daily': '', 'albums': []},
        sources: {'daily': () async => 'ready', 'albums': () => slow.future},
      ).load().listen(events.add, onDone: done.complete);
      await Future<void>.delayed(Duration.zero);
      expect(events.single['daily'], 'ready');
      expect(done.isCompleted, false);
      slow.completeError(StateError('offline'));
      await done.future;
      expect(events.last['daily'], 'ready');
    },
  );
  test(
    'disk write does not delay fresh content and failed section retains cache',
    () async {
      final cache = MemoryCache()
        ..payload = {
          'daily': 'old',
          'albums': ['old album'],
        }
        ..blockedWrite = Completer<void>();
      final events = <Map<String, dynamic>>[];
      final done = Completer<void>();
      CachedSectionLoader(
        cache: cache,
        key: 'home',
        defaults: {},
        sources: {
          'daily': () async => 'fresh',
          'albums': () async => throw StateError('offline'),
        },
      ).load().listen(events.add, onDone: done.complete);
      await Future<void>.delayed(Duration.zero);
      expect(events.last, {
        'daily': 'fresh',
        'albums': ['old album'],
      });
      cache.blockedWrite!.complete();
      await done.future;
    },
  );
  test('all endpoints failing without cache exposes retryable error', () async {
    final stream = CachedSectionLoader(
      cache: MemoryCache(),
      key: 'home',
      defaults: {},
      sources: {'daily': () async => throw StateError('offline')},
    ).load();
    await expectLater(stream, emitsError(isA<StateError>()));
  });
}
