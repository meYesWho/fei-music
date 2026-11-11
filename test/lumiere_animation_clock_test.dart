import 'dart:ui' show FrameTiming;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart' as models;
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';
import 'package:kgka_music_hl/ui/widgets/lumiere_stage_scene.dart';

class _Player extends ChangeNotifier implements PlayerController {
  @override
  bool drawLightLyricsEnabled = true;
  @override
  bool isPlaying = true;
  @override
  bool get isScrubbing => false;
  @override
  models.Song? get currentSong => null;
  @override
  List<models.LyricLine> get lyrics => const [];
  @override
  final positionNotifier = ValueNotifier(Duration.zero);
  @override
  Duration smoothPosition = Duration.zero;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  void dispose() {
    positionNotifier.dispose();
    super.dispose();
  }
}

void main() {
  for (final hz in [60.0, 90.0, 120.0]) {
    testWidgets('stage adapts detail to a ${hz}Hz display', (tester) async {
      tester.view.display.refreshRate = hz;
      addTearDown(tester.view.display.resetRefreshRate);
      final player = _Player();
      late LumiereStageClock clock;
      await tester.pumpWidget(
        MaterialApp(
          home: LumiereStageScope(
            player: player,
            child: Builder(
              builder: (context) {
                clock = LumiereStageScope.maybeOf(context)!;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      final budget = (1000000 / hz).round();
      tester.binding.platformDispatcher.onReportTimings!(
        List.generate(4, (i) {
          final start = i * budget;
          final finish = start + 2000 + (budget * 1.2).round();
          return FrameTiming(
            vsyncStart: start,
            buildStart: start,
            buildFinish: start + 2000,
            rasterStart: start + 2000,
            rasterFinish: finish,
            rasterFinishWallTime: finish,
          );
        }),
      );
      expect(clock.reducedQuality, isTrue);
      // Lower detail must not lower animation sampling frequency.
      var samples = 0;
      clock.addListener(() => samples++);
      await tester.pump(Duration(microseconds: budget));
      await tester.pump(Duration(microseconds: budget));
      expect(samples, 2);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    });
  }

  for (final reduced in [false, true]) {
    testWidgets('stage samples every display frame (reduced: $reduced)', (
      tester,
    ) async {
      final player = _Player();
      late LumiereStageClock clock;
      await tester.pumpWidget(
        MaterialApp(
          home: TickerMode(
            enabled: true,
            child: LumiereStageScope(
              player: player,
              child: Builder(
                builder: (context) {
                  clock = LumiereStageScope.maybeOf(context)!;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      clock.reducedQuality = reduced;
      player.notifyListeners();
      await tester.pump();
      var samples = 0;
      clock.addListener(() => samples++);
      for (var i = 1; i <= 5; i++) {
        player.smoothPosition = Duration(milliseconds: i * 16);
        await tester.pump(const Duration(milliseconds: 16));
        expect(clock.time, closeTo(i * .016, .000001));
      }
      expect(samples, 5);
      player.isPlaying = false;
      player.notifyListeners();
      final paused = samples;
      await tester.pump(const Duration(seconds: 1));
      expect(samples, paused);
      expect(tester.binding.hasScheduledFrame, isFalse);
      player.isPlaying = true;
      player.notifyListeners();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final hidden = samples;
      await tester.pump(const Duration(seconds: 1));
      expect(samples, hidden);
      expect(tester.binding.hasScheduledFrame, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(samples, greaterThan(hidden));
      // TickerMode changes must mute and resume without player notifications.
      final scope = tester.widget<LumiereStageScope>(
        find.byType(LumiereStageScope),
      );
      await tester.pumpWidget(
        MaterialApp(home: TickerMode(enabled: false, child: scope)),
      );
      final invisible = samples;
      await tester.pump(const Duration(seconds: 1));
      expect(samples, invisible);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(
        MaterialApp(home: TickerMode(enabled: true, child: scope)),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(samples, greaterThan(invisible));
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    });
  }

  testWidgets(
    'glyph motion uses the shared clock between lyric progress events',
    (tester) async {
      final player = _Player();
      final lyrics = LyricController()
        ..loadLyricModel(
          LyricModel(
            lines: [
              LyricLine(
                start: Duration.zero,
                end: const Duration(seconds: 10),
                text: '绘光歌词',
              ),
            ],
          ),
        );
      late LumiereStageClock clock;
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: LumiereStageScope(
            player: player,
            child: Builder(
              builder: (context) {
                clock = LumiereStageScope.maybeOf(context)!;
                return RepaintBoundary(
                  key: key,
                  child: FreeformLyricStage(controller: lyrics, onSeek: (_) {}),
                );
              },
            ),
          ),
        ),
      );
      // No changing light field: any changed pixels must come from glyph time.
      clock.still = true;
      player.smoothPosition = const Duration(seconds: 1);
      clock.refresh(1);
      await tester.pump();
      Future<List<int>> capture() async => (await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = await image.toByteData();
        image.dispose();
        return bytes!.buffer.asUint8List();
      }))!;
      final before = await capture();
      player.smoothPosition = const Duration(seconds: 2);
      clock.refresh(2);
      await tester.pump();
      expect(lyrics.progressNotifier.value, Duration.zero);
      expect(listEquals(before, await capture()), isFalse);
      await tester.pumpWidget(const SizedBox());
      lyrics.dispose();
      player.dispose();
    },
  );
}
