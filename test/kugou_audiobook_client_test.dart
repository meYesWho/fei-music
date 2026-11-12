import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/kugou_audiobook_client.dart';
import 'package:kgka_music_hl/services/audiobook_service.dart';

void main() {
  test('empty detail intro preserves the recommendation summary', () async {
    final api = ApiClient(client: MockClient((_) async => response({
      'status': 1, 'data': [{'album_id': '12', 'album_name': '故事', 'mix_intro': ''}],
    })));
    addTearDown(api.close);
    final book = await AudiobookService(api).detail(const Audiobook(
      id: '12', title: '故事', intro: '内容简介',
    ));
    expect(book.intro, '内容简介');
  });

  test('upstream JSON without charset decodes Chinese as UTF-8', () async {
    final api = ApiClient(
      client: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode('{"status":1,"data":{"name":"三国演义"}}'),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(api.close);
    final result = await KugouAudiobookClient(api).request('/test');
    expect(result['data']['name'], '三国演义');
  });

  test('standard signature includes sorted parameters and exact POST body', () {
    expect(
      KugouAudiobookClient.signature({'z': 2, 'a': '三国'}, body: '{"page":1}'),
      'ce3d7133573e5f2ae3af8da73e9959f5',
    );
  });

  test(
    'signed chapter request preserves total and hides paid chapters',
    () async {
      final api = ApiClient(
        client: MockClient((request) async {
          expect(request.url.host, 'gateway.kugou.com');
          expect(request.url.path, '/longaudio/v2/album_audios');
          expect(request.url.queryParameters['appid'], '1005');
          expect(request.url.queryParameters['clientver'], '20789');
          expect(request.method, 'POST');
          expect(request.headers['KG-TID'], '78');
          expect(jsonDecode(request.body)['album_id'], '12');
          expect(request.headers.containsKey('x-kg-session-id'), isFalse);
          return response({
            'status': 1,
            'total': 100,
            'data': [
              {'hash': 'free', 'audio_name': '第一集', 'fail_process': 0},
              {'hash': 'paid', 'audio_name': '第二集', 'fail_process': 32},
              {'hash': 'paid128', 'audio_name': '第三集', 'fail_process_128': 4},
            ],
          });
        }),
      );
      addTearDown(api.close);
      api.sessionId = 'private-proxy-session';
      final result = await AudiobookService(
        api,
      ).chapters(const Audiobook(id: '12', title: '三国'), pageSize: 3);
      expect(result.songs.map((s) => s.hash), ['free']);
      expect(result.total, 100);
      expect(result.hasMore, isTrue);
    },
  );

  test('free library sends all filters and respects string is_end', () async {
    final api = ApiClient(
      client: MockClient((request) async {
        final q = request.url.queryParameters;
        expect(request.url.path, '/longaudio/v1/album/list');
        expect(q['free'], '1');
        expect(q['tag_id'], '1097');
        expect(q['gender'], '2');
        expect(q['sort'], '1');
        expect(q['status'], '2');
        expect(q['page'], '3');
        return response({
          'status': 1,
          'data': {
            'is_end': '1',
            'data_list': [
              {'album_id': 10, 'album_name': '免费书', 'audio_total': 40},
            ],
          },
        });
      }),
    );
    addTearDown(api.close);
    final result = await AudiobookService(
      api,
    ).freeLibrary(tagId: 1097, gender: 2, sort: 1, status: 2, page: 3);
    expect(result.books.single.title, '免费书');
    expect(result.hasMore, isFalse);
  });

  test(
    'search aggregates albums, strips markup and keeps raw pagination',
    () async {
      final api = ApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/complexsearch/v4/search/song');
          expect(request.url.queryParameters['keyword'], '三国');
          return response({
            'status': 1,
            'data': {
              'total': 40,
              'lists': [
                {
                  'AlbumID': 7,
                  'AlbumName': '<em>三国</em>演义',
                  'SingerName': '<em>甲</em>',
                },
                {'AlbumID': 7, 'AlbumName': '重复'},
              ],
            },
          });
        }),
      );
      addTearDown(api.close);
      final result = await AudiobookService(api).search('三国', pageSize: 2);
      expect(result.books.single.title, '三国演义');
      expect(result.books.single.author, '甲');
      expect(result.hasMore, isTrue);
    },
  );

  test(
    'tags use router and find novel root rather than assuming first',
    () async {
      final api = ApiClient(
        client: MockClient((request) async {
          expect(request.headers['x-router'], 'longaudio.kugou.com');
          return response({
            'status': 1,
            'data': [
              {
                'tag_id': 1,
                'son': [
                  {'tag_id': 2, 'tag_name': '非小说'},
                ],
              },
              {
                'tag_id': 906,
                'son': [
                  {'tag_id': 1097, 'tag_name': '玄幻异界'},
                ],
              },
            ],
          });
        }),
      );
      addTearDown(api.close);
      expect((await AudiobookService(api).tags()).single.name, '玄幻异界');
    },
  );

  test('business errors remain errors even when envelope has data', () async {
    final api = ApiClient(
      client: MockClient(
        (_) async => response({
          'status': 0,
          'error_code': 20006,
          'error_msg': '签名错误',
          'data': {},
        }),
      ),
    );
    addTearDown(api.close);
    await expectLater(
      AudiobookService(api).freeLibrary(),
      throwsA(isA<ApiException>()),
    );
  });
}

http.Response response(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
