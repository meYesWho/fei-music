import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_lyric/render/lyric_painter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart' as models;
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/player_page.dart';
import 'package:kgka_music_hl/ui/widgets/blurred_lyric_view.dart';

LyricModel _lyrics(String prefix, [int count = 6]) => LyricModel(
  lines: [
    for (var i = 0; i < count; i++)
      LyricLine(
        start: Duration(seconds: i * 3),
        end: Duration(seconds: (i + 1) * 3),
        text: '$prefix $i',
      ),
  ],
);

void main() {
  LyricPainter painter(WidgetTester tester) => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(BlurredLyricView),
          matching: find.byType(CustomPaint),
        ),
      )
      .map((widget) => widget.painter)
      .whereType<LyricPainter>()
      .single;

  testWidgets(
    'lyric page shows MV before comments and clears it on song change',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      var searches = 0;
      final client = ApiClient(
        client: MockClient((request) async {
          if (request.url.path == '/search') searches++;
          return http.Response('[]', 200);
        }),
      );
      final api = MusicApi(client);
      final player = PlayerController(api, MusicAudioHandler());
      await player.settingsRestored;
      final auth = AuthController(api, CacheService());
      player.restoreFromServerQueue(const [
        models.Song(
          id: 'first',
          hash: 'first',
          title: 'First',
          artist: 'Singer',
          mvId: 'video',
          mvHash: 'video-hash',
        ),
      ]);
      player.lyrics = const [
        models.LyricLine(time: Duration.zero, text: 'First lyric'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(player: player, auth: auth, initialPage: 1),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0:00'), findsNothing);
      expect(find.text('00:00'), findsNothing);
      final slider = find.byType(Slider).first;
      expect(tester.getSize(slider).height, greaterThanOrEqualTo(48));
      expect(
        SliderTheme.of(tester.element(slider)).trackHeight,
        greaterThanOrEqualTo(5),
      );
      expect(tester.getSize(find.byTooltip('上一首')).shortestSide, 56);
      expect(tester.getSize(find.byTooltip('下一首')).shortestSide, 56);
      expect(find.byTooltip('播放 MV'), findsOneWidget);
      expect(
        tester.getCenter(find.byTooltip('播放 MV')).dx,
        lessThan(tester.getCenter(find.byTooltip('查看评论')).dx),
      );
      final mvRect = tester.getRect(find.byTooltip('播放 MV'));
      final commentRect = tester.getRect(find.byTooltip('查看评论'));
      expect(commentRect.left - mvRect.right, closeTo(0, .1));
      expect(mvRect.width, greaterThanOrEqualTo(48));
      expect(commentRect.width, greaterThanOrEqualTo(48));
      final before = searches;
      for (var i = 0; i < 5; i++) {
        player.positionNotifier.value = Duration(seconds: i);
        await tester.pump();
      }
      expect(
        searches,
        before,
        reason: 'Progress updates must not repeat MV lookups',
      );
      player.currentSong = const models.Song(
        id: 'second',
        hash: 'second',
        title: 'Second',
        artist: 'Singer',
      );
      player.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byTooltip('播放 MV'), findsNothing);
      expect(find.byTooltip('查看评论'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
      auth.dispose();
      theme.dispose();
      client.close();
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'phone lyrics stay visible across asynchronous songs on $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final theme = ThemeController();
        final client = ApiClient(
          client: MockClient((_) async => http.Response('{}', 200)),
        );
        final api = MusicApi(client);
        final player = PlayerController(api, MusicAudioHandler());
        await player.settingsRestored;
        final auth = AuthController(api, CacheService());
        const first = models.Song(
          id: 'first',
          hash: 'first',
          title: 'First',
          artist: 'Singer',
        );
        player.restoreFromServerQueue(const [first]);
        player.lyrics = const [
          models.LyricLine(time: Duration.zero, text: 'First lyric'),
        ];
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: PlayerPage(player: player, auth: auth),
          ),
        );
        await tester.pump();
        final pager = tester.widget<PageView>(find.byType(PageView));
        pager.controller!.jumpToPage(1);
        await tester.pumpAndSettle();
        for (var i = 0; i < 8; i++) {
          // A drag that has not yet auto-resumed must belong only to its song.
          final previousController = tester
              .widget<BlurredLyricView>(find.byType(BlurredLyricView))
              .controller;
          await tester.drag(
            find.byType(BlurredLyricView),
            const Offset(0, -40),
          );
          await tester.pump();
          expect(previousController.isSelectingNotifier.value, isTrue);
          if (i == 4) {
            pager.controller!.jumpToPage(0);
            await tester.pumpAndSettle();
          }
          player.currentSong = models.Song(
            id: '$i',
            hash: '$i',
            title: 'Track $i',
            artist: 'Singer',
          );
          player.isPreparing = true;
          player.lyrics = const [];
          player.notifyListeners();
          if (i.isEven) await tester.pump();
          player.lyrics = [
            models.LyricLine(time: Duration.zero, text: 'New lyric $i'),
          ];
          player.isPreparing = false;
          player.position = Duration.zero;
          player.notifyListeners();
          await tester.pump();
          if (i == 4) {
            pager.controller!.jumpToPage(1);
            await tester.pumpAndSettle();
          }
          await tester.pump(const Duration(milliseconds: 600));
          final paints = tester
              .widgetList<CustomPaint>(
                find.descendant(
                  of: find.byType(BlurredLyricView),
                  matching: find.byType(CustomPaint),
                ),
              )
              .map((widget) => widget.painter)
              .whereType<LyricPainter>();
          expect(
            paints,
            isNotEmpty,
            reason: 'the visible phone lyric renderer must exist',
          );
          expect(paints.single.layout.metrics.first.line.text, 'New lyric $i');
          expect(
            tester
                .widget<BlurredLyricView>(find.byType(BlurredLyricView))
                .controller
                .isSelectingNotifier
                .value,
            isFalse,
            reason: 'new songs must not retain the preceding lyric drag',
          );
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
        player.dispose();
        auth.dispose();
        theme.dispose();
        client.close();
        await tester.pump();
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets(
    'new lyrics paint after an old source ends without reopening the view',
    (tester) async {
      final controller = LyricController()
        ..loadLyricModel(_lyrics('First', 40));
      controller.setProgress(const Duration(seconds: 115));
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 390,
            height: 500,
            child: BlurredLyricView(controller: controller),
          ),
        ),
      );
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        controller.loadLyricModel(_lyrics('Track $i', i.isEven ? 3 : 30));
        controller.setProgress(Duration.zero);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        final result = painter(tester);
        expect(result.layout.metrics.first.line.text, 'Track $i 0');
        expect(result.playIndex, 0);
        expect(result.scrollY, lessThan(result.layout.viewSize.height));
        expect(tester.takeException(), isNull);
        controller.setProgress(const Duration(seconds: 88));
        await tester.pump(const Duration(milliseconds: 600));
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets('a reused lyric view listens to the replacement controller', (
    tester,
  ) async {
    final old = LyricController()..loadLyricModel(_lyrics('Old'));
    final next = LyricController()..loadLyricModel(_lyrics('Next'));
    Future<void> render(LyricController controller) => tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 390,
          height: 500,
          child: BlurredLyricView(controller: controller),
        ),
      ),
    );
    await render(old);
    await tester.pump();
    await render(next);
    next.loadLyricModel(_lyrics('Latest'));
    await tester.pump();
    expect(painter(tester).layout.metrics.first.line.text, 'Latest 0');
    old.loadLyricModel(_lyrics('Stale'));
    await tester.pump();
    expect(painter(tester).layout.metrics.first.line.text, 'Latest 0');
    await tester.pumpWidget(const SizedBox());
    old.dispose();
    next.dispose();
  });
}
