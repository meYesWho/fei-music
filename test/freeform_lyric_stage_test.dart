import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';

void main() {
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
      Finder line(String text) => find.byWidgetPredicate(
        (widget) => widget is RichText && widget.text.toPlainText() == text,
      );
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

  testWidgets('active lyric keeps bouncing while playback continues', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(
            start: Duration.zero,
            end: const Duration(seconds: 4),
            text: 'Bounce',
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
    final bounce = find.byKey(const ValueKey('stage-active-bounce'));
    double yOffset() =>
        tester.widget<Transform>(bounce).transform.getTranslation().y;
    await tester.pump(const Duration(seconds: 1));
    final first = yOffset();
    await tester.pump(const Duration(milliseconds: 250));
    final second = yOffset();
    await tester.pump(const Duration(milliseconds: 250));
    final third = yOffset();
    expect(first, isNot(second));
    expect(second, isNot(third));
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('active lyric stops bouncing while paused or reduced motion', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [LyricLine(start: Duration.zero, text: 'Still')],
      ),
    );
    final bounce = find.byKey(const ValueKey('stage-active-bounce'));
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
      return tester.widget<Transform>(bounce).transform.getTranslation().y;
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
      expect(
        tester.widget<Transform>(bounce).transform.getTranslation().y,
        before,
      );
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
      Finder line(String text) => find.byWidgetPredicate(
        (widget) => widget is RichText && widget.text.toPlainText() == text,
      );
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
          tester.getCenter(line('Gap 1')).dy -
          tester.getCenter(line('Gap 0')).dy;
      await render(48);
      final wider =
          tester.getCenter(line('Gap 1')).dy -
          tester.getCenter(line('Gap 0')).dy;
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
