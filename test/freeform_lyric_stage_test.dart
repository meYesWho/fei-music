import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';
import 'package:kgka_music_hl/ui/widgets/draw_light_stage_background.dart';

void main() {
  test('stage window contains only the current and next line', () {
    expect(visibleLyricIndices(lineCount: 0, activeIndex: 0), isEmpty);
    expect(visibleLyricIndices(lineCount: 1, activeIndex: 0), [0]);
    expect(visibleLyricIndices(lineCount: 2, activeIndex: 0), [0, 1]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 0), [0, 1]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 3), [3, 4]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 5), [5]);
  });

  testWidgets(
    'stage shows two whole lines, seeks and follows forward and backward jumps',
    (tester) async {
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [
            for (var i = 0; i < 6; i++)
              LyricLine(
                start: Duration(seconds: i * 4),
                text: 'Line $i',
              ),
          ],
        ),
      );
      Duration? sought;
      await tester.pumpWidget(
        MaterialApp(
          home: FreeformLyricStage(
            controller: controller,
            onSeek: (value) => sought = value,
          ),
        ),
      );
      for (final active in [0, 3, 5, 1]) {
        controller.setProgress(Duration(seconds: active * 4));
        await tester.pump();
        expect(find.byType(Text).evaluate().length, active == 5 ? 1 : 2);
        expect(find.text('Line $active'), findsOneWidget);
        expect(find.text('Line ${active - 1}'), findsNothing);
        if (active < 5) {
          final current = tester.widget<Text>(find.text('Line $active'));
          final next = tester.widget<Text>(find.text('Line ${active + 1}'));
          expect(current.style!.fontSize, greaterThan(next.style!.fontSize!));
          await tester.tap(find.byKey(ValueKey('stage-line-${active + 1}')));
          expect(sought, Duration(seconds: (active + 1) * 4));
        }
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets('stage ignores word progress and retains both text paragraphs', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(
            start: Duration.zero,
            text: 'Current line',
            words: [
              LyricWord(
                text: 'Current ',
                start: Duration.zero,
                end: const Duration(milliseconds: 400),
              ),
              LyricWord(
                text: 'line',
                start: const Duration(milliseconds: 500),
                end: const Duration(seconds: 2),
              ),
            ],
          ),
          LyricLine(start: const Duration(seconds: 4), text: 'Next line'),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FreeformLyricStage(controller: controller, onSeek: (_) {}),
      ),
    );
    final current = tester.widget<Text>(find.text('Current line'));
    final next = tester.widget<Text>(find.text('Next line'));
    for (var i = 1; i <= 60; i++) {
      controller.setProgress(Duration(milliseconds: i * 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.widget<Text>(find.text('Current line')), same(current));
      expect(tester.widget<Text>(find.text('Next line')), same(next));
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    expect(find.byType(Wrap), findsNothing);
    expect(
      find.descendant(
        of: find.byType(FreeformLyricStage),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  for (final size in [
    const Size(240, 150),
    const Size(390, 680),
    const Size(760, 340),
  ]) {
    testWidgets('two long stage lines fit at $size with enlarged text', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = LyricController();
      final longText = List.filled(100, '歌词👨‍👩‍👧‍👦').join();
      controller.loadLyricModel(
        LyricModel(
          lines: [
            LyricLine(start: Duration.zero, text: longText),
            LyricLine(start: const Duration(seconds: 5), text: 'Next'),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: FreeformLyricStage(
              controller: controller,
              onSeek: (_) {},
              scale: 1.6,
              lineGap: 48,
            ),
          ),
        ),
      );
      expect(find.byType(Text).evaluate().length, 2);
      expect(tester.widget<Text>(find.text(longText)).maxLines, 1);
      final current = tester.getRect(
        find.byKey(const ValueKey('stage-line-0')),
      );
      final next = tester.getRect(find.byKey(const ValueKey('stage-line-1')));
      expect(current.bottom, lessThanOrEqualTo(next.top));
      expect(next.bottom, lessThanOrEqualTo(size.height));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }

  testWidgets('replacing lyrics and controllers updates the two-line stage', (
    tester,
  ) async {
    final first = LyricController();
    final second = LyricController();
    first.loadLyricModel(
      LyricModel(
        lines: [LyricLine(start: Duration.zero, text: 'First')],
      ),
    );
    second.loadLyricModel(
      LyricModel(
        lines: [LyricLine(start: Duration.zero, text: 'Second')],
      ),
    );
    Future<void> render(LyricController controller) => tester.pumpWidget(
      MaterialApp(
        home: FreeformLyricStage(controller: controller, onSeek: (_) {}),
      ),
    );
    await render(first);
    expect(find.text('First'), findsOneWidget);
    first.loadLyricModel(
      LyricModel(
        lines: [LyricLine(start: Duration.zero, text: 'Reloaded')],
      ),
    );
    await tester.pump();
    expect(find.text('Reloaded'), findsOneWidget);
    await render(second);
    expect(find.text('Reloaded'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    first.setProgress(const Duration(seconds: 10));
    await tester.pump();
    expect(find.text('Second'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    first.dispose();
    second.dispose();
  });

  test('both stage backgrounds keep paint work bounded on large screens', () {
    for (final painter in [
      const DrawLightStagePainter(phase: .4),
      const FreeformLyricAtmospherePainter(phase: .4),
    ]) {
      for (final size in [const Size(240, 150), const Size(3840, 2160)]) {
        final canvas = _StageBudgetCanvas();
        painter.paint(canvas, size);
        expect(canvas.operations, inInclusiveRange(1, 80));
        expect(canvas.layers, 0);
        expect(canvas.blurOperations, 0);
      }
    }
  });

  test('reduced stage motion stays bounded on unusually large canvases', () {
    final canvas = _StageBudgetCanvas();
    const DrawLightStageMotionPainter(
      reducedQuality: true,
    ).paint(canvas, const Size(8000, 8000));
    expect(canvas.operations, lessThanOrEqualTo(30));
  });

  testWidgets('batched slow frames reduce stage work and then stop motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: FreeformLyricStageBackground()),
    );
    final finder = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is FreeformLyricAtmospherePainter,
    );
    FreeformLyricAtmospherePainter painter() =>
        tester.widget<CustomPaint>(finder).painter!
            as FreeformLyricAtmospherePainter;
    void report(int count) {
      tester.binding.platformDispatcher.onReportTimings!(
        List.generate(
          count,
          (i) => FrameTiming(
            vsyncStart: i * 50000,
            buildStart: i * 50000,
            buildFinish: i * 50000 + 3000,
            rasterStart: i * 50000 + 3000,
            rasterFinish: i * 50000 + 35000,
            rasterFinishWallTime: i * 50000 + 35000,
          ),
        ),
      );
    }

    report(3);
    await tester.pump();
    expect(painter().reducedQuality, isTrue);
    final reduced = painter().phase;
    await tester.pump(const Duration(milliseconds: 120));
    expect(painter().phase, reduced);
    await tester.pump(const Duration(milliseconds: 10));
    expect(painter().phase, isNot(reduced));

    report(6);
    await tester.pump();
    expect(painter().reducedQuality, isTrue);
    final stopped = painter().phase;
    await tester.pump(const Duration(seconds: 2));
    expect(painter().phase, stopped);
    expect(tester.binding.hasScheduledFrame, isFalse);
    // Pausing/resuming must not restart animation after the emergency stop.
    await tester.pumpWidget(
      const MaterialApp(home: FreeformLyricStageBackground(isPlaying: false)),
    );
    await tester.pumpWidget(
      const MaterialApp(home: FreeformLyricStageBackground()),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(painter().phase, stopped);
    await tester.pumpWidget(const SizedBox());
    // Timing callbacks must have been removed when the stage is disposed.
    tester.binding.platformDispatcher.onReportTimings?.call([]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one timing batch does not skip reduced-quality motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: FreeformLyricStageBackground()),
    );
    final finder = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is FreeformLyricAtmospherePainter,
    );
    FreeformLyricAtmospherePainter painter() =>
        tester.widget<CustomPaint>(finder).painter!
            as FreeformLyricAtmospherePainter;
    tester.binding.platformDispatcher.onReportTimings!(
      List.generate(
        9,
        (i) => FrameTiming(
          vsyncStart: i * 50000,
          buildStart: i * 50000,
          buildFinish: i * 50000 + 3000,
          rasterStart: i * 50000 + 3000,
          rasterFinish: i * 50000 + 35000,
          rasterFinishWallTime: i * 50000 + 35000,
        ),
      ),
    );
    await tester.pump();
    expect(painter().reducedQuality, isTrue);
    final before = painter().phase;
    await tester.pump(const Duration(milliseconds: 125));
    expect(painter().phase, isNot(before));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('stage quality recovers only after sustained healthy frames', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: FreeformLyricStageBackground()),
    );
    final finder = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is FreeformLyricAtmospherePainter,
    );
    bool reduced() =>
        (tester.widget<CustomPaint>(finder).painter!
                as FreeformLyricAtmospherePainter)
            .reducedQuality;
    void report(
      int count, {
      required int work,
      required int step,
      int start = 0,
    }) {
      tester.binding.platformDispatcher.onReportTimings!(
        List.generate(count, (i) {
          final timestamp = start + i * step;
          return FrameTiming(
            vsyncStart: timestamp,
            buildStart: timestamp,
            buildFinish: timestamp + 1000,
            rasterStart: timestamp + 1000,
            rasterFinish: timestamp + work,
            rasterFinishWallTime: timestamp + work,
          );
        }),
      );
    }

    report(1, work: 35000, step: 50000);
    report(1, work: 4000, step: 50000);
    report(2, work: 35000, step: 50000);
    await tester.pump();
    expect(reduced(), isFalse, reason: 'Isolated slow frames must not degrade');
    report(1, work: 35000, step: 50000);
    await tester.pump();
    expect(reduced(), isTrue);

    report(60, work: 4000, step: 16000, start: 1000000);
    await tester.pump();
    expect(reduced(), isTrue, reason: 'A short burst must not restore quality');
    report(81, work: 4000, step: 125000, start: 2000000);
    await tester.pump();
    expect(reduced(), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('static stage paint is retained while the motion layer updates', (
    tester,
  ) async {
    var paints = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StageBackgroundCanvas(
          isPlaying: true,
          basePainterBuilder: () => _CountStagePaint(() => paints++),
          painterBuilder: (phase, reduced) => DrawLightStageMotionPainter(
            phase: phase,
            reducedQuality: reduced,
          ),
        ),
      ),
    );
    expect(paints, 1);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(paints, 1);
    await tester.binding.setSurfaceSize(const Size(600, 400));
    await tester.pump();
    expect(paints, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('stage atmosphere animates unless reduced motion is enabled', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(
            start: Duration.zero,
            end: const Duration(seconds: 4),
            text: 'A quiet light',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: const FreeformLyricStageBackground())),
    );
    final painterFinder = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter is FreeformLyricAtmospherePainter,
    );
    expect(painterFinder, findsOneWidget);
    final initial =
        tester.widget<CustomPaint>(painterFinder).painter!
            as FreeformLyricAtmospherePainter;
    await tester.pump(const Duration(seconds: 2));
    final animated =
        tester.widget<CustomPaint>(painterFinder).painter!
            as FreeformLyricAtmospherePainter;
    expect(animated.phase, isNot(initial.phase));

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(body: const FreeformLyricStageBackground()),
        ),
      ),
    );
    final reduced =
        tester.widget<CustomPaint>(painterFinder).painter!
            as FreeformLyricAtmospherePainter;
    await tester.pump(const Duration(seconds: 2));
    final frozen =
        tester.widget<CustomPaint>(painterFinder).painter!
            as FreeformLyricAtmospherePainter;
    expect(frozen.phase, reduced.phase);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('stage background limits updates and freezes with visibility', (
    tester,
  ) async {
    Future<void> render({bool playing = true, bool visible = true}) =>
        tester.pumpWidget(
          MaterialApp(
            home: TickerMode(
              enabled: visible,
              child: FreeformLyricStageBackground(isPlaying: playing),
            ),
          ),
        );
    double phase() =>
        (tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (widget) =>
                            widget is CustomPaint &&
                            widget.painter is FreeformLyricAtmospherePainter,
                      ),
                    )
                    .painter
                as FreeformLyricAtmospherePainter)
            .phase;

    await render();
    final initial = phase();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      expect(phase(), initial);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    await tester.pump(const Duration(milliseconds: 10));
    expect(phase(), isNot(initial));

    for (final state in [
      (playing: false, visible: true),
      (playing: true, visible: false),
    ]) {
      await render(playing: state.playing, visible: state.visible);
      final frozen = phase();
      await tester.pump(const Duration(seconds: 1));
      expect(phase(), frozen);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    await render();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final hidden = phase();
    await tester.pump(const Duration(seconds: 1));
    expect(phase(), hidden);
    expect(tester.binding.hasScheduledFrame, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 100));
    expect(phase(), isNot(hidden));
    await tester.pumpWidget(const SizedBox());
  });
}

class _CountStagePaint extends CustomPainter {
  _CountStagePaint(this.onPaint);
  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(covariant _CountStagePaint oldDelegate) => false;
}

class _StageBudgetCanvas implements Canvas {
  int operations = 0;
  int layers = 0;
  int blurOperations = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    operations++;
    if (invocation.memberName == #saveLayer) layers++;
    for (final argument in invocation.positionalArguments) {
      if (argument is Paint &&
          (argument.maskFilter != null || argument.imageFilter != null)) {
        blurOperations++;
      }
    }
    return null;
  }
}
