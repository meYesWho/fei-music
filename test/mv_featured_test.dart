import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/mv_service.dart';

void main() {
  test(
    'featured uses real search, mixes artists, removes duplicates and tolerates a failed query',
    () async {
      final queries = <String>[];
      final service = MvService(
        ApiClient(
          client: MockClient((request) async {
            if (request.url.path == '/video/detail') {
              return http.Response('[]', 200);
            }
            expect(request.url.path, '/search');
            final query = request.url.queryParameters['keywords']!;
            queries.add(query);
            if (query == '林俊杰') return http.Response('offline', 403);
            return http.Response(
              jsonEncode([
                {
                  'OriSongName': query,
                  'SingerName': query,
                  'mvdata': [
                    {'id': query, 'hash': query},
                  ],
                },
                {
                  'OriSongName': 'shared',
                  'mvdata': [
                    {'id': 'shared', 'hash': 'shared'},
                  ],
                },
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      final videos = await service.featured();
      expect(queries.toSet(), {'周杰伦', '邓紫棋', '林俊杰'});
      expect(videos.map((video) => video.id), ['周杰伦', '邓紫棋', 'shared']);
    },
  );
  test(
    'featured uses actual video thumbnail when detail is available',
    () async {
      final service = MvService(
        ApiClient(
          client: MockClient((request) async {
            final detail = request.url.path == '/video/detail';
            return http.Response(
              jsonEncode(
                detail
                    ? {
                        'data': [
                          {
                            'video_name': '官方 MV',
                            'hdpic': 'https://example.com/{size}/mv.jpg',
                          },
                        ],
                      }
                    : [
                        {
                          'OriSongName': '搜索标题',
                          'Image': 'https://example.com/audio.jpg',
                          'mvdata': [
                            {'id': '1', 'hash': 'VIDEO'},
                          ],
                        },
                      ],
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      final selected = await service.featured();
      expect(selected, hasLength(1));
      expect(selected.single.title, '官方 MV');
      expect(selected.single.coverUrl, contains('/480/mv.jpg'));
    },
  );
  test('all failed searches surface a retryable failure', () async {
    final service = MvService(
      ApiClient(client: MockClient((_) async => http.Response('offline', 403))),
    );
    await expectLater(service.featured(), throwsA(isA<ApiException>()));
  });
}
