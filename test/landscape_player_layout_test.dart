import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/player_page.dart';
import 'package:kgka_music_hl/ui/pages/search_page.dart';

void main() {
  for (final scenario in [
    (size: const Size(900, 420), car: false),
    (size: const Size(1280, 800), car: false),
    (size: const Size(800, 1280), car: false),
    (size: const Size(1280, 600), car: true),
    (size: const Size(800, 320), car: true),
    (size: const Size(500, 320), car: false),
  ]) {
    testWidgets(
      'cover and original actions fit ${scenario.size}, car=${scenario.car}',
      (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({
          'theme.car_mode_enabled': scenario.car,
        });
        final theme = ThemeController();
        await theme.load();
        final client = ApiClient(
          client: MockClient((_) async => http.Response('{}', 200)),
        );
        final player = PlayerController(MusicApi(client), MusicAudioHandler());
        await player.settingsRestored;
        final auth = AuthController(player.api, CacheService());
        player.restoreFromServerQueue(const [
          Song(
            id: 'layout',
            hash: 'layout',
            title: 'Cover layout',
            artist: 'Artist',
          ),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            home: PlayerPage(player: player, auth: auth),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('HQ'), findsOneWidget);
        expect(find.byIcon(Icons.graphic_eq_rounded), findsNothing);
        final cover = find.byWidgetPredicate(
          (widget) =>
              widget.runtimeType.toString() == '_LandscapeArtworkShowcase',
        );
        final coverSize = tester.getSize(cover);
        expect(coverSize.shortestSide, greaterThan(0));
        if (scenario.size == const Size(1280, 800)) {
          expect(coverSize.width, lessThanOrEqualTo(420));
          expect((coverSize.width - coverSize.height).abs(), lessThan(1));
        }
        // The cover must leave visible room for lyrics on a car display.
        if (scenario.size == const Size(1280, 600)) {
          expect(coverSize.width, lessThanOrEqualTo(300));
        }
        final favorite = find.byTooltip('喜欢');
        final search = find.byTooltip('搜索歌曲');
        final more = find.byTooltip('更多');
        expect(favorite, findsOneWidget);
        expect(search, findsOneWidget);
        expect(more, findsOneWidget);
        final favoriteRect = tester.getRect(favorite);
        final searchRect = tester.getRect(search);
        final moreRect = tester.getRect(more);
        expect(favoriteRect.right, lessThan(searchRect.left));
        expect(searchRect.right, lessThan(moreRect.left));
        expect(searchRect.top, lessThan(120));
        if (scenario.size.width > scenario.size.height) {
          expect(favoriteRect.left, greaterThan(scenario.size.width / 2));
        }
        for (final tooltip in ['添加到歌单', '下载歌曲', '歌词显示与字体设置', '查看评论']) {
          final action = find.byTooltip(tooltip);
          expect(action, findsOneWidget);
          final icon = find
              .descendant(of: action, matching: find.byType(Icon))
              .first;
          expect(IconTheme.of(tester.element(icon)).color, Colors.white70);
          expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(48));
          expect(action.hitTestable(), findsOneWidget);
        }
        if (scenario.size == const Size(1280, 600)) {
          final actionRects = [
            for (final tooltip in [
              '添加到歌单',
              '当前音质：高品质，点击切换',
              '下载歌曲',
              '歌词显示与字体设置',
              '查看评论',
            ])
              tester.getRect(find.byTooltip(tooltip)),
          ];
          for (var first = 0; first < actionRects.length; first++) {
            for (
              var second = first + 1;
              second < actionRects.length;
              second++
            ) {
              expect(actionRects[first].overlaps(actionRects[second]), isFalse);
            }
          }
          expect(actionRects[3].right, lessThanOrEqualTo(actionRects[4].left));
          await tester.tap(search);
          await tester.pumpAndSettle();
          final searchPage = tester.widget<SearchPage>(find.byType(SearchPage));
          expect(searchPage.player, same(player));
          expect(searchPage.auth, same(auth));
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('歌词显示与字体设置'));
        await tester.pumpAndSettle();
        expect(find.text('歌词样式'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        player.dispose();
        auth.dispose();
        theme.dispose();
        client.close();
        await tester.pump();
      },
    );
  }
}
