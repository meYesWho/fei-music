import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';

void main() {
  testWidgets('all four edge lyrics have distinct seekable slots', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          for (var i = 0; i < 8; i++)
            LyricLine(
              start: Duration(seconds: i * 4),
              text: 'Line $i',
            ),
        ],
      ),
    );
    Duration? sought;
    for (final active in [0, 7]) {
      controller.setProgress(Duration(seconds: active * 4));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 400,
              child: FreeformLyricStage(
                controller: controller,
                onSeek: (v) => sought = v,
                isPlaying: false,
                lineGap: 48,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final indices = visibleLyricIndices(lineCount: 8, activeIndex: active);
      final positions = <double>[];
      for (final i in indices) {
        final line = find.byKey(ValueKey('stage-line-$i'));
        positions.add(tester.getCenter(line).dy);
        await tester.tap(line);
        expect(sought, Duration(seconds: i * 4));
      }
      expect(positions.toSet().length, indices.length);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  for (final size in [
    const Size(240, 150),
    const Size(390, 680),
    const Size(760, 340),
  ]) {
    testWidgets('long stage lyrics fit and resume motion at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [
            LyricLine(
              start: Duration.zero,
              end: const Duration(seconds: 10),
              text: '可是时光匆匆转眼已经长大 Long lyrics 👨‍👩‍👧‍👦',
              translation: 'Time keeps moving forward',
            ),
            LyricLine(start: const Duration(seconds: 10), text: '就像候鸟离别了灯塔'),
          ],
        ),
      );
      Future<void> render(bool playing) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FreeformLyricStage(
              controller: controller,
              onSeek: (_) {},
              isPlaying: playing,
            ),
          ),
        ),
      );
      await render(true);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      await render(false);
      final glyph = find.byKey(const ValueKey('stage-active-glyph-0'));
      final paused = tester.getTopLeft(glyph);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getTopLeft(glyph), paused);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await render(true);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getTopLeft(glyph), isNot(paused));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }
  test('stage window contains at most four lines and fills song edges', () {
    expect(visibleLyricIndices(lineCount: 1, activeIndex: 0), [0]);
    expect(visibleLyricIndices(lineCount: 2, activeIndex: 0), [0, 1]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 0), [0, 1, 2, 3]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 3), [1, 2, 3, 4]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 5), [2, 3, 4, 5]);
  });

  testWidgets(
    'new stage lyrics visibly enter before settling and remain seekable',
    (tester) async {
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [
            for (var index = 0; index < 6; index++)
              LyricLine(
                start: Duration(seconds: index * 3),
                end: Duration(seconds: (index + 1) * 3),
                text: 'Stage $index',
              ),
          ],
        ),
      );
      Duration? sought;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FreeformLyricStage(
              controller: controller,
              onSeek: (value) => sought = value,
            ),
          ),
        ),
      );
      Finder line(String text) =>
          find.byKey(ValueKey('stage-line-${text.split(' ').last}'));
      double opacity(String text) => tester
          .widget<FadeTransition>(
            find
                .ancestor(of: line(text), matching: find.byType(FadeTransition))
                .first,
          )
          .opacity
          .value;
      expect(opacity('Stage 0'), lessThan(1));
      await tester.pump(const Duration(milliseconds: 240));
      expect(opacity('Stage 0'), greaterThan(0));
      expect(opacity('Stage 0'), lessThan(1));
      await tester.pump(const Duration(seconds: 1));
      expect(opacity('Stage 0'), 1);
      controller.setProgress(const Duration(seconds: 9));
      await tester.pump();
      expect(opacity('Stage 3'), lessThan(1));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(line('Stage 3'));
      expect(sought, const Duration(seconds: 9));
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets('active glyphs keep flowing independently after entrance', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(
            start: Duration.zero,
            end: const Duration(seconds: 4),
            text: 'LOVE',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FreeformLyricStage(controller: controller, onSeek: (_) {}),
        ),
      ),
    );
    final firstGlyph = find.byKey(const ValueKey('stage-active-glyph-0'));
    expect(firstGlyph, findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    final settledPosition = tester.getTopLeft(firstGlyph);
    final secondGlyph = find.byKey(const ValueKey('stage-active-glyph-1'));
    final secondPosition = tester.getTopLeft(secondGlyph);
    await tester.pump(const Duration(seconds: 1));
    expect(
      (tester.getTopLeft(firstGlyph) - settledPosition).distance,
      greaterThan(2),
    );
    expect(
      tester.getTopLeft(firstGlyph) - settledPosition,
      isNot(tester.getTopLeft(secondGlyph) - secondPosition),
    );
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('active glyph stays still while paused or reduced motion', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [LyricLine(start: Duration.zero, text: 'Still')],
      ),
    );
    final glyph = find.byKey(const ValueKey('stage-active-glyph-0'));
    Future<double> render({
      required bool isPlaying,
      bool reduced = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Scaffold(
              body: FreeformLyricStage(
                controller: controller,
                onSeek: (_) {},
                isPlaying: isPlaying,
              ),
            ),
          ),
        ),
      );
      expect(glyph, findsOneWidget);
      return tester.getTopLeft(glyph).dy;
    }

    for (final state in [
      (playing: false, reduced: false),
      (playing: true, reduced: true),
    ]) {
      final before = await render(
        isPlaying: state.playing,
        reduced: state.reduced,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getTopLeft(glyph).dy, before);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets(
    'lyrics do not paint a separate atmosphere inside their viewport',
    (tester) async {
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [LyricLine(start: Duration.zero, text: 'Stage')],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FreeformLyricStage(controller: controller, onSeek: (_) {}),
          ),
        ),
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter is FreeformLyricAtmospherePainter,
        ),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'line gap spreads stage lyrics without overflowing the viewport',
    (tester) async {
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [
            for (var index = 0; index < 4; index++)
              LyricLine(
                start: Duration(seconds: index * 3),
                text: 'Gap $index',
              ),
          ],
        ),
      );
      Finder line(int index) => find.byKey(ValueKey('stage-line-$index'));
      Future<void> render(double gap) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 400,
              child: FreeformLyricStage(
                controller: controller,
                onSeek: (_) {},
                isPlaying: false,
                lineGap: gap,
              ),
            ),
          ),
        ),
      );
      await render(0);
      final original =
          tester.getCenter(line(1)).dy - tester.getCenter(line(0)).dy;
      await render(48);
      final wider = tester.getCenter(line(1)).dy - tester.getCenter(line(0)).dy;
      expect(wider, greaterThan(original));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'paused and reduced-motion lyrics stay visible without scheduling animation',
    (tester) async {
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [LyricLine(start: Duration.zero, text: 'Still')],
        ),
      );
      for (final reduced in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(
                body: FreeformLyricStage(
                  controller: controller,
                  onSeek: (_) {},
                  isPlaying: reduced,
                ),
              ),
            ),
          ),
        );
        final fades = find.descendant(
          of: find.byType(FreeformLyricStage),
          matching: find.byType(FadeTransition),
        );
        expect(tester.widget<FadeTransition>(fades.first).opacity.value, 1);
        await tester.pump(const Duration(seconds: 1));
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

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
}
