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

  test('returns null when the service has no playable accompaniment', () async {
    final api = MusicApi(
      ApiClient(client: MockClient((_) async => http.Response('{}', 200))),
    );

    expect(await api.accompanimentUrl(song), isNull);
  });
}
