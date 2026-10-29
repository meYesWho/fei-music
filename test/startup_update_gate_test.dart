import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/app_version.dart';
import 'package:kgka_music_hl/services/app_update_service.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/ui/pages/app_shell.dart';
import 'package:kgka_music_hl/ui/pages/login_page.dart';
import 'package:kgka_music_hl/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAppUpdateService extends AppUpdateService {
  _FakeAppUpdateService(this.check);

  final Future<AppVersionInfo?> Function() check;

  @override
  Future<AppVersionInfo?> checkForUpdate() => check();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('resume update checks only run for stale required-update gates', () {
    final lastCheck = DateTime(2026, 10, 28, 12);
    expect(
      shouldRecheckRequiredUpdateOnResume(
        updateRequired: true,
        checkInProgress: false,
        lastCheck: lastCheck,
        now: lastCheck.add(const Duration(seconds: 10)),
      ),
      isFalse,
    );
    expect(
      shouldRecheckRequiredUpdateOnResume(
        updateRequired: true,
        checkInProgress: false,
        lastCheck: lastCheck,
        now: lastCheck.add(const Duration(seconds: 30)),
      ),
      isTrue,
    );
    expect(
      shouldRecheckRequiredUpdateOnResume(
        updateRequired: false,
        checkInProgress: false,
        lastCheck: lastCheck,
        now: lastCheck.add(const Duration(minutes: 1)),
      ),
      isFalse,
    );
  });

  test(
    'startup update source timeout does not block application startup',
    () async {
      final updateCheck = Completer<AppVersionInfo?>();
      final result = await checkStartupUpdateFailOpen(
        _FakeAppUpdateService(() => updateCheck.future),
        timeout: const Duration(milliseconds: 10),
      );

      expect(result, isNull);
    },
  );

  testWidgets(
    'renders app immediately while update is pending, then enforces required update',
    (tester) async {
      final updateCheck = Completer<AppVersionInfo?>();
      final client = ApiClient();
      final audioHandler = MusicAudioHandler();
      await tester.pumpWidget(
        KaMusicApp(
          client: client,
          api: MusicApi(client),
          audioHandler: audioHandler,
          themeController: ThemeController(),
          updateService: _FakeAppUpdateService(() => updateCheck.future),
        ),
      );

      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);

      updateCheck.complete(
        AppVersionInfo(
          platform: 'android',
          versionName: '9.1',
          versionCode: 910,
          updateContent: '必要更新',
          downloadUrl: 'https://example.com/app.apk',
          forceUpdate: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要更新后继续使用'), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(AppShell), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      client.close();
    },
  );
}
