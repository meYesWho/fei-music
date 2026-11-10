import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/mv_service.dart';

void main() {
  test(
    'search extracts usable MV references and removes duplicate videos',
    () async {
      final service = MvService(
        ApiClient(
          client: MockClient((request) async {
            expect(request.url.path, '/search');
            expect(request.url.queryParameters['type'], 'song');
            return http.Response(
              jsonEncode([
                {
                  'OriSongName': '晴天',
                  'SingerName': '周杰伦',
                  'mvdata': [
                    {'id': '117613', 'hash': 'ABC'},
                    {'id': '117613', 'hash': 'ABC'},
                    {'id': '', 'hash': ''},
                  ],
                },
                {'OriSongName': '无 MV', 'mvdata': []},
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      final result = await service.search('晴天');
      expect(result.items, hasLength(1));
      expect(result.items.single.title, '晴天');
      expect(result.items.single.hash, 'ABC');
    },
  );

  test(
    'resolves hash keyed MP4 URL without confusing song audio hash',
    () async {
      final service = MvService(
        ApiClient(
          client: MockClient((request) async {
            expect(request.url.path, '/video/url');
            expect(request.url.queryParameters['hash'], 'ABC');
            return http.Response(
              jsonEncode({
                'status': 1,
                'data': {
                  'abc': {'downurl': 'https://video.example.com/video.mp4'},
                },
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      final uri = await service.playbackUri(
        const MusicVideo(id: '1', hash: 'ABC', title: 'MV', artist: '歌手'),
      );
      expect(uri.toString(), 'https://video.example.com/video.mp4');
    },
  );

  test('looks up video detail when search only supplies video ID', () async {
    final paths = <String>[];
    final service = MvService(
      ApiClient(
        client: MockClient((request) async {
          paths.add(request.url.path);
          return http.Response(
            jsonEncode(
              request.url.path == '/video/detail'
                  ? {
                      'status': 1,
                      'data': [
                        {'audio_hash': 'WRONG', 'hd_hash': 'HDHASH'},
                      ],
                    }
                  : {
                      'status': 1,
                      'data': {
                        'hdhash': {
                          'downurl': 'https://video.example.com/hd.mp4',
                        },
                      },
                    },
            ),
            200,
          );
        }),
      ),
    );
    await service.playbackUri(
      const MusicVideo(id: '1', hash: '', title: 'MV', artist: '歌手'),
    );
    expect(paths, ['/video/detail', '/video/url']);
  });

  test('rejects non-web media URLs and reports missing playback URL', () async {
    final service = MvService(
      ApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'status': 1,
              'data': {
                'abc': {'downurl': 'file:///tmp/video'},
              },
            }),
            200,
          ),
        ),
      ),
    );
    expect(
      () => service.playbackUri(
        const MusicVideo(id: '1', hash: 'ABC', title: 'MV', artist: '歌手'),
      ),
      throwsA(isA<ApiException>()),
    );
  });
}
