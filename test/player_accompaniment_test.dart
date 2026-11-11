import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _songA = Song(id: 'a', hash: 'a', title: 'A', artist: 'Artist');
const _songB = Song(id: 'b', hash: 'b', title: 'B', artist: 'Artist');

class _ControlledApi extends MusicApi {
  _ControlledApi() : super(ApiClient());
  final requests = <Completer<String?>>[];
  bool includeQualityInUrl = false;

  @override
  Future<String?> accompanimentUrl(Song song, {String? fileName}) {
    final request = Completer<String?>();
    requests.add(request);
    return request.future;
  }

  @override
  Future<PlayUrl> songUrl(
    Song song, {
    AudioQuality quality = AudioQuality.standard,
    bool hashOnly = false,
  }) async => PlayUrl(
    url:
        'original-${song.id}${includeQualityInUrl ? '-${quality.apiValue}' : ''}',
    hash: song.hash,
  );

  @override
  Future<List<LyricLine>> lyrics(Song song) async => [];

  @override
  Future<SongClimax?> songClimax(String hash) async => null;
}

class _Handler extends MusicAudioHandler {
  final loads = <(Song, String)>[];
  final seeks = <Duration>[];
  Completer<void>? pauseGate;
  Completer<void>? loadGate;
  Completer<void>? seekGate;
  int plays = 0;

  @override
  Future<void> pause() async {
    final gate = pauseGate;
    pauseGate = null;
    if (gate != null) await gate.future;
  }

  @override
  Future<void> play() async {
    plays++;
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    final gate = seekGate;
    seekGate = null;
    if (gate != null) await gate.future;
  }

