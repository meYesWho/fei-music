import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';

void main() {
  const song = Song(
    id: 'mix-1',
    hash: 'HASH',
    title: '晴天',
    artist: '周杰伦',
    albumAudioId: 'mix-1',
  );

  test('reads accompaniment URL from the API response', () async {
    final api = MusicApi(
      ApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/audio/accompany/matching');
          expect(request.url.queryParameters['hash'], 'HASH');
          expect(request.url.queryParameters['mixId'], 'mix-1');
          return http.Response(
            jsonEncode({'url': 'https://cdn.example/accompaniment.mp3'}),
            200,
          );
        }),
      ),
    );

    expect(
      await api.accompanimentUrl(song),
      'https://cdn.example/accompaniment.mp3',
    );
  });

  test(
    'resolves the matched accompaniment hash instead of the original song',
    () async {
      final paths = <String>[];
      final client = ApiClient(
        client: MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path == '/audio/accompany/matching') {
            return http.Response(
              jsonEncode({
                'status': 1,
                'error_code': 0,
                'data': {
                  'hash': 'ACCOMPANIMENT_HASH',
                  'accompanySongId': '25139961',
                  'songname': 'Qing Tian',
                  'singername': 'Jay',
                },
              }),
              200,
            );
          }
          expect(request.url.path, '/song/url');
          expect(request.url.queryParameters['hash'], 'ACCOMPANIMENT_HASH');
          expect(request.url.queryParameters['album_audio_id'], isNull);
          expect(request.url.queryParameters['quality'], '128');
          expect(request.url.queryParameters['free_part'], 'false');
          return http.Response(
            jsonEncode({
              'url': ['https://cdn.example/accompaniment.mp3'],
            }),
            200,
          );
        }),
      );
      addTearDown(client.close);
      expect(
        await MusicApi(client).accompanimentUrl(song),
        'https://cdn.example/accompaniment.mp3',
      );
      expect(paths, ['/audio/accompany/matching', '/song/url']);
    },
  );

  test(
    'business failure is an error rather than an unavailable resource',
    () async {
      final client = ApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'status': 0, 'error_code': 123, 'errmsg': 'failed'}),
            200,
          ),
        ),
      );
      addTearDown(client.close);
      await expectLater(
        MusicApi(client).accompanimentUrl(song),
        throwsA(isA<Exception>()),
      );
    },
  );

  test('non-URL strings are not treated as playable accompaniment', () async {
    final client = ApiClient(
      client: MockClient(
        (_) async => http.Response(jsonEncode({'url': 'not available'}), 200),
      ),
    );
    addTearDown(client.close);
    expect(await MusicApi(client).accompanimentUrl(song), isNull);
  });

  test(
    'matched accompaniment with blocked URL is not reported as absent',
    () async {
      final client = ApiClient(
        client: MockClient(
          (request) async => http.Response(
            jsonEncode(
              request.url.path == '/audio/accompany/matching'
                  ? {
                      'data': {
                        'hash': 'MATCHED',
                        'accompanySongId': '25139961',
                      },
                    }
                  : {
                      'url': null,
                      'status': 0,
                      'error': 'verification required',
                    },
            ),
            200,
          ),
        ),
      );
      addTearDown(client.close);
      await expectLater(
        MusicApi(client).accompanimentUrl(song),
        throwsA(
          predicate<Object>((error) => error.toString().contains('伴奏播放地址获取失败')),
        ),
      );
    },
  );

  test('returns null when the service has no playable accompaniment', () async {
    final api = MusicApi(
      ApiClient(client: MockClient((_) async => http.Response('{}', 200))),
    );

    expect(await api.accompanimentUrl(song), isNull);
  });
}
