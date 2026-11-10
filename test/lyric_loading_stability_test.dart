import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kgka_music_hl/ui/widgets/car_panel_lyrics.dart';
import 'package:kgka_music_hl/ui/widgets/blurred_lyric_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';

const song = Song(id: 'a', hash: 'a', title: '歌曲A', artist: '歌手');
const other = Song(id: 'b', hash: 'b', title: '歌曲B', artist: '歌手');
const good = [LyricLine(time: Duration.zero, text: '正确歌词')];

class ControlledApi extends MusicApi {
  ControlledApi() : super(ApiClient());
  final requests = <Completer<List<LyricLine>>>[];
  @override
  Future<List<LyricLine>> lyrics(Song song) {
    final request = Completer<List<LyricLine>>();
    requests.add(request);
    return request.future;
  }
}

class ErrorPlayer extends AudioPlayer {
  final errors = StreamController<PlayerException>.broadcast(sync: true);
  @override
  Stream<PlayerException> get errorStream => errors.stream;
  @override
  Future<void> dispose() async {
    await errors.close();
    await super.dispose();
  }
}

class InterruptedSourceHandler extends MusicAudioHandler {
  @override
  final ErrorPlayer audioPlayer = ErrorPlayer();
  @override
  Future<void> pause() async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> loadSong({
    required Song song,
    required String url,
    required List<Song> queueSongs,
    required int queueIndex,
  }) async {
    audioPlayer.errors.add(
      PlayerException(10000000, 'Connection aborted', null),
    );
    await Future<void>.delayed(Duration.zero);
  }
}

class FailedSourceHandler extends MusicAudioHandler {
  @override
  Future<void> pause() async {}
  @override
  Future<void> loadSong({
    required Song song,
    required String url,
    required List<Song> queueSongs,
    required int queueIndex,
  }) async {
    throw StateError('Unrecognized upstream audio stream');
  }
}

class SourceApi extends ControlledApi {
  @override
  Future<PlayUrl> songUrl(
    Song song, {
    AudioQuality quality = AudioQuality.standard,
    bool hashOnly = false,
  }) async => PlayUrl(url: 'https://example.invalid/audio', hash: song.hash);
}

