import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart' as models;
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/ui/pages/player_page.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/lyrics_settings_page.dart';
import 'package:kgka_music_hl/ui/widgets/blurred_lyric_view.dart';
import 'package:kgka_music_hl/ui/widgets/settings_widgets.dart';
import 'package:kgka_music_hl/ui/widgets/player_artwork_background.dart';
import 'package:kgka_music_hl/ui/widgets/draw_light_stage_background.dart';
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';
import 'package:kgka_music_hl/ui/widgets/car_panel_lyrics.dart';

void main() {
  Future<PlayerController> createPlayer() async {
    final client = ApiClient(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(client.close);
    final player = PlayerController(MusicApi(client), MusicAudioHandler());
    await player.settingsRestored;
    return player;
  }

  testWidgets(
    'car stage uses three whole lines and resumes the standard renderer',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final player = await createPlayer();
      player.drawLightLyricsEnabled = true;
      player.lyrics = [
        for (var i = 0; i < 4; i++)
          models.LyricLine(
            time: Duration(seconds: i * 4),
            text: 'Car line $i',
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(home: CarPanelLyrics(player: player)),
      );
      expect(find.byType(FreeformLyricStage), findsOneWidget);
      expect(find.byType(BlurredLyricView), findsNothing);
      expect(find.text('Car line 0'), findsOneWidget);
      expect(find.text('Car line 1'), findsOneWidget);
      expect(find.text('Car line 2'), findsOneWidget);
      player.position = const Duration(seconds: 8);
      player.notifyListeners();
      await tester.pump();
      expect(find.text('Car line 1'), findsNothing);
      expect(find.text('Car line 2'), findsOneWidget);
      expect(find.text('Car line 3'), findsOneWidget);
      player.drawLightLyricsEnabled = false;
      player.notifyListeners();
      await tester.pump();
      expect(find.byType(FreeformLyricStage), findsNothing);
      expect(find.byType(BlurredLyricView), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    },
  );

  testWidgets('stage mode defaults off and persists independently of blur', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'settings.lyric_blur_enabled': true,
      'settings.lyric_switch_animation': 'lively',
    });
    final player = await createPlayer();
    expect(player.drawLightLyricsEnabled, isFalse);
    var notifications = 0;
    player.addListener(() => notifications++);
    await player.setDrawLightLyricsEnabled(true);
    expect(player.drawLightLyricsEnabled, isTrue);
    expect(player.lyricBlurEnabled, isTrue);
    expect(notifications, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('settings.draw_light_lyrics_enabled'), isTrue);
    await player.setDrawLightLyricsEnabled(true);
    expect(notifications, 1);
    player.dispose();
    final restored = await createPlayer();
    expect(restored.drawLightLyricsEnabled, isTrue);
    await restored.setDrawLightLyricsEnabled(false);
    expect(prefs.getBool('settings.draw_light_lyrics_enabled'), isFalse);
    expect(restored.lyricBlurEnabled, isTrue);
    restored.dispose();
    await tester.pump();
  });

  testWidgets('settings selects and reopens each persisted lyric style', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final player = await createPlayer();
    await tester.pumpWidget(
      MaterialApp(home: LyricsSettingsPage(player: player)),
    );
    await tester.pump();
    final styleEntry = find.ancestor(
      of: find.text('歌词样式'),
      matching: find.byType(SettingsTile),
    );
    expect(
      find.descendant(of: styleEntry, matching: find.text('标准')),
      findsOneWidget,
    );
    expect(find.text('歌词切换动画'), findsNothing);
    expect(find.text('柔和'), findsNothing);
    expect(find.text('灵动'), findsNothing);
    final prefs = await SharedPreferences.getInstance();

    Future<void> openStyle(bool selected) async {
      await tester.tap(find.text('歌词样式'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>))
            .groupValue,
        selected,
      );
      expect(find.text('原有歌词样式'), findsOneWidget);
      expect(find.text('当前句与下一句，简洁舞台歌词'), findsOneWidget);
    }

    await openStyle(false);
    await tester.tap(find.widgetWithText(RadioListTile<bool>, '舞台'));
    await tester.pumpAndSettle();
    expect(player.drawLightLyricsEnabled, isTrue);
    expect(prefs.getBool('settings.draw_light_lyrics_enabled'), isTrue);
    expect(
      find.descendant(of: styleEntry, matching: find.text('舞台')),
      findsOneWidget,
    );
    await openStyle(true);
    await tester.tap(find.widgetWithText(RadioListTile<bool>, '标准'));
    await tester.pumpAndSettle();
    expect(player.drawLightLyricsEnabled, isFalse);
    expect(prefs.getBool('settings.draw_light_lyrics_enabled'), isFalse);
    expect(player.lyricPlaybackControlsEnabled, isTrue);
    await openStyle(false);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(player.drawLightLyricsEnabled, isFalse);
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    final restored = await createPlayer();
    expect(restored.drawLightLyricsEnabled, isFalse);
    restored.dispose();
    await tester.pump();
  });

  testWidgets('lyric layout contains style and a draggable font control', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    final player = await createPlayer();
    final auth = AuthController(player.api, CacheService());
    player.restoreFromServerQueue(const [
      models.Song(
        id: 'test',
        hash: 'test',
        title: 'Test song',
        artist: 'Singer',
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerPage(player: player, auth: auth),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    expect(find.text('歌词样式'), findsNothing);
    expect(find.text('动态封面'), findsNothing);
    await tester.tap(find.text('歌词排版'));
    await tester.pumpAndSettle();
    expect(find.text('歌词样式'), findsOneWidget);
    final scale = find.byKey(const ValueKey('lyric-font-scale'));
    expect(scale, findsOneWidget);
    await tester.drag(scale, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(scale).value, greaterThan(1));
    expect(find.text('标准'), findsOneWidget);
    expect(player.drawLightLyricsEnabled, isFalse);
    expect(find.widgetWithText(ChoiceChip, '标准'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '舞台'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '舞台'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(player.drawLightLyricsEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
    final stage = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is FreeformLyricAtmospherePainter,
    );
    expect(stage, findsOneWidget);
    expect(tester.getSize(stage), const Size(400, 800));
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    auth.dispose();
    theme.dispose();
    await tester.pump();
  });

  testWidgets('stage renders current and next two synchronized lyric lines', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(760, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          for (var index = 0; index < 6; index++)
            LyricLine(
              start: Duration(seconds: index * 3),
              end: Duration(seconds: (index + 1) * 3),
              text: 'Stage line $index',
            ),
        ],
      ),
    );
    controller.setProgress(const Duration(seconds: 9));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FreeformLyricStage(controller: controller, onSeek: (_) {}),
        ),
      ),
    );
    await tester.pump();
    Finder lyricLine(int index) => find.byKey(ValueKey('stage-line-$index'));
    expect(lyricLine(1), findsNothing);
    expect(lyricLine(2), findsNothing);
    expect(lyricLine(3), findsOneWidget);
    expect(lyricLine(4), findsOneWidget);
    expect(lyricLine(5), findsOneWidget);
    expect(lyricLine(0), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets(
    'background defaults to standard and stage covers its full canvas',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PlayerArtworkBackground(song: null)),
      );
      Finder stage() => find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is DrawLightStagePainter,
      );
      expect(stage(), findsNothing);
      await tester.pumpWidget(
        const MaterialApp(
          home: PlayerArtworkBackground(song: null, drawLightEnabled: true),
        ),
      );
      expect(stage(), findsOneWidget);
      expect(
        tester.getSize(stage()),
        tester.view.physicalSize / tester.view.devicePixelRatio,
      );
      final first =
          tester.widget<CustomPaint>(stage()).painter as DrawLightStagePainter;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final second =
          tester.widget<CustomPaint>(stage()).painter as DrawLightStagePainter;
      expect(second.phase, isNot(first.phase));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const PlayerArtworkBackground(
              song: null,
              drawLightEnabled: true,
            ),
          ),
        ),
      );
      final reduced =
          tester.widget<CustomPaint>(stage()).painter as DrawLightStagePainter;
      await tester.pump(const Duration(seconds: 2));
      final frozen =
          tester.widget<CustomPaint>(stage()).painter as DrawLightStagePainter;
      expect(frozen.phase, reduced.phase);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final size in [
    const Size(390, 680),
    const Size(760, 340),
    const Size(240, 260),
  ]) {
    testWidgets(
      'stage renderer preserves timed lyrics, translation and tap at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = LyricController();
        controller.loadLyricModel(
          LyricModel(
            lines: [
              LyricLine(
                start: Duration.zero,
                end: const Duration(seconds: 3),
                text: 'Hello world',
                translation: '你好世界',
                words: [
                  LyricWord(
                    text: 'Hello ',
                    start: Duration.zero,
                    end: const Duration(seconds: 1),
                  ),
                  LyricWord(
                    text: 'world',
                    start: const Duration(seconds: 1),
                    end: const Duration(seconds: 3),
                  ),
                ],
              ),
              LyricLine(
                start: const Duration(seconds: 3),
                end: const Duration(seconds: 6),
                text: 'Next line',
                translation: '下一行',
              ),
            ],
          ),
        );
        Duration? tapped;
        controller.setOnTapLineCallback((position) => tapped = position);
        final style = LyricStyles.default1.copyWith(
          textStyle: const TextStyle(fontSize: 18, color: Colors.black),
          activeStyle: const TextStyle(fontSize: 24, color: Colors.black),
          translationStyle: const TextStyle(fontSize: 14, color: Colors.black),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          anchorPosition: .45,
          activeAnchorPosition: .45,
        );
        Future<void> showStage(bool enabled) async {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(size: size, disableAnimations: true),
                child: BlurredLyricView(
                  controller: controller,
                  style: style,
                  drawLightEnabled: enabled,
                  maxBlurSigma: 2,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
        }

        await showStage(false);
        final dynamic sourceState = tester.state(
          find.byKey(ObjectKey(controller)),
        );
        expect(sourceState.style.textStyle, style.textStyle);
        expect(sourceState.style.activeStyle, style.activeStyle);
        expect(sourceState.style.translationStyle, style.translationStyle);
        await showStage(true);
        controller.setProgress(const Duration(milliseconds: 1500));
        await tester.pump();
        expect(controller.activeIndexNotifiter.value, 0);
        expect(controller.lyricNotifier.value!.lines.first.translation, '你好世界');
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is DrawLightStagePainter,
          ),
          findsNothing,
        );
        final dynamic state = tester.state(find.byKey(ObjectKey(controller)));
        final rects = state.showLineRects as Map<int, Rect>;
        final visible = rects.entries.firstWhere(
          (entry) =>
              entry.value.center.dy > 0 && entry.value.center.dy < size.height,
        );
        await tester.tapAt(visible.value.center);
        await tester.pump();
        expect(tapped, isNotNull);
        controller.setProgress(const Duration(seconds: 4));
        await tester.pump();
        expect(controller.activeIndexNotifiter.value, 1);
        await showStage(false);
        final dynamic restoredState = tester.state(
          find.byKey(ObjectKey(controller)),
        );
        expect(restoredState.style.textStyle, style.textStyle);
        expect(restoredState.style.activeStyle, style.activeStyle);
        expect(restoredState.style.translationStyle, style.translationStyle);
        expect(
          restoredState.style.activeHighlightColor,
          style.activeHighlightColor,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is DrawLightStagePainter,
          ),
          findsNothing,
        );
        await showStage(true);
        expect(controller.progressNotifier.value, const Duration(seconds: 4));
        expect(controller.activeIndexNotifiter.value, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.pump();
      },
    );
  }
}
