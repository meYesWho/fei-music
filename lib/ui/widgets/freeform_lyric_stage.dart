import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';

List<int> visibleLyricIndices({
  required int lineCount,
  required int activeIndex,
}) {
  if (lineCount <= 0) return const [];
  final active = activeIndex.clamp(0, lineCount - 1).toInt();
  final start = (active - 2).clamp(0, math.max(0, lineCount - 4)).toInt();
  final end = math.min(lineCount, start + 4);
  return List<int>.generate(end - start, (offset) => start + offset);
}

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
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context) || !isPlaying;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([
            controller.activeIndexNotifiter,
            controller.lyricNotifier,
          ]),
          builder: (context, _) {
            final lines = controller.lyricNotifier.value?.lines ?? const [];
            if (lines.isEmpty) return const SizedBox.expand();
            final activeIndex = controller.activeIndexNotifiter.value.clamp(
              0,
              lines.length - 1,
            );
            final indices = visibleLyricIndices(
              lineCount: lines.length,
              activeIndex: activeIndex,
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final baseSize = compact
                        ? constraints.maxHeight * .105
                        : constraints.maxHeight * .102;
                    final fontSize = baseSize.clamp(17.0, 62.0) * scale;
                    final gap = lineGap.clamp(0.0, constraints.maxHeight / 12);
                    return Column(
                      children: [
                        for (final index in indices) ...[
                          if (index != indices.first) SizedBox(height: gap),
                          Expanded(
                            child: _StageLyricSlot(
                              key: ValueKey((index, index == activeIndex)),
                              line: lines[index],
                              index: index,
                              active: index == activeIndex,
                              progress: controller.progressNotifier,
                              onTap: () => onSeek(lines[index].start),
                              fontSize: index == activeIndex
                                  ? fontSize
                                  : fontSize * _satelliteScale(index),
                              reduceMotion: reduceMotion,
                              compact: compact,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

double _satelliteScale(int index) => switch (index % 5) {
  0 => .58,
  1 => .79,
  2 => .68,
  3 => .86,
  _ => .62,
};

/// Lives behind the entire player, outside the lyric viewport and SafeArea.
class FreeformLyricStageBackground extends StatefulWidget {
  const FreeformLyricStageBackground({super.key, this.isPlaying = true});

  final bool isPlaying;

  @override
  State<FreeformLyricStageBackground> createState() => _StageAtmosphereState();
}

class _StageAtmosphereState extends State<FreeformLyricStageBackground>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 22),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAnimation();
  }

  @override
  void didUpdateWidget(covariant FreeformLyricStageBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateAnimation();
  }

  void _updateAnimation() {
    if (!widget.isPlaying ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _animation.stop();
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) => CustomPaint(
          painter: FreeformLyricAtmospherePainter(phase: _animation.value),
          size: Size.infinite,
        ),
      ),
    ),
  );
}

class FreeformLyricAtmospherePainter extends CustomPainter {
  const FreeformLyricAtmospherePainter({this.phase = 0});

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final time = phase * math.pi * 2;

    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(-.08 + math.sin(time) * .12, -.12),
          radius: 1.12,
          colors: const [
            Color(0xAA07545A),
            Color(0x8820363A),
            Color(0xAA061316),
          ],
          stops: const [0, .54, 1],
        ).createShader(bounds),
    );

    for (final beam in const [
      (x: .17, width: .025, alpha: .14, speed: .8),
      (x: .43, width: .015, alpha: .18, speed: -1.2),
      (x: .69, width: .032, alpha: .11, speed: .65),
      (x: .91, width: .018, alpha: .13, speed: -1.0),
    ]) {
      final topX =
          size.width *
          (beam.x + math.sin(time * beam.speed + beam.x * 10) * .012);
      final footX =
          topX + math.sin(time * beam.speed + 1.7) * size.width * .045;
      final beamPath = Path()
        ..moveTo(topX - size.width * beam.width * .25, 0)
        ..lineTo(topX + size.width * beam.width * .25, 0)
        ..lineTo(footX + size.width * beam.width, size.height)
        ..lineTo(footX - size.width * beam.width, size.height)
        ..close();
      canvas.drawPath(
        beamPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF65E3D2).withValues(alpha: beam.alpha),
              const Color(0xFF56C7C2).withValues(alpha: beam.alpha * .24),
              Colors.transparent,
            ],
          ).createShader(bounds)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }

    final random = math.Random(613);
    final count = (size.width * size.height / 3200).clamp(36, 180).round();
    for (var index = 0; index < count; index++) {
      final x = random.nextDouble() * size.width;
      final drift = math.sin(time * .8 + index * 1.9) * 9;
      final y =
          (random.nextDouble() * size.height + phase * size.height * .24) %
          size.height;
      final twinkle = .5 + .5 * math.sin(time * 1.8 + index * 2.4);
      final bright = index % 11 == 0;
      final point = Offset(x + drift, y);
      final color = index % 3 == 0
          ? const Color(0xFF9EFFE9)
          : const Color(0xFFBCE9E2);
      final radius = bright ? 1.25 : .4 + random.nextDouble() * .55;
      final alpha = bright ? .48 + twinkle * .3 : .12 + twinkle * .2;
      canvas.drawCircle(
        point,
        bright ? 7 : 2.8,
        Paint()
          ..color = color.withValues(alpha: alpha * .17)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        point,
        radius,
        Paint()..color = color.withValues(alpha: alpha),
      );
      if (bright) {
        final flare = Paint()
          ..color = color.withValues(alpha: alpha * .55)
          ..strokeWidth = .65;
        final length = 3 + twinkle * 3;
        canvas.drawLine(
          point - Offset(length, 0),
          point + Offset(length, 0),
          flare,
        );
        canvas.drawLine(
          point - Offset(0, length),
          point + Offset(0, length),
          flare,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant FreeformLyricAtmospherePainter oldDelegate) =>
      oldDelegate.phase != phase;
}

class _StageLyricSlot extends StatefulWidget {
  const _StageLyricSlot({
    super.key,
    required this.line,
    required this.index,
    required this.active,
    required this.progress,
    required this.onTap,
    required this.fontSize,
    required this.reduceMotion,
    required this.compact,
  });

  final LyricLine line;
  final int index;
  final bool active;
  final ValueListenable<Duration> progress;
  final VoidCallback onTap;
  final double fontSize;
  final bool reduceMotion;
  final bool compact;

  @override
  State<_StageLyricSlot> createState() => _StageLyricSlotState();
}

class _StageLyricSlotState extends State<_StageLyricSlot>
    with TickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  );
  late final _reveal = CurvedAnimation(
    parent: _entrance,
    curve: Curves.easeOutCubic,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncEntrance();
  }

  @override
  void didUpdateWidget(covariant _StageLyricSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncEntrance();
  }

  void _syncEntrance() {
    if (widget.reduceMotion) {
      _entrance.value = 1;
    } else if (!TickerMode.valuesOf(context).enabled) {
      _entrance.stop();
    } else if (!_entrance.isCompleted && !_entrance.isAnimating) {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final index = widget.index;
    final active = widget.active;
    final progress = widget.progress;
    final onTap = widget.onTap;
    final fontSize = widget.fontSize;
    final reduceMotion = widget.reduceMotion;
    final compact = widget.compact;
    final alignment = active
        ? Alignment.center
        : switch (index % 6) {
            0 => const Alignment(-.82, 0),
            1 => const Alignment(.84, 0),
            2 => const Alignment(-.52, 0),
            3 => const Alignment(.56, 0),
            4 => const Alignment(-.7, 0),
            _ => const Alignment(.72, 0),
          };
    final lean = active
        ? 0.0
        : switch (index % 4) {
            0 => -.055,
            1 => .04,
            2 => .025,
            _ => -.035,
          };
    final horizontalOffset = active ? 0.0 : ((index * 23) % 53 - 26).toDouble();
    final verticalOffset = active ? 0.0 : ((index * 17) % 19 - 9).toDouble();

    return FadeTransition(
      opacity: _reveal,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(index.isEven ? -.22 : .22, active ? .30 : .16),
          end: Offset.zero,
        ).animate(_reveal),
        child: ScaleTransition(
          scale: Tween<double>(
            begin: active ? .78 : .9,
            end: 1,
          ).animate(_reveal),
          child: RotationTransition(
            turns: Tween<double>(
              begin: index.isEven ? -.018 : .018,
              end: 0,
            ).animate(_reveal),
            child: GestureDetector(
              key: ValueKey('stage-line-$index'),
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Align(
                alignment: alignment,
                child: Transform.translate(
                  offset: Offset(horizontalOffset, verticalOffset),
                  child: Transform.rotate(
                    angle: reduceMotion ? 0 : lean,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 8 : 20,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1100),
                        child: ValueListenableBuilder<Duration>(
                          valueListenable: progress,
                          builder: (context, position, _) {
                            final normalColor = active
                                ? const Color(0xFFF7F0E7)
                                : const Color(
                                    0xFFB9BBC2,
                                  ).withValues(alpha: .62);
                            final lyric = active
                                ? _KineticGlyphLine(
                                    line: line,
                                    position: position,
                                    fontSize: fontSize,
                                    animation: _entrance,
                                    reducedMotion: reduceMotion,
                                  )
                                : RichText(
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: alignment == Alignment.centerLeft
                                        ? TextAlign.left
                                        : TextAlign.right,
                                    text: TextSpan(
                                      children: _highlightedSpans(
                                        line,
                                        position,
                                        normalColor,
                                        false,
                                        fontSize,
                                      ),
                                    ),
                                  );
                            return Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: active
                                  ? CrossAxisAlignment.center
                                  : alignment == Alignment.centerLeft
                                  ? CrossAxisAlignment.start
                                  : CrossAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                lyric,
                                if ((line.translation ?? '').isNotEmpty) ...[
                                  SizedBox(height: compact ? 2 : 5),
                                  Text(
                                    line.translation!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: active
                                        ? TextAlign.center
                                        : alignment == Alignment.centerLeft
                                        ? TextAlign.left
                                        : TextAlign.right,
                                    style: TextStyle(
                                      color: active
                                          ? const Color(
                                              0xFFFFE7C3,
                                            ).withValues(alpha: .84)
                                          : normalColor.withValues(alpha: .7),
                                      fontSize: fontSize * .34,
                                      fontWeight: FontWeight.w500,
                                      shadows: active
                                          ? const [
                                              Shadow(
                                                color: Color(0x99FFDCA5),
                                                blurRadius: 12,
                                              ),
                                            ]
                                          : null,
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KineticGlyphLine extends StatelessWidget {
  const _KineticGlyphLine({
    required this.line,
    required this.position,
    required this.fontSize,
    required this.animation,
    required this.reducedMotion,
  });

  final LyricLine line;
  final Duration position;
  final double fontSize;
  final Animation<double> animation;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final glyphs = line.text.runes.map(String.fromCharCode).toList();
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: fontSize * .06,
        runSpacing: fontSize * .02,
        children: [
          for (var index = 0; index < glyphs.length; index++)
            _buildGlyph(glyphs[index], index, glyphs.length),
        ],
      ),
    );
  }

  Widget _buildGlyph(String glyph, int index, int count) {
    final start = count <= 1 ? 0.0 : (index / count) * .42;
    final end = (start + .58).clamp(0.0, 1.0);
    final reveal = reducedMotion
        ? 1.0
        : Interval(
            start,
            end,
            curve: Curves.easeOutCubic,
          ).transform(animation.value);
    final settledX = math.sin((index + 1) * 1.85) * fontSize * .18;
    final settledY = math.cos((index + 2) * 1.35) * fontSize * .24;
    final initialX =
        settledX + (index.isEven ? -fontSize * .72 : fontSize * .72);
    final initialY =
        settledY + (index.isEven ? fontSize * .44 : -fontSize * .36);
    final x = initialX + (settledX - initialX) * reveal;
    final y = initialY + (settledY - initialY) * reveal;
    final startingAngle = index.isEven ? -.11 : .095;
    final settledAngle = math.sin((index + 1) * 1.7) * .09;
    final angle = startingAngle * (1 - reveal) + settledAngle * reveal;
    final settledScale = .88 + ((index * 7) % 10) / 100;
    final glyphScale = .82 + (settledScale - .82) * reveal;
    final sung = _glyphIsSung(line, position, index);
    final color = sung ? const Color(0xFFFFE2B5) : const Color(0xFFF7F0E7);
    final opacity = reveal.clamp(0.0, 1.0);

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(x, y),
        child: Transform.rotate(
          key: ValueKey('stage-active-glyph-$index'),
          angle: angle,
          child: Transform.scale(
            scale: glyphScale,
            child: Text(
              glyph,
              style: TextStyle(
                color: color,
                fontSize: fontSize,
                height: 1.12,
                fontWeight: FontWeight.w800,
                shadows: [
                  Shadow(
                    color: color.withValues(alpha: .76),
                    blurRadius: sung ? 18 : 14,
                  ),
                  Shadow(color: color.withValues(alpha: .26), blurRadius: 34),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _glyphIsSung(LyricLine line, Duration position, int glyphIndex) {
  final words = line.words;
  if (words == null ||
      words.isEmpty ||
      words.map((word) => word.text).join() != line.text) {
    return false;
  }
  var offset = 0;
  for (final word in words) {
    final length = word.text.runes.length;
    final end = word.end;
    if (glyphIndex >= offset && glyphIndex < offset + length) {
      return end != null && position >= word.start && position < end;
    }
    offset += length;
  }
  return false;
}

List<TextSpan> _highlightedSpans(
  LyricLine line,
  Duration position,
  Color normalColor,
  bool active,
  double fontSize,
) {
  final words = line.words;
  if (!active ||
      words == null ||
      words.isEmpty ||
      words.map((word) => word.text).join() != line.text) {
    return [
      TextSpan(
        text: line.text,
        style: TextStyle(
          color: normalColor,
          fontSize: fontSize,
          height: 1.12,
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          shadows: active
              ? const [
                  Shadow(color: Color(0x99FFE4BD), blurRadius: 14),
                  Shadow(color: Color(0x55FFE4BD), blurRadius: 30),
                ]
              : null,
        ),
      ),
    ];
  }

  return words.map((word) {
    final wordEnd = word.end;
    final isSung =
        wordEnd != null && position >= word.start && position < wordEnd;
    return TextSpan(
      text: word.text,
      style: TextStyle(
        color: isSung ? const Color(0xFFFFE2B5) : normalColor,
        fontSize: fontSize,
        height: 1.12,
        fontWeight: FontWeight.w800,
        shadows: isSung
            ? const [
                Shadow(color: Color(0xFFFFD594), blurRadius: 12),
                Shadow(color: Color(0xAAFFE8C7), blurRadius: 24),
              ]
            : const [Shadow(color: Color(0x77FFE4BD), blurRadius: 8)],
      ),
    );
  }).toList();
}
