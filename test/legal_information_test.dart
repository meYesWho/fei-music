import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kgka_music_hl/config/app_config.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/settings_page.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final size in [const Size(320, 480), const Size(800, 320)]) {
      testWidgets('legal entries and linked disclaimer fit $size/$brightness', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final client = ApiClient(
          client: MockClient((_) async => http.Response('{}', 200)),
        );
        final api = MusicApi(client);
        final auth = AuthController(api, CacheService());
        final player = PlayerController(api, MusicAudioHandler());
        final theme = ThemeController();
        addTearDown(client.close);
        addTearDown(auth.dispose);
        addTearDown(player.dispose);
        addTearDown(theme.dispose);
        await player.settingsRestored;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness, useMaterial3: true),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.6),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: SettingsPage(
              api: api,
              auth: auth,
              player: player,
              theme: theme,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final settingsList = find.byType(ListView).first;
        await tester.drag(settingsList, const Offset(0, -4000));
        await tester.pumpAndSettle();
        final settingsScroll = find.descendant(
          of: settingsList,
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('关于'),
          -100,
          scrollable: settingsScroll,
        );
        final scrollState = tester.state<ScrollableState>(settingsScroll);
        final aboutPosition =
            tester.getTopLeft(find.text('关于')).dy + scrollState.position.pixels;
        await tester.scrollUntilVisible(
          find.text('用户协议'),
          100,
          scrollable: settingsScroll,
        );
        expect(find.text('法律与许可'), findsOneWidget);
        expect(find.text('用户协议'), findsOneWidget);
        expect(find.text('免责声明'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('用户协议')).dy + scrollState.position.pixels,
          greaterThan(aboutPosition),
        );
        await tester.ensureVisible(find.text('用户协议'));
        await tester.tap(find.text('用户协议'));
        await tester.pumpAndSettle();
        expect(find.textContaining(AppConfig.appName), findsWidgets);
        for (var number = 1; number <= 6; number++) {
          expect(
            find.byKey(ValueKey('agreement-section-$number')),
            findsOneWidget,
          );
        }
        expect(find.textContaining('小飞'), findsOneWidget);
        expect(find.textContaining('酷狗音乐、网易云音乐'), findsOneWidget);
        expect(find.textContaining('24 小时'), findsOneWidget);
        expect(find.textContaining('播放缓存'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final link = find.text('查看完整免责声明');
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('免责声明'), findsOneWidget);
        expect(find.textContaining('官方产品'), findsOneWidget);
        final disclaimerScroll = find.byKey(
          const ValueKey('disclaimer-scroll'),
        );
        await tester.drag(disclaimerScroll, const Offset(0, -5000));
        await tester.pumpAndSettle();
        final acknowledge = find.text('我已知晓');
        await tester.ensureVisible(acknowledge);
        await tester.pumpAndSettle();
        expect(acknowledge.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(acknowledge);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('免责声明'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('免责声明'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        await tester.tap(find.byTooltip('关闭免责声明'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('设置'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
