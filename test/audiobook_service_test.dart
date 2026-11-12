import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/audiobook_service.dart';

void main() {
  test(
    'recommendations show free books and preserve chapter pagination',
    () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          final data = request.url.path.endsWith('/recommend')
              ? {
                  'data': {
                    'albums': [
                      {
                        'album_id': 12,
                        'album_name': '故事',
                        'is_pay': 0,
                        'audio_total': 120,
                        'sizable_cover': 'https://img.test/{size}/a.jpg',
                      },
                      {'album_name': '无效'},
                    ],
                    'is_end': 0,
                  },
                }
              : {
                  'total': 120,
                  'error_code': 0,
                  'data': [
                    {
                      'hash': 'abc',
                      'album_id': 12,
                      'album_audio_id': 34,
                      'audio_id': 56,
                      'audio_name': '第一章',
                      'author_name': '作者',
                      'timelength': 120000,
                      'trans_param': {
                        'union_cover': 'https://img.test/{size}/a.jpg',
                      },
                    },
                    {'audio_name': '不可播放'},
                  ],
                };
          return http.Response(
            jsonEncode(data),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(client.close);
      final service = AudiobookService(client);
      final books = await service.recommendations(page: 2, pageSize: 20);
      expect(books.books, hasLength(1));
      final book = books.books.single;
      expect(book.isPaid, isFalse);
      expect(book.coverUrl, isNot(contains('{size}')));
      final page = await service.chapters(book, page: 2, pageSize: 2);
      expect(page.songs.single.albumAudioId, '34');
      expect(page.songs.single.duration, const Duration(minutes: 2));
      expect(page.total, 120);
      expect(page.hasMore, isTrue);
      expect(jsonDecode(requests.last.body)['page'], 2);
      expect(jsonDecode(requests.last.body)['pagesize'], 2);
      expect(requests, hasLength(2));
    },
  );

  test(
    'short pages without a total stop pagination and use book metadata',
    () async {
      final client = ApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'data': [
                {'hash': 'abc', 'audio_name': '第一章'},
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      addTearDown(client.close);
      final page = await AudiobookService(client).chapters(
        const Audiobook(
          id: '12',
          title: '书名',
          author: '作者',
          coverUrl: 'https://img.test/a.jpg',
        ),
        pageSize: 30,
      );
      expect(page.hasMore, isFalse);
      expect(page.songs.single.albumId, '12');
      expect(page.songs.single.albumName, '书名');
      expect(page.songs.single.artist, '作者');
      expect(page.songs.single.coverUrl, 'https://img.test/a.jpg');
    },
  );

  test(
    'only explicitly free books are included without ending raw pagination',
    () async {
      final client = ApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'data': {
                'albums': [
                  {'album_id': 'free', 'is_pay': 0},
                  {'album_id': 'free-string', 'is_pay': '0'},
                  {'album_id': 'paid', 'is_pay': 1},
                  {'album_id': 'paid-other', 'is_pay': 2},
                  {'album_id': 'unknown'},
                  {'album_id': 'invalid', 'is_pay': 'unknown'},
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      addTearDown(client.close);
      final result = await AudiobookService(
        client,
      ).recommendations(pageSize: 6);
      expect(result.books.map((book) => book.id), ['free', 'free-string']);
      expect(result.hasMore, isTrue);
    },
  );

  test('an all-paid page can continue to the next page', () async {
    final client = ApiClient(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'data': {
              'albums': [
                {'album_id': 'paid', 'is_pay': 1},
              ],
              'is_end': 0,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    addTearDown(client.close);
    final result = await AudiobookService(client).recommendations();
    expect(result.books, isEmpty);
    expect(result.hasMore, isTrue);
  });

  test(
    'free novels only come from the explicit free rank and are deduplicated',
    () async {
      final client = ApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/longaudio/rank/recommend');
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'rank_name': '免费小说',
                  'rank_id': 1,
                  'albums': [
                    {'album_id': 1, 'album_name': '免费小说一'},
                    {'album_id': 1, 'album_name': '重复'},
                    {'album_id': 2, 'is_pay': 1},
                    {'album_name': '无效'},
                  ],
                },
                {
                  'rank_name': '热门新品',
                  'albums': [
                    {'album_id': 3},
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(client.close);
      final books = await AudiobookService(client).freeNovels();
      expect(books.map((book) => book.id), ['1']);
    },
  );

  test('business errors stay errors instead of empty results', () async {
    final client = ApiClient(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'status': 0, 'error_code': 20028, 'errmsg': '需要验证'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    addTearDown(client.close);
    await expectLater(
      AudiobookService(client).recommendations(),
      throwsA(isA<ApiException>()),
    );
  });
}
