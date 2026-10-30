import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/config/app_config.dart';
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

  test(
    'resume update checks run for normal sessions after the configured interval',
    () {
      final lastCheck = DateTime(2026, 10, 28, 12);
      expect(
        shouldCheckUpdateOnResume(
          checkInProgress: false,
          lastCheck: lastCheck,
          now: lastCheck.add(const Duration(seconds: 10)),
        ),
        isFalse,
      );
      expect(
        shouldCheckUpdateOnResume(
          checkInProgress: false,
          lastCheck: lastCheck,
          now: lastCheck.add(AppConfig.updateCheckInterval),
        ),
        isTrue,
      );
      expect(
        shouldCheckUpdateOnResume(
          checkInProgress: false,
          lastCheck: null,
          now: lastCheck,
        ),
        isTrue,
      );
      expect(
        shouldCheckUpdateOnResume(
          checkInProgress: false,
          lastCheck: lastCheck,
          now: lastCheck.add(const Duration(seconds: 20)),
          cooldown: const Duration(seconds: 15),
        ),
        isTrue,
      );
      expect(
        shouldCheckUpdateOnResume(
          checkInProgress: true,
          lastCheck: lastCheck,
          now: lastCheck.add(const Duration(days: 1)),
        ),
        isFalse,
      );
    },
  );

  test(
    'required update survives restart until the installed version catches up',
    () async {
      final service = AppUpdateService();
      final version = AppVersionInfo(
        platform: 'android',
        versionName: '99.0',
        versionCode: 99000,
        updateContent: 'required',
        downloadUrl: 'https://example.com/app.apk',
        forceUpdate: true,
      );
      await service.rememberRequiredUpdate(version);
      expect(
        (await AppUpdateService().loadRequiredUpdate())?.versionCode,
        99000,
      );
      expect(
        await service.loadRequiredUpdate(currentVersionCode: 99000),
        isNull,
      );
      expect(await service.loadRequiredUpdate(), isNull);
    },
  );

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
      var checks = 0;
      final client = ApiClient();
      final audioHandler = MusicAudioHandler();
      await tester.pumpWidget(
        KaMusicApp(
          client: client,
          api: MusicApi(client),
          audioHandler: audioHandler,
          themeController: ThemeController(),
          updateService: _FakeAppUpdateService(() {
            checks++;
            if (checks == 1) return updateCheck.future;
            if (checks == 2) return Future.value(null);
            return Future.error(Exception('offline'));
          }),
        ),
      );

      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);

      updateCheck.complete(
        AppVersionInfo(
          platform: 'android',
          versionName: '99.0',
          versionCode: 99000,
          updateContent: '必要更新',
          downloadUrl: 'https://example.com/app.apk',
          forceUpdate: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要更新后继续使用'), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(AppShell), findsNothing);

      await tester.tap(find.text('我已更新，重新检查'));
      await tester.pumpAndSettle();
      expect(find.text('需要更新后继续使用'), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
      await tester.tap(find.text('我已更新，重新检查'));
      await tester.pumpAndSettle();
      expect(find.text('需要更新后继续使用'), findsOneWidget);
      expect(find.textContaining('offline'), findsOneWidget);
      expect(
        (await AppUpdateService().loadRequiredUpdate())?.versionCode,
        99000,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      client.close();
    },
  );
}
