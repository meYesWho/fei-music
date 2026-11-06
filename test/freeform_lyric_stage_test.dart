import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';
import 'package:kgka_music_hl/ui/widgets/draw_light_stage_background.dart';

void main() {
  testWidgets('both complete sentences fit without hiding the sung letters', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = LyricController();
    const current = 'ABCDEFGHIJK';
    const next = 'Next sentence is completely visible';
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(start: Duration.zero, text: current),
          LyricLine(start: const Duration(seconds: 5), text: next),
        ],
      ),
    );
    for (final scaler in [
      TextScaler.noScaling,
      const _StageNonlinearTextScaler(),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: scaler),
            child: FreeformLyricStage(
              controller: controller,
              onSeek: (_) {},
              isPlaying: false,
            ),
          ),
        ),
      );
      for (final text in [current, next]) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.text(text), matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(tester.getRect(find.text(text)).width, lessThanOrEqualTo(342));
      }
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets(
    'glyph light stops in background and resumes within the same letter',
    (tester) async {
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [
            LyricLine(
              start: Duration.zero,
              end: const Duration(seconds: 10),
              text: 'AB',
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: FreeformLyricStage(controller: controller, onSeek: (_) {}),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      controller.setProgress(const Duration(seconds: 1));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      Future<List<int>> capture() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('stage-karaoke-boundary')),
        );
        return (await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData();
          image.dispose();
          return bytes!.buffer.asUint8List();
        }))!;
      }

      final hidden = await capture();
      controller.setProgress(const Duration(seconds: 2));
      await tester.pump();
      expect(listEquals(await capture(), hidden), isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(listEquals(await capture(), hidden), isFalse);
      expect(
        tester.widget<Text>(find.text('AB')).textSpan!.toPlainText(),
        'AB',
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets('glyph light moves within a letter without rebuilding text', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(
            start: Duration.zero,
            end: const Duration(seconds: 4),
            text: 'AB',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FreeformLyricStage(controller: controller, onSeek: (_) {}),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final text = tester.widget<Text>(find.text('AB'));
    final light = find.byKey(const ValueKey('stage-karaoke-light'));
    expect(light, findsOneWidget);
    Future<List<int>> capture() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('stage-karaoke-boundary')),
      );
      return (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData();
        image.dispose();
        return bytes!.buffer.asUint8List();
      }))!;
    }

    controller.setProgress(const Duration(milliseconds: 200));
    await tester.pump();
    final first = await capture();
    controller.setProgress(const Duration(milliseconds: 1400));
    await tester.pump();
    final second = await capture();
    expect(listEquals(second, first), isFalse);
    expect(tester.widget<Text>(find.text('AB')), same(text));
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('glyph sparkle settles and stops while hidden or paused', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(
            start: Duration.zero,
            end: const Duration(seconds: 8),
            text: 'ABCD',
          ),
        ],
      ),
    );
    Future<void> render({
      bool playing = true,
      bool visible = true,
      bool reduced = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: TickerMode(
            enabled: visible,
            child: FreeformLyricStage(
              controller: controller,
              onSeek: (_) {},
              isPlaying: playing,
            ),
          ),
        ),
      ),
    );
    await render();
    await tester.pump(const Duration(seconds: 1));
    controller.setProgress(const Duration(milliseconds: 1900));
    await tester.pump();
    controller.setProgress(const Duration(milliseconds: 2010));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.binding.hasScheduledFrame, isFalse);
    for (final mode in ['paused', 'hidden', 'reduced']) {
      await render(
        playing: mode != 'paused',
        visible: mode != 'hidden',
        reduced: mode == 'reduced',
      );
      controller.setProgress(const Duration(milliseconds: 3900));
      await tester.pump();
      controller.setProgress(const Duration(milliseconds: 4010));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  for (final timing in ['line only', 'overlapping words', 'mismatched words']) {
    testWidgets('karaoke estimates glyph timing for $timing', (tester) async {
      final controller = LyricController();
      controller.loadLyricModel(
        LyricModel(
          lines: [
            LyricLine(
              start: const Duration(seconds: 1),
              text: '为你唱歌',
              words: timing == 'line only'
                  ? null
                  : timing == 'overlapping words'
                  ? [
                      LyricWord(
                        text: '为你',
                        start: const Duration(seconds: 1),
                        end: const Duration(seconds: 6),
                      ),
                      LyricWord(
                        text: '唱歌',
                        start: const Duration(seconds: 5),
                        end: const Duration(seconds: 9),
                      ),
                    ]
                  : [
                      LyricWord(
                        text: '不同的文字',
                        start: const Duration(seconds: 1),
                        end: const Duration(seconds: 9),
                      ),
                    ],
            ),
            LyricLine(start: const Duration(seconds: 9), text: 'Next'),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: FreeformLyricStage(
            controller: controller,
            onSeek: (_) {},
            isPlaying: false,
          ),
        ),
      );
      String highlighted(Color color) =>
          (tester.widget<Text>(find.text('为你唱歌')).textSpan! as TextSpan)
              .children!
              .whereType<TextSpan>()
              .where((span) => span.style?.color == color)
              .map((span) => span.text ?? '')
              .join();
      expect(highlighted(const Color(0xFF76F5FF)), isEmpty);
      controller.setProgress(const Duration(milliseconds: 4100));
      await tester.pump();
      expect(highlighted(const Color(0xFF76F5FF)), '你');
      expect(highlighted(const Color(0xFFF4FAFF)), '为');
      controller.setProgress(const Duration(milliseconds: 7100));
      await tester.pump();
      expect(highlighted(const Color(0xFF76F5FF)), '歌');
      expect(highlighted(const Color(0xFFF4FAFF)), '为你唱');
      expect(find.text('Next'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }

  testWidgets('reloaded lyric offset updates glyph timing while paused', (
    tester,
  ) async {
    final controller = LyricController();
    LyricModel model({String offset = '0'}) => LyricModel(
      tags: {'offset': offset},
      lines: [
        LyricLine(
          start: Duration.zero,
          end: const Duration(seconds: 4),
          text: 'ABCD',
        ),
      ],
    );
    controller.loadLyricModel(model());
    controller.setProgress(const Duration(milliseconds: 500));
    await tester.pumpWidget(
      MaterialApp(
        home: FreeformLyricStage(
          controller: controller,
          onSeek: (_) {},
          isPlaying: false,
        ),
      ),
    );
    String active() =>
        (tester.widget<Text>(find.text('ABCD')).textSpan! as TextSpan).children!
            .whereType<TextSpan>()
            .singleWhere((span) => span.style?.color == const Color(0xFF76F5FF))
            .text!;
    expect(active(), 'A');
    controller.loadLyricModel(model(offset: '1000'));
    await tester.pump();
    expect(active(), 'B');
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets(
    'karaoke highlights individual graphemes, gaps and backward seeks',
    (tester) async {
      final controller = LyricController();
      const family = '👨‍👩‍👧‍👦';
      controller.loadLyricModel(
        LyricModel(
          lines: [
            LyricLine(
              start: Duration.zero,
              end: const Duration(seconds: 6),
              text: 'AB${family}CD',
              words: [
                LyricWord(
                  text: 'AB',
                  start: Duration.zero,
                  end: const Duration(seconds: 2),
                ),
                LyricWord(
                  text: family,
                  start: const Duration(seconds: 3),
                  end: const Duration(seconds: 4),
                ),
                LyricWord(
                  text: 'CD',
                  start: const Duration(seconds: 4),
                  end: const Duration(seconds: 6),
                ),
              ],
            ),
            LyricLine(start: const Duration(seconds: 6), text: 'Next'),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: FreeformLyricStage(
            controller: controller,
            onSeek: (_) {},
            isPlaying: false,
          ),
        ),
      );
      Text paragraph() => tester.widget<Text>(find.text('AB${family}CD'));
      String textWithColor(Color color) {
        final span = paragraph().textSpan;
        expect(span, isA<TextSpan>());
        return (span! as TextSpan).children!
            .whereType<TextSpan>()
            .where((part) => part.style?.color == color)
            .map((part) => part.text ?? '')
            .join();
      }

      const active = Color(0xFF76F5FF);
      const completed = Color(0xFFF4FAFF);
      expect(textWithColor(active), 'A');
      for (final sample in [
        (milliseconds: 1100, text: 'B', done: 'A'),
        (milliseconds: 2500, text: '', done: 'AB'),
        (milliseconds: 3500, text: family, done: 'AB'),
        (milliseconds: 4500, text: 'C', done: 'AB$family'),
        (milliseconds: 5200, text: 'D', done: 'AB${family}C'),
        (milliseconds: 1100, text: 'B', done: 'A'),
      ]) {
        controller.setProgress(Duration(milliseconds: sample.milliseconds));
        await tester.pump();
        expect(textWithColor(active), sample.text);
        expect(textWithColor(completed), sample.done);
        expect(find.byType(Text).evaluate().length, 2);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
      controller.lyricOffset = 1000;
      controller.setProgress(const Duration(milliseconds: 100));
      await tester.pump();
      expect(textWithColor(active), 'B');
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
  testWidgets('current line enters visibly once without rebuilding its text', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [
          LyricLine(start: Duration.zero, text: 'Current'),
          LyricLine(start: const Duration(seconds: 4), text: 'Next'),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FreeformLyricStage(controller: controller, onSeek: (_) {}),
      ),
    );
    final scale = find.byKey(const ValueKey('stage-current-scale'));
    expect(scale, findsOneWidget);
    final text = tester.widget<Text>(find.text('Current'));
    final initial = tester.widget<ScaleTransition>(scale).scale.value;
    expect(initial, lessThan(1));
    await tester.pump(const Duration(milliseconds: 180));
    expect(
      tester.widget<ScaleTransition>(scale).scale.value,
      greaterThan(initial),
    );
    expect(tester.widget<Text>(find.text('Current')), same(text));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<ScaleTransition>(scale).scale.value, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
    controller.setProgress(const Duration(milliseconds: 10));
    await tester.pump();
    expect(tester.widget<ScaleTransition>(scale).scale.value, 1);
    expect(tester.widget<Text>(find.text('Current')), same(text));
    controller.setProgress(const Duration(seconds: 4));
    await tester.pump();
    expect(tester.widget<ScaleTransition>(scale).scale.value, lessThan(1));
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('current line is visible and still when effects are disabled', (
    tester,
  ) async {
    final controller = LyricController();
    controller.loadLyricModel(
      LyricModel(
        lines: [LyricLine(start: Duration.zero, text: 'Current')],
      ),
    );
    for (final state in [
      (playing: false, visible: true, reduced: false),
      (playing: true, visible: false, reduced: false),
      (playing: true, visible: true, reduced: true),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: state.reduced),
            child: TickerMode(
              enabled: state.visible,
              child: FreeformLyricStage(
                controller: controller,
                onSeek: (_) {},
                isPlaying: state.playing,
              ),
            ),
          ),
        ),
      );
      final scale = tester.widget<ScaleTransition>(
        find.byKey(const ValueKey('stage-current-scale')),
      );
      expect(scale.scale.value, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  test('stage window contains the current line and next two lines', () {
    expect(visibleLyricIndices(lineCount: 0, activeIndex: 0), isEmpty);
    expect(visibleLyricIndices(lineCount: 1, activeIndex: 0), [0]);
    expect(visibleLyricIndices(lineCount: 2, activeIndex: 0), [0, 1]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 0), [0, 1, 2]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 3), [3, 4, 5]);
    expect(visibleLyricIndices(lineCount: 6, activeIndex: 5), [5]);
  });

  testWidgets(
    'stage shows current and next two lines, seeks and follows jumps',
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
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(Text).evaluate().length, active == 5 ? 1 : 3);
        expect(find.text('Line $active'), findsOneWidget);
        expect(find.text('Line ${active - 1}'), findsNothing);
        if (active < 5) {
          final current = tester.widget<Text>(find.text('Line $active'));
          final next = tester.widget<Text>(find.text('Line ${active + 1}'));
          final following = tester.widget<Text>(
            find.text('Line ${active + 2}'),
          );
          expect(current.style!.fontSize, greaterThan(next.style!.fontSize!));
          expect(next.style!.fontSize, greaterThan(following.style!.fontSize!));
          for (final target in [active + 1, active + 2]) {
            await tester.tap(find.byKey(ValueKey('stage-line-$target')));
            expect(sought, Duration(seconds: target * 4));
          }
        }
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'stage retains visible paragraphs while glyph highlight is unchanged',
    (tester) async {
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
      await tester.pump(const Duration(seconds: 1));
      final current = tester.widget<Text>(find.text('Current line'));
      final next = tester.widget<Text>(find.text('Next line'));
      for (var i = 1; i <= 60; i++) {
        controller.setProgress(Duration(microseconds: 10000 + i * 100));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.widget<Text>(find.text('Current line')), same(current));
        expect(tester.widget<Text>(find.text('Next line')), same(next));
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
      expect(find.byType(Wrap), findsNothing);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  for (final size in [
    const Size(240, 150),
    const Size(390, 680),
    const Size(760, 340),
  ]) {
    testWidgets('three stage lines fit at $size with enlarged text', (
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
            LyricLine(start: const Duration(seconds: 10), text: 'After next'),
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
      expect(find.byType(Text).evaluate().length, 3);
      expect(tester.widget<Text>(find.text(longText)).maxLines, 1);
      final current = tester.getRect(
        find.byKey(const ValueKey('stage-line-0')),
      );
      final next = tester.getRect(find.byKey(const ValueKey('stage-line-1')));
      final afterNext = tester.getRect(
        find.byKey(const ValueKey('stage-line-2')),
      );
      expect(current.bottom, lessThanOrEqualTo(next.top));
      expect(next.bottom, lessThanOrEqualTo(afterNext.top));
      expect(afterNext.bottom, lessThanOrEqualTo(size.height + .01));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }

  testWidgets('replacing lyrics and controllers updates the three-line stage', (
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

  test('DJ stage includes speaker rings within the painter budget', () {
    final canvas = _StageBudgetCanvas();
    const DrawLightStagePainter(
      phase: .4,
    ).paint(canvas, const Size(3840, 2160));
    expect(canvas.calls[#drawArc], greaterThanOrEqualTo(6));
    expect(canvas.operations, lessThanOrEqualTo(80));
    expect(canvas.layers, 0);
    expect(canvas.blurOperations, 0);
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

class _StageNonlinearTextScaler extends TextScaler {
  const _StageNonlinearTextScaler();

  @override
  double scale(double fontSize) =>
      fontSize + (fontSize < 32 ? fontSize * .9 : 28.8);

  @override
  double get textScaleFactor => 1.9;
}

class _StageBudgetCanvas implements Canvas {
  int operations = 0;
  int layers = 0;
  int blurOperations = 0;
  final calls = <Symbol, int>{};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    operations++;
    calls.update(
      invocation.memberName,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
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
