import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/config/app_config.dart';
import 'package:kgka_music_hl/services/app_update_service.dart';

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);
  final manifest = jsonEncode({
    'platform': 'android',
    'versionName': '9.1.0',
    'versionCode': int.parse(AppConfig.appVersionCode) + 1,
    'forceUpdate': true,
    'downloadUrl':
        'https://github.com/${AppConfig.releasesRepository}/releases/download/v9.1.0/app-release.apk',
  });
  final release = jsonEncode({
    'assets': [
      {
        'name': 'update.json',
        'state': 'uploaded',
        'url':
            'https://api.github.com/repos/${AppConfig.releasesRepository}/releases/assets/123',
      },
    ],
  });
  for (final failure in <Object>[
    TimeoutException('slow network'),
    http.ClientException('offline'),
    const FormatException('invalid update response'),
  ]) {
    test(
      'unavailable update source is treated as no update: $failure',
      () async {
        final service = AppUpdateService(
          client: MockClient((_) async => throw failure),
        );
        expect(await service.checkForUpdate(), isNull);
      },
    );
  }
  for (final status in [403, 429, 500, 503]) {
    test('HTTP $status is treated as no update', () async {
      final service = AppUpdateService(
        client: MockClient((_) async => http.Response('unavailable', status)),
      );
      expect(await service.checkForUpdate(), isNull);
    });
  }
  test(
    'slow primary does not delay backup forced update until primary timeout',
    () async {
      final primary = Completer<http.Response>();
      final service = AppUpdateService(
        client: MockClient((request) async {
          if (request.url.host == 'github.com') return primary.future;
          return http.Response(
            request.url.path.endsWith('/latest') ? release : manifest,
            200,
          );
        }),
      );
      try {
        final result = await service.checkForUpdate().timeout(
          const Duration(seconds: 1),
        );
        expect(result?.forceUpdate, isTrue);
      } finally {
        primary.complete(http.Response(manifest, 200));
      }
    },
  );
  test(
    'backup failure does not discard a valid slower primary manifest',
    () async {
      final service = AppUpdateService(
        client: MockClient((request) async {
          if (request.url.host == 'github.com') {
            await Future<void>.delayed(const Duration(milliseconds: 400));
            return http.Response(manifest, 200);
          }
          return http.Response('unavailable', 503);
        }),
      );
      expect((await service.checkForUpdate())?.forceUpdate, isTrue);
    },
  );
}
