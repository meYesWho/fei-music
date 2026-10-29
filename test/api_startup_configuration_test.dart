import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/config/app_config.dart';
import 'package:kgka_music_hl/core/api_client.dart';

void main() {
  test(
    'requests wait for the saved server without blocking local UI',
    () async {
      SharedPreferences.setMockInitialValues({});
      final ready = Completer<void>();
      final requests = <Uri>[];
      final client = ApiClient(
        ready: ready.future,
        client: MockClient((request) async {
          requests.add(request.url);
          return http.Response('{}', 200);
        }),
      );
      addTearDown(client.close);
      addTearDown(() => AppConfig.saveCustomBaseUrl(null));
      final get = client.get('/songs');
      final post = client.post('/playlist');
      await Future<void>.delayed(Duration.zero);
      expect(requests, isEmpty);
      await AppConfig.saveCustomBaseUrl('https://saved.example/api/');
      ready.complete();
      await Future.wait([get, post]);
      expect(requests.map((u) => u.host), everyElement('saved.example'));
      expect(requests.map((u) => u.path), ['/api/songs', '/api/playlist']);
    },
  );
}
