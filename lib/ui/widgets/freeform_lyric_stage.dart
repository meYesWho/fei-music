import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';

import 'draw_light_stage_background.dart';

List<int> visibleLyricIndices({
  required int lineCount,
  required int activeIndex,
}) {
  if (lineCount <= 0) return const [];
  final active = activeIndex.clamp(0, lineCount - 1).toInt();
  return [active, if (active + 1 < lineCount) active + 1];
}

/// Two whole-line paragraphs; progress within a line never rebuilds this view.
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
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          controller.activeIndexNotifiter,
          controller.lyricNotifier,
        ]),
        builder: (context, _) {
          final lines = controller.lyricNotifier.value?.lines ?? const [];
          if (lines.isEmpty) return const SizedBox.expand();
          final indices = visibleLyricIndices(
            lineCount: lines.length,
            activeIndex: controller.activeIndexNotifiter.value,
          );
          return LayoutBuilder(
            builder: (context, constraints) {
              final inset = math.min(
                compact ? 12.0 : 24.0,
                constraints.maxWidth * .08,
              );
              final width = math.max(
                0.0,
                math.min(1100.0, constraints.maxWidth - inset * 2),
              );
              final fontSize =
                  (constraints.maxHeight * .12).clamp(18.0, 56.0) * scale;
              final gap = ((compact ? 8.0 : 14.0) + lineGap).clamp(
                0.0,
                constraints.maxHeight * .18,
              );
              final rowHeight = math.min(
                math.max(48.0, fontSize * 1.8),
                math.max(0.0, (constraints.maxHeight - gap) / 2),
              );
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var slot = 0; slot < 2; slot++) ...[
                      if (slot > 0) SizedBox(height: gap),
                      SizedBox(
                        width: width,
                        height: rowHeight,
                        // Keep the current line in the same place at the end of
                        // a song; an absent next line leaves the second slot blank.
                        child: slot >= indices.length
                            ? null
                            : GestureDetector(
                                key: ValueKey('stage-line-${indices[slot]}'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => onSeek(lines[indices[slot]].start),
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: SizedBox(
                                      width: width,
                                      child: Text(
                                        lines[indices[slot]].text,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: slot == 0
                                              ? const Color(0xFFFFF4DF)
                                              : const Color(0xFF9FAAB5),
                                          fontSize:
                                              fontSize * (slot == 0 ? 1 : .72),
                                          height: 1.3,
                                          fontWeight: slot == 0
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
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