class FallbackClient extends ApiClient {
  FallbackClient({this.failHash = false, this.failKrc = false});
  final bool failHash;
  final bool failKrc;
  @override
  Future<dynamic> get(
    String path, [
    Map<String, Object?> query = const {},
  ]) async {
    if (path == '/search/lyric') {
      if (failHash && query.containsKey('hash')) {
        throw ApiException('hash unavailable');
      }
      return {
        'candidates': [
          {'id': '1', 'accesskey': 'key'},
        ],
      };
    }
    if (path == '/lyric') {
      if (failKrc && query['fmt'] == 'krc') {
        throw ApiException('krc unavailable');
      }
      return {'decodedContent': '[00:01.00]正确歌词'};
    }
    throw StateError('Unexpected request: $path');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('hash lookup failure still tries keyword lyrics', () async {
    final result = await MusicApi(FallbackClient(failHash: true)).lyrics(song);
    expect(result.map((line) => line.text), contains('正确歌词'));
  });
  test('KRC failure still tries LRC lyrics', () async {
    final result = await MusicApi(FallbackClient(failKrc: true)).lyrics(song);
    expect(result.map((line) => line.text), contains('正确歌词'));
  });

  Future<(PlayerController, ControlledApi)> setup() async {
    final api = ControlledApi();
    final player = PlayerController(api, MusicAudioHandler());
    await player.settingsRestored;
    player.currentSong = song;
    addTearDown(player.dispose);
    return (player, api);
  }

  test('empty refresh preserves cached lyrics and cache contents', () async {
    final (player, api) = await setup();
    final cache = CacheService();
    player.cacheService = cache;
    await cache.write('cache_lyric_a', {
      'lines': good.map((l) => l.toCache()).toList(),
    });
    final pending = player.loadLyrics(song);
    while (api.requests.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(player.lyrics.single.text, '正确歌词');
    api.requests.single.complete([]);
    await pending;
    expect(player.lyrics.single.text, '正确歌词');
    final cached = await cache.read(
      'cache_lyric_a',
      decode: (json) => json['lines'] as List,
    );
    expect(cached!.data, isNotEmpty);
  });

  test('returning A after B rejects the first A late result', () async {
    final (player, api) = await setup();
    final first = player.loadLyrics(song);
    player.currentSong = other;
    final second = player.loadLyrics(other);
    player.currentSong = song;
    final third = player.loadLyrics(song);
    api.requests[2].complete(good);
    await third;
    api.requests[1].complete([
      const LyricLine(time: Duration.zero, text: 'B歌词'),
    ]);
    await second;
    api.requests[0].complete([
      const LyricLine(time: Duration.zero, text: '迟到的旧A歌词'),
    ]);
    await first;
    expect(player.lyrics.single.text, '正确歌词');
  });

  for (final fails in [false, true]) {
    test('foreground retries ${fails ? 'failed' : 'empty'} lyrics', () async {
      final (player, api) = await setup();
      final first = player.loadLyrics(song);
      if (fails) {
        api.requests.single.completeError(ApiException('temporarily offline'));
      } else {
        api.requests.single.complete([]);
      }
      await first;
      player.setAppForeground(false);
      player.setAppForeground(true);
      expect(api.requests, hasLength(2));
      api.requests.last.complete(good);
      await Future<void>.delayed(Duration.zero);
      expect(player.lyrics, good);
    });
  }

  test(
    'foreground preserves lyrics and does not duplicate pending loads',
    () async {
      final (player, api) = await setup();
      final first = player.loadLyrics(song);
      for (var i = 0; i < 3; i++) {
        player.setAppForeground(false);
        player.setAppForeground(true);
      }
      expect(api.requests, hasLength(1));
      api.requests.single.complete(good);
      await first;
      player.setAppForeground(false);
      player.setAppForeground(true);
      expect(api.requests, hasLength(1));
      expect(player.lyrics, good);
    },
  );

  test('temporary inactive state does not retry empty lyrics', () async {
    final (player, api) = await setup();
    final first = player.loadLyrics(song);
    api.requests.single.complete([]);
    await first;
    player.setAppForeground(false, backgrounded: false);
    player.setAppForeground(true);
    expect(api.requests, hasLength(1));
  });

  test('late foreground retry cannot overwrite the next song', () async {
    final (player, api) = await setup();
    final first = player.loadLyrics(song);
    api.requests.single.complete([]);
    await first;
    player.setAppForeground(false);
    player.setAppForeground(true);
    expect(api.requests, hasLength(2));
    player.currentSong = other;
    final next = player.loadLyrics(other);
    const nextLyrics = [LyricLine(time: Duration.zero, text: 'B歌词')];
    api.requests.last.complete(nextLyrics);
    await next;
    api.requests[1].complete(good);
    await Future<void>.delayed(Duration.zero);
    expect(player.lyrics, nextLyrics);
  });

  test('a failed foreground retry can recover on a later return', () async {
    final (player, api) = await setup();
    final first = player.loadLyrics(song);
    api.requests.single.complete([]);
    await first;
    for (var i = 0; i < 2; i++) {
      player.setAppForeground(false);
      player.setAppForeground(true);
      expect(api.requests, hasLength(i + 2));
      if (i == 0) {
        api.requests.last.completeError(ApiException('still offline'));
      } else {
        api.requests.last.complete(good);
      }
      await Future<void>.delayed(Duration.zero);
    }
    expect(player.lyrics, good);
  });

  test('older loads cannot clear a newer pending lyric request', () async {
    final (player, api) = await setup();
    final first = player.loadLyrics(song);
    player.currentSong = other;
    final second = player.loadLyrics(other);
    api.requests.first.complete([]);
    await first;
    player.setAppForeground(false);
    player.setAppForeground(true);
    expect(api.requests, hasLength(2));
    api.requests.last.complete(good);
    await second;
    expect(player.lyrics, good);
  });

  test(
    'an older song pending does not block current foreground recovery',
    () async {
      final (player, api) = await setup();
      final first = player.loadLyrics(song);
      player.setAppForeground(false, backgrounded: false);
      player.setAppForeground(false);
      player.currentSong = other;
      player.setAppForeground(true);
      expect(api.requests, hasLength(2));
      api.requests.last.complete(good);
      await Future<void>.delayed(Duration.zero);
      api.requests.first.complete([]);
      await first;
      expect(player.lyrics, good);
    },
  );

  test('late lyrics after disposal do not notify a disposed player', () async {
    final api = ControlledApi();
    final player = PlayerController(api, MusicAudioHandler());
    await player.settingsRestored;
    player.currentSong = song;
    final pending = player.loadLyrics(song);
    player.dispose();
    api.requests.single.complete(good);
    await expectLater(pending, completes);
  });

  test(
    'successful source clears cancellation errors from interrupted loads',
    () async {
      final api = SourceApi();
      final player = PlayerController(api, InterruptedSourceHandler());
      await player.settingsRestored;
      addTearDown(player.dispose);
      await player.playSong(song);
      api.requests.single.complete(good);
      await Future<void>.delayed(Duration.zero);
      expect(player.errorMessage, isNull);
    },
  );
  test('audio source failure does not prevent lyrics loading', () async {
    final api = SourceApi();
    final player = PlayerController(api, FailedSourceHandler());
    await player.settingsRestored;
    addTearDown(player.dispose);
    await player.playSong(song);
    expect(player.errorMessage, isNotNull);
    expect(api.requests, hasLength(1));
    api.requests.single.complete(good);
    await Future<void>.delayed(Duration.zero);
    expect(player.lyrics.single.text, '正确歌词');
  });
  testWidgets(
    'car lyric panel renders every new song across repeated changes',
    (tester) async {
      final pair = await tester.runAsync(setup);
      final (player, api) = pair!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CarPanelLyrics(player: player)),
        ),
      );
      for (var i = 0; i < 12; i++) {
        final track = i.isEven ? song : other;
        player.currentSong = track;
        player.lyrics = const [];
        player.notifyListeners();
        await tester.pump();
        expect(find.text('暂无歌词'), findsOneWidget);
        final pending = player.loadLyrics(track);
        final text = '第$i首的对应歌词';
        api.requests.last.complete([
          LyricLine(time: Duration.zero, text: text),
        ]);
        await pending;
        await tester.pump(const Duration(milliseconds: 500));
        final view = tester.widget<BlurredLyricView>(
          find.byType(BlurredLyricView),
        );
        expect(view.controller.lyricNotifier.value!.lines.single.text, text);
        expect(find.text('暂无歌词'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
