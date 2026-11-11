import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';

const _song = Song(id: 'a', hash: 'a', title: '两只老虎', artist: '儿歌多多');
const _restricted = {
  'url': null,
  'hash': '',
  'status': 2,
  'err_code': 0,
  'error_code': null,
  'trans_param': {'abvip_only_tag': 1, 'pay_block_tpl': 2},
  'fail_process': ['buy'],
};
const _permissionHint = '该歌曲或当前音质受酷狗会员/购买权限限制，请检查账号权益或尝试其他歌曲。';
const _unavailableHint = '这首歌暂时没有可播放地址，请稍后重试或尝试其他歌曲。';
const _url = 'https://example.invalid/audio.mp3';

class _PlaybackApi extends MusicApi {
  _PlaybackApi(super.client);

  @override
  Future<List<LyricLine>> lyrics(Song song) async => [];

  @override
  Future<SongClimax?> songClimax(String hash) async => null;
}

class _RecordingHandler extends MusicAudioHandler {
  final loadedUrls = <String>[];
  int playCount = 0;

  @override
  Future<void> pause() async {}

  @override
  Future<void> play() async => playCount++;

  @override
  Future<void> loadSong({
    required Song song,
    required String url,
    required List<Song> queueSongs,
    required int queueIndex,
  }) async => loadedUrls.add(url);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ApiClient clientFor(Object body, int status) {
    final client = ApiClient(
      client: MockClient((_) async => http.Response(jsonEncode(body), status)),
    );
    addTearDown(client.close);
    return client;
  }

  for (final status in [200, 400]) {
    for (final envelope in [false, true]) {
      test(
        'HTTP $status restricted response (envelope=$envelope) is readable',
        () async {
          final body = envelope ? {'data': _restricted} : _restricted;
          final api = MusicApi(clientFor(body, status));
          await expectLater(
            api.songUrl(_song),
            throwsA(
              predicate<Object>((error) => error.toString() == _permissionHint),
            ),
          );
        },
      );
    }
  }

  test(
    'empty URL without entitlement evidence does not claim VIP is required',
    () async {
      final api = MusicApi(clientFor({'url': null, 'status': 2}, 200));
      await expectLater(
        api.songUrl(_song),
        throwsA(
          predicate<Object>((error) => error.toString() == _unavailableHint),
        ),
      );
    },
  );

  test(
    'a playable response remains playable even with purchase metadata',
    () async {
      final api = MusicApi(
        clientFor({
          ..._restricted,
          'url': [_url],
        }, 200),
      );
      expect((await api.songUrl(_song)).url, _url);
    },
  );

  test('URL parser accepts a string and skips blank list entries', () {
    expect(PlayUrl.fromJson({'url': _url}).url, _url);
    expect(
      PlayUrl.fromJson({
        'url': ['', '  ', _url],
      }).url,
      _url,
    );
  });

  Future<(PlayerController, _RecordingHandler, List<String>)> setupPlayer(
    http.Response Function(String quality) respond,
  ) async {
    final qualities = <String>[];
    final client = ApiClient(
      client: MockClient((request) async {
        expect(request.url.path, '/song/url');
        expect(request.url.queryParameters['free_part'], 'false');
        final quality = request.url.queryParameters['quality']!;
        qualities.add(quality);
        return respond(quality);
      }),
    );
    addTearDown(client.close);
    final handler = _RecordingHandler();
    final player = PlayerController(_PlaybackApi(client), handler);
    await player.settingsRestored;
    addTearDown(player.dispose);
    return (player, handler, qualities);
  }

  for (final failedStatus in [200, 400]) {
    test(
      'playback failure does not retry at a lower quality (HTTP $failedStatus)',
      () async {
        final (player, handler, qualities) = await setupPlayer(
          (_) => http.Response(jsonEncode(_restricted), failedStatus),
        );
        player.audioQuality = AudioQuality.lossless;
        await player.playSong(_song);
        expect(qualities, ['flac']);
        expect(handler.loadedUrls, isEmpty);
        expect(handler.playCount, 0);
        expect(player.errorMessage, _permissionHint);
      },
    );
  }

  test(
    'selected quality restricted produces an error and never loads audio',
    () async {
      final (player, handler, qualities) = await setupPlayer(
        (_) => http.Response(jsonEncode(_restricted), 400),
      );
      player.audioQuality = AudioQuality.lossless;
      await player.playSong(_song);
      expect(qualities, ['flac']);
      expect(player.errorMessage, _permissionHint);
      expect(handler.loadedUrls, isEmpty);
      expect(handler.playCount, 0);
      expect(player.isPreparing, isFalse);
    },
  );

  test('malformed upstream response never leaks into player error', () async {
    final (player, handler, _) = await setupPlayer(
      (_) => http.Response('<html>upstream internal error</html>', 400),
    );
    player.audioQuality = AudioQuality.standard;
    await player.playSong(_song);
    expect(player.errorMessage, _unavailableHint);
    expect(handler.loadedUrls, isEmpty);
  });

  test('expired login provides an account hint', () async {
    final (player, _, _) = await setupPlayer((_) => http.Response('{}', 401));
    await player.playSong(_song);
    expect(player.errorMessage, '登录状态已失效，请重新登录酷狗账号后重试。');
  });

  test('quality changes use only the selected quality', () async {
    final (player, handler, qualities) = await setupPlayer(
      (_) => http.Response(jsonEncode(_restricted), 400),
    );
    player.currentSong = _song;
    await player.setAudioQuality(AudioQuality.lossless, reloadCurrent: true);
    expect(qualities, ['flac']);
    expect(handler.loadedUrls, isEmpty);
    expect(player.errorMessage, _permissionHint);
  });

  test('a failed song is skipped and the next queued song starts', () async {
    final qualities = <String>[];
    final client = ApiClient(
      client: MockClient((request) async {
        final quality = request.url.queryParameters['quality']!;
        final hash = request.url.queryParameters['hash'];
        qualities.add('$hash:$quality');
        if (hash == _song.hash) {
          return http.Response(jsonEncode(_restricted), 400);
        }
        return http.Response(
          jsonEncode({
            'url': [_url],
          }),
          200,
        );
      }),
    );
    addTearDown(client.close);
    final handler = _RecordingHandler();
    final player = PlayerController(_PlaybackApi(client), handler);
    await player.settingsRestored;
    addTearDown(player.dispose);
    const nextSong = Song(id: 'b', hash: 'b', title: '下一首', artist: '测试');

    await player.playSong(_song, queue: [_song, nextSong]);
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(qualities, ['a:320', 'b:320']);
    expect(player.currentSong, nextSong);
    expect(handler.loadedUrls, [_url]);
    expect(player.errorMessage, isNull);
  });
}
