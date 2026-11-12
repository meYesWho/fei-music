import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/ui/pages/about_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final brightness in Brightness.values) {
    testWidgets('release history expands on narrow large-text $brightness', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      ThemeController();
      await tester.runAsync(() => rootBundle.loadString('update.md'));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1478FF),
              brightness: brightness,
            ),
            useMaterial3: true,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.6)),
            child: child!,
          ),
          home: AboutPage(
            api: MusicApi(
              ApiClient(
                client: MockClient((_) async => http.Response('{}', 200)),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.text('本项目仅供学习交流使用，请勿用于商业用途。'), findsOneWidget);
      expect(find.text('联系我们'), findsNothing);
      expect(find.textContaining('微信'), findsNothing);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('v9.2.0'), findsOneWidget);
      // 当前 appVersion 在 update.md 中暂无对应条目，最新一条按历史卡片折叠展示。
      expect(find.text('当前版本'), findsNothing);
      expect(find.textContaining('2026-11-04'), findsOneWidget);
      expect(find.text('优化「我的」页面资料区与歌单列表对齐。'), findsNothing);
      await tester.ensureVisible(find.text('v9.0.5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('v9.0.5'));
      await tester.pumpAndSettle();
      expect(find.text('优化「我的」页面资料区与歌单列表对齐。'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
