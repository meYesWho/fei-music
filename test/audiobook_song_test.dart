import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';

void main() {
  const chapter = Song(
    id: '1',
    title: '第一章',
    artist: '作者',
    hash: 'abc',
    isLongAudio: true,
  );
  test(
    'chapter identity survives cache restore and old songs default to music',
    () {
      expect(Song.fromCache(chapter.toCache()).isLongAudio, isTrue);
      expect(Song.fromCache({'id': 'old'}).isLongAudio, isFalse);
    },
  );
  test(
    'audiobook resolves its standard hash even with high music quality',
    () async {
      final api = ApiClient(
        client: MockClient((request) async {
          expect(request.url.host, 'gateway.kugou.com');
          expect(request.url.path, '/v5/url');
          expect(
            request.url.queryParameters['quality'],
            AudioQuality.standard.apiValue,
          );
          expect(request.url.queryParameters['IsFreePart'], '0');
          expect(request.headers['x-router'], 'trackercdn.kugou.com');
          expect(request.url.query, contains('module='));
          return http.Response(
            jsonEncode({
              'url': ['https://audio.test/chapter.mp3'],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      final result = await MusicApi(
        api,
      ).songUrl(chapter, quality: AudioQuality.values.last);
      expect(result.url, 'https://audio.test/chapter.mp3');
    },
  );
}
