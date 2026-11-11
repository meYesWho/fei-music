import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';

class _DrawCounter implements Canvas {
  int images = 0;
  int glyphs = 0;

  @override
  void drawImageRect(ui.Image image, Rect src, Rect dst, Paint paint) {
    images++;
    glyphs++;
  }

  @override
  void drawAtlas(
    ui.Image atlas,
    List<ui.RSTransform> transforms,
    List<Rect> rects,
    List<Color>? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) {
    images++;
    glyphs += rects.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  testWidgets(
    'settled lyrics submit at most one image batch per visible line',
    (tester) async {
      final controller = LyricController()
        ..loadLyricModel(
          LyricModel(
            lines: [
              for (var i = 0; i < 8; i++)
                LyricLine(
                  start: Duration(seconds: i * 5),
                  text: 'ABCDEFGHIJKLMNOPQRST',
                ),
            ],
          ),
        );
      controller.setProgress(const Duration(seconds: 16));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: FreeformLyricStage(controller: controller, onSeek: (_) {}),
          ),
        ),
      );
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<CustomPainter>()
          .singleWhere(
            (p) => p.runtimeType.toString() == '_LumiereLyricPainter',
          );
      final canvas = _DrawCounter();
      painter.paint(canvas, const Size(390, 600));
      expect(
        canvas.glyphs,
        60,
        reason: 'all three visible sentences remain complete',
      );
      expect(
        canvas.images,
        lessThanOrEqualTo(3),
        reason: 'batch glyphs instead of submitting every letter separately',
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
