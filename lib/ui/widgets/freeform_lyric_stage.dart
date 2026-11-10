import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';

import 'draw_light_stage_background.dart';
import 'lumiere_lyric_canvas.dart';

List<int> visibleLyricIndices({
  required int lineCount,
  required int activeIndex,
}) {
  if (lineCount <= 0) return const [];
  final active = activeIndex.clamp(0, lineCount - 1).toInt();
  return [
    if (active > 0) active - 1,
    active,
    if (active + 1 < lineCount) active + 1,
  ];
}

/// Lumiere's local lyric window shares its clock and light field with the stage.
class FreeformLyricStage extends StatelessWidget {
  const FreeformLyricStage({
    super.key,
    required this.controller,
    required this.onSeek,
    this.scale = 1,
    this.compact = false,
    this.isPlaying = true,
    this.lineGap = 0,
  });

  final LyricController controller;
  final ValueChanged<Duration> onSeek;
  final double scale;
  final bool compact;
  final bool isPlaying;
  final double lineGap;

  @override
  Widget build(BuildContext context) => LumiereLyricCanvas(
    controller: controller,
    onSeek: onSeek,
    scale: scale,
    compact: compact,
    lineGap: lineGap,
    isPlaying: isPlaying,
  );
}

/// Lives behind the entire player, outside the lyric viewport and SafeArea.
class FreeformLyricStageBackground extends StatelessWidget {
  const FreeformLyricStageBackground({super.key, this.isPlaying = true});

  final bool isPlaying;

  static CustomPainter _painter(double phase, bool reducedQuality) =>
      FreeformLyricAtmospherePainter(
        phase: phase,
        reducedQuality: reducedQuality,
      );

  @override
  Widget build(BuildContext context) => StageBackgroundCanvas(
    isPlaying: isPlaying,
    painterBuilder: _painter,
    basePainterBuilder: () => const DrawLightStageBasePainter(),
  );
}

/// Uses the same bounded stage treatment as the car player.
class FreeformLyricAtmospherePainter extends DrawLightStageMotionPainter {
  const FreeformLyricAtmospherePainter({
    super.phase = 0,
    super.reducedQuality = false,
  });
}