  @override
  Future<void> loadSong({
    required Song song,
    required String url,
    required List<Song> queueSongs,
    required int queueIndex,
  }) async {
    loads.add((song, url));
    final gate = loadGate;
    loadGate = null;
    if (gate != null) await gate.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keeps original mode when no accompaniment is available', () async {
    SharedPreferences.setMockInitialValues({});
    final api = MusicApi(
      ApiClient(
        client: MockClient((_) async => http.Response(jsonEncode({}), 200)),
      ),
    );
    final player = PlayerController(api, _Handler());
    await player.settingsRestored;
    player.currentSong = const Song(
      id: 'song',
      hash: 'hash',
      title: 'Song',
      artist: 'Artist',
      albumAudioId: 'song',
    );

    expect(await player.toggleAccompaniment(), isFalse);
    expect(player.isAccompaniment, isFalse);
    player.dispose();
    await Future<void>.delayed(Duration.zero);
  });

  Future<(PlayerController, _ControlledApi, _Handler)> setup() async {
    SharedPreferences.setMockInitialValues({});
    final api = _ControlledApi();
    final handler = _Handler();
    final player = PlayerController(api, handler);
    await player.settingsRestored;
    player.currentSong = _songA;
    addTearDown(player.dispose);
    return (player, api, handler);
  }

  test('a new accompaniment lookup clears an earlier playback error', () async {
    final (player, api, _) = await setup();
    player.errorMessage = 'earlier failure';
    final pending = player.toggleAccompaniment();
    expect(player.errorMessage, isNull);
    api.requests.single.complete(null);
    expect(await pending, isFalse);
    expect(player.errorMessage, isNull);
  });

  test('late accompaniment lookup cannot replace the next song', () async {
    final (player, api, handler) = await setup();
    final pending = player.toggleAccompaniment();
    await player.playSong(_songB);
    api.requests.single.complete('accompaniment-a');
    expect(await pending, isFalse);
    expect(handler.loads, [(_songB, 'original-b')]);
    expect(player.accompanimentUrl, isNull);
    expect(player.isAccompaniment, isFalse);
    expect(player.isMatchingAccompaniment, isFalse);
  });

  test(
    'stale lookup errors do not change the next song or its matching state',
    () async {
      final (player, api, _) = await setup();
      final old = player.toggleAccompaniment();
      await player.playSong(_songB);
      final latest = player.toggleAccompaniment();
      api.requests.first.completeError(StateError('old failure'));
      expect(await old, isFalse);
      expect(player.errorMessage, isNull);
      expect(player.isMatchingAccompaniment, isTrue);
      api.requests.last.complete(null);
      expect(await latest, isFalse);
    },
  );

  test(
    'new song immediately clears accompaniment matching indicator',
    () async {
      final (player, api, _) = await setup();
      final pending = player.toggleAccompaniment();
      await player.playSong(_songB);
      expect(player.isMatchingAccompaniment, isFalse);
      api.requests.single.complete(null);
      await pending;
    },
  );

  test(
    'a superseded lookup for the same song cannot overwrite the latest URL',
    () async {
      final (player, api, handler) = await setup();
      final old = player.toggleAccompaniment();
      final latest = player.toggleAccompaniment();
      api.requests.last.complete('latest-accompaniment');
      expect(await latest, isTrue);
      api.requests.first.complete('old-accompaniment');
      expect(await old, isFalse);
      expect(player.accompanimentUrl, 'latest-accompaniment');
      expect(handler.loads, [(_songA, 'latest-accompaniment')]);
    },
  );

  for (final stage in ['pause', 'load', 'seek']) {
    test(
      'song change during accompaniment $stage cannot resume or update it',
      () async {
        final (player, api, handler) = await setup();
        player.isPlaying = true;
        player.duration = const Duration(minutes: 3);
        player.position = const Duration(seconds: 20);
        final gate = Completer<void>();
        if (stage == 'pause') handler.pauseGate = gate;
        if (stage == 'load') handler.loadGate = gate;
        if (stage == 'seek') handler.seekGate = gate;
        final pending = player.toggleAccompaniment();
        api.requests.single.complete('accompaniment-a');
        await Future<void>.delayed(Duration.zero);
        await player.playSong(_songB);
        final plays = handler.plays;
        gate.complete();
        expect(await pending, isFalse);
        expect(player.currentSong, same(_songB));
        expect(player.isAccompaniment, isFalse);
        expect(player.isPreparing, isFalse);
        expect(handler.plays, plays);
        expect(handler.loads.last, (_songB, 'original-b'));
      },
    );
  }

  for (final stage in ['lookup', 'pause', 'load', 'seek']) {
    test(
      'user pause during accompaniment $stage prevents automatic restart',
      () async {
        final (player, api, handler) = await setup();
        player.isPlaying = true;
        player.duration = const Duration(minutes: 3);
        player.position = const Duration(seconds: 20);
        final gate = Completer<void>();
        if (stage == 'pause') handler.pauseGate = gate;
        if (stage == 'load') handler.loadGate = gate;
        if (stage == 'seek') handler.seekGate = gate;
        final pending = player.toggleAccompaniment();
        if (stage != 'lookup') {
          api.requests.single.complete('accompaniment-a');
          await Future<void>.delayed(Duration.zero);
        }
        await player.pause();
        if (stage == 'lookup') api.requests.single.complete('accompaniment-a');
        gate.complete();
        expect(await pending, isTrue);
        expect(handler.plays, 0);
        expect(player.isPreparing, isFalse);
        expect(player.isMatchingAccompaniment, isFalse);
      },
    );
  }

  test(
    'switches accompaniment and original at the same position while paused',
    () async {
      final (player, api, handler) = await setup();
      await player.playSong(_songA);
      final plays = handler.plays;
      player.isPlaying = false;
      player.duration = const Duration(minutes: 3);
      player.position = const Duration(seconds: 20);
      final pending = player.toggleAccompaniment();
      api.requests.single.complete('accompaniment-a');
      expect(await pending, isTrue);
      expect(player.isAccompaniment, isTrue);
      expect(await player.toggleAccompaniment(), isTrue);
      expect(player.isAccompaniment, isFalse);
      expect(handler.loads.map((load) => load.$2), [
        'original-a',
        'accompaniment-a',
        'original-a',
      ]);
      expect(handler.seeks, [
        const Duration(seconds: 20),
        const Duration(seconds: 20),
      ]);
      expect(handler.plays, plays);
    },
  );

  test(
    'a stale source loading error does not replace the next song error state',
    () async {
      final (player, api, handler) = await setup();
      final gate = handler.loadGate = Completer<void>();
      final pending = player.toggleAccompaniment();
      api.requests.single.complete('accompaniment-a');
      await Future<void>.delayed(Duration.zero);
      await player.playSong(_songB);
      gate.completeError(StateError('old source failed'));
      expect(await pending, isFalse);
      expect(player.errorMessage, isNull);
      expect(player.isAccompaniment, isFalse);
      expect(player.isPreparing, isFalse);
    },
  );

  test(
    'restored songs can switch back from accompaniment to original',
    () async {
      final (player, api, handler) = await setup();
      await player.prepareRestoredSong();
      final pending = player.toggleAccompaniment();
      api.requests.single.complete('accompaniment-a');
      expect(await pending, isTrue);
      expect(await player.toggleAccompaniment(), isTrue);
      expect(player.isAccompaniment, isFalse);
      expect(handler.loads.last, (_songA, 'original-a'));
    },
  );

  test(
    'quality reload switches active accompaniment mode to original',
    () async {
      final (player, api, handler) = await setup();
      await player.playSong(_songA);
      final pending = player.toggleAccompaniment();
      api.requests.single.complete('accompaniment-a');
      expect(await pending, isTrue);
      await player.setAudioQuality(AudioQuality.lossless, reloadCurrent: true);
      expect(handler.loads.last, (_songA, 'original-a'));
      expect(player.isAccompaniment, isFalse);
    },
  );

  test(
    'returning from accompaniment uses the latest original quality URL',
    () async {
      final (player, api, handler) = await setup();
      api.includeQualityInUrl = true;
      await player.playSong(_songA);
      await player.setAudioQuality(AudioQuality.lossless, reloadCurrent: true);
      final pending = player.toggleAccompaniment();
      api.requests.single.complete('accompaniment-a');
      expect(await pending, isTrue);
      expect(await player.toggleAccompaniment(), isTrue);
      expect(handler.loads.last, (_songA, 'original-a-flac'));
    },
  );

  test(
    'quality reload immediately invalidates pending accompaniment matching',
    () async {
      final (player, api, handler) = await setup();
      final pending = player.toggleAccompaniment();
      final gate = handler.loadGate = Completer<void>();
      final reload = player.setAudioQuality(
        AudioQuality.lossless,
        reloadCurrent: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(player.isPreparing, isTrue);
      expect(player.isMatchingAccompaniment, isFalse);
      api.requests.single.complete('old-accompaniment');
      expect(await pending, isFalse);
      gate.complete();
      await reload;
      expect(handler.loads, [(_songA, 'original-a')]);
      expect(player.accompanimentUrl, isNull);
    },
  );
}
