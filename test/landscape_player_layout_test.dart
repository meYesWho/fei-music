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
import 'package:kgka_music_hl/ui/widgets/comment_bubble_icon.dart';
import 'package:kgka_music_hl/ui/widgets/toast.dart';

void main() {
  for (final scenario in [
    (size: const Size(900, 420), car: false, hasMv: true),
    (size: const Size(1280, 800), car: false, hasMv: true),
    (size: const Size(800, 1280), car: false, hasMv: true),
    (size: const Size(600, 960), car: false, hasMv: true),
    (size: const Size(800, 1280), car: false, hasMv: false),
    (size: const Size(1280, 600), car: true, hasMv: true),
    (size: const Size(800, 320), car: true, hasMv: true),
    (size: const Size(500, 320), car: false, hasMv: true),
  ]) {
    testWidgets(
      'player actions fit ${scenario.size}, car=${scenario.car}, MV=${scenario.hasMv}',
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
          client: MockClient((request) async {
            if (request.url.path.endsWith('/search')) {
              return http.Response('{"songs":[]}', 200);
            }
            return http.Response('{}', 200);
          }),
        );
        final player = PlayerController(MusicApi(client), MusicAudioHandler());
        await player.settingsRestored;
        final auth = AuthController(player.api, CacheService());
        player.restoreFromServerQueue([
          Song(
            id: 'layout',
            hash: 'layout',
            title: 'Cover layout',
            artist: 'Artist',
            mvHash: scenario.hasMv ? 'layout-mv' : null,
          ),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: Toast.navigatorKey,
            home: PlayerPage(player: player, auth: auth),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('HQ'), findsOneWidget);
        final mv = find.byTooltip('播放 MV');
        final tablet = scenario.size.shortestSide >= 600 && !scenario.car;
        expect(mv.hitTestable(), findsOneWidget);
        expect(find.byTooltip('下载歌曲'), findsNothing);
        final comments = find.byTooltip('查看评论');
        expect(
          find.descendant(
            of: comments,
            matching: find.byType(CommentBubbleIcon),
          ),
          findsOneWidget,
        );
        final mvCenter = tester.getCenter(mv);
        final commentCenter = tester.getCenter(comments);
        if ((mvCenter.dy - commentCenter.dy).abs() < 1) {
          expect(mvCenter.dx, lessThan(commentCenter.dx));
        } else {
          expect(mvCenter.dy, lessThan(commentCenter.dy));
        }
        if (tablet) {
          final actionTooltips = [
            '播放伴奏',
            '添加到歌单',
            '当前音质：高品质，点击切换',
            '歌词显示与字体设置',
            '播放 MV',
            '查看评论',
          ];
          Rect? previous;
          for (final tooltip in actionTooltips) {
            final action = find.byTooltip(tooltip);
            expect(action.hitTestable(), findsOneWidget);
            final rect = tester.getRect(action);
            expect(rect.width, greaterThanOrEqualTo(44));
            expect(rect.height, greaterThanOrEqualTo(48));
            if (previous != null) {
              expect(rect.center.dy, closeTo(previous.center.dy, .5));
              expect(rect.left, greaterThanOrEqualTo(previous.right - .5));
            }
            previous = rect;
          }
          if (!scenario.hasMv) {
            await tester.tap(mv);
            await tester.pumpAndSettle();
            expect(find.text('当前歌曲暂无可用 MV'), findsOneWidget);
            await tester.pump(const Duration(seconds: 2));
            await tester.pumpAndSettle();
          }
        }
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
        for (final tooltip in ['添加到歌单', '歌词显示与字体设置']) {
          final action = find.byTooltip(tooltip);
          expect(action, findsOneWidget);
          final icon = find
              .descendant(of: action, matching: find.byType(Icon))
              .first;
          expect(IconTheme.of(tester.element(icon)).color, Colors.white70);
          expect(
            tester.getSize(action).shortestSide,
            greaterThanOrEqualTo(tablet ? 44 : 48),
          );
          expect(action.hitTestable(), findsOneWidget);
        }
        if (scenario.size == const Size(1280, 600)) {
          final actionRects = [
            for (final tooltip in [
              '添加到歌单',
              '当前音质：高品质，点击切换',
              '歌词显示与字体设置',
              '播放 MV',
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
        await tester.tap(more);
        await tester.pumpAndSettle();
        final download = find.text('下载歌曲').hitTestable();
        expect(download, findsOneWidget);
        await tester.tap(download);
        await tester.pumpAndSettle();
        expect(find.text('下载服务正在准备，请稍后重试'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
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
