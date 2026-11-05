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
                    final slotHeight = constraints.maxHeight * .22;
                    final step = (constraints.maxHeight * .22 + gap).clamp(
                      0.0,
                      (constraints.maxHeight - slotHeight) /
                          math.max(1, indices.length - 1),
                    );
                    final blockTop =
                        (constraints.maxHeight * .44 -
                                slotHeight / 2 -
                                (activeIndex - indices.first) * step)
                            .clamp(
                              0.0,
                              constraints.maxHeight -
                                  slotHeight -
                                  (indices.length - 1) * step,
                            );
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final index in indices)
                          AnimatedPositioned(
                            key: ValueKey('stage-position-$index'),
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 900),
                            curve: Curves.easeInOutCubic,
                            left: 0,
                            right: 0,
                            top: blockTop + (index - indices.first) * step,
                            height: slotHeight,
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
    duration: const Duration(seconds: 8),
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

    // A moving source fans out saturated light across the lyric field.
    final source = Offset(
      size.width * (.5 + math.sin(time) * .28),
      size.height * (.12 + math.cos(time * .8) * .1),
    );
    canvas.save();
    canvas.translate(source.dx, source.dy);
    canvas.rotate(math.sin(time) * .5);
    final beamLength = size.longestSide * 1.25;
    for (var ray = 0; ray < 13; ray++) {
      final angle = (ray - 6) * .125 + math.sin(time * 2) * .18;
      final foot = Offset(
        math.sin(angle) * beamLength,
        math.cos(angle) * beamLength,
      );
      final rayWidth = beamLength * (.012 + .006 * (ray % 3));
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(foot.dx - rayWidth, foot.dy)
        ..lineTo(foot.dx + rayWidth, foot.dy)
        ..close();
      final color = HSVColor.fromAHSV(1, ray * 27.5 + 8, .78, 1).toColor();
      canvas.drawPath(
        path,
        Paint()
          ..shader =
              LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: .46),
                  color.withValues(alpha: .14),
                  Colors.transparent,
                ],
              ).createShader(
                Rect.fromLTWH(-beamLength, 0, beamLength * 2, beamLength),
              )
          ..blendMode = BlendMode.plus
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
    final warm = const Color(0xFFFFE8BB);
    for (var ring = 1; ring <= 4; ring++) {
      final radius = size.shortestSide * (.08 + ring * .075);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        .23 + math.sin(time) * .3,
        2.6,
        false,
        Paint()
          ..color = warm.withValues(alpha: .06)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65,
      );
    }
    canvas.drawLine(
      Offset(0, -size.height),
      Offset(0, size.height),
      Paint()
        ..color = warm.withValues(alpha: .16)
        ..strokeWidth = 3
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.restore();
    canvas.drawCircle(
      source,
      22,
      Paint()
        ..shader = RadialGradient(
          colors: [
            warm.withValues(alpha: .65),
            warm.withValues(alpha: .12),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: source, radius: 22))
        ..blendMode = BlendMode.plus,
    );
    final flarePaint = Paint()
      ..shader = RadialGradient(
        colors: [warm.withValues(alpha: .75), Colors.transparent],
      ).createShader(Rect.fromCircle(center: source, radius: size.width * .38))
      ..strokeWidth = .8;
    canvas.drawLine(
      source - Offset(size.width * .38, 0),
      source + Offset(size.width * .38, 0),
      flarePaint,
    );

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
          ? const Color(0xFFFFE8BB)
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
  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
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
      _flow.stop();
      _entrance.value = 1;
    } else if (!TickerMode.valuesOf(context).enabled) {
      _entrance.stop();
      _flow.stop();
    } else {
      if (!_entrance.isCompleted && !_entrance.isAnimating) _entrance.forward();
      if (!_flow.isAnimating) _flow.repeat();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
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
                                    motion: _flow,
                                    reducedMotion: reduceMotion,
                                  )
                                : AnimatedBuilder(
                                    animation: _flow,
                                    builder: (context, child) =>
                                        Transform.translate(
                                          offset: reduceMotion
                                              ? Offset.zero
                                              : Offset(
                                                  math.sin(
                                                        _flow.value *
                                                                math.pi *
                                                                2 +
                                                            index,
                                                      ) *
                                                      fontSize *
                                                      .45,
                                                  math.cos(
                                                        _flow.value *
                                                                math.pi *
                                                                2 +
                                                            index * .8,
                                                      ) *
                                                      fontSize *
                                                      .35,
                                                ),
                                          child: Transform.rotate(
                                            angle: reduceMotion
                                                ? 0
                                                : math.sin(
                                                        _flow.value *
                                                                math.pi *
                                                                2 +
                                                            index,
                                                      ) *
                                                      .065,
                                            child: child,
                                          ),
                                        ),
                                    child: RichText(
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign:
                                          alignment == Alignment.centerLeft
                                          ? TextAlign.left
                                          : TextAlign.right,
                                      text: TextSpan(
                                        style: DefaultTextStyle.of(
                                          context,
                                        ).style,
                                        children: _highlightedSpans(
                                          line,
                                          position,
                                          normalColor,
                                          false,
                                          fontSize,
                                        ),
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
                                Flexible(
                                  child: LayoutBuilder(
                                    builder: (context, bounds) => FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: SizedBox(
                                        width: bounds.maxWidth,
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: fontSize * .55,
                                          ),
                                          child: lyric,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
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
    required this.motion,
    required this.reducedMotion,
  });

  final LyricLine line;
  final Duration position;
  final double fontSize;
  final Animation<double> animation;
  final Animation<double> motion;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final glyphs = line.text.characters.toList();
    return AnimatedBuilder(
      animation: Listenable.merge([animation, motion]),
      builder: (context, _) => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: fontSize * .06,
        runSpacing: fontSize * .38,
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
    final time = motion.value * math.pi * 2;
    final orbit = reducedMotion
        ? Offset.zero
        : _glyphOrbit(time, index, fontSize);
    final settledX = orbit.dx;
    final settledY = orbit.dy;
    final initialX =
        settledX + (index.isEven ? -fontSize * .72 : fontSize * .72);
    final initialY =
        settledY + (index.isEven ? fontSize * .44 : -fontSize * .36);
    final x = initialX + (settledX - initialX) * reveal;
    final y = initialY + (settledY - initialY) * reveal;
    final startingAngle = index.isEven ? -.11 : .095;
    final settledAngle = reducedMotion
        ? 0.0
        : math.sin(time * 2 + index * .72) * .58;
    final angle = startingAngle * (1 - reveal) + settledAngle * reveal;
    final settledScale = reducedMotion
        ? 1.0
        : .88 + math.sin(time * 2 - index * .63) * .34;
    final glyphScale = .82 + (settledScale - .82) * reveal;
    final sung = _glyphIsSung(line, position, index);
    final lit = _glyphHasStarted(line, position, index, count);
    final hue = (time * 38 + index * 31) % 360;
    final aura = !lit
        ? const Color(0xFF708995)
        : HSVColor.fromAHSV(1, hue, .78, 1).toColor();
    final color = sung || lit
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF9AAAB5);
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
            child: CustomPaint(
              painter: reducedMotion || glyph.trim().isEmpty
                  ? null
                  : _GlyphTrailPainter(
                      time: time,
                      index: index,
                      fontSize: fontSize,
                      strength: lit ? 1 : .4,
                      trailColor: lit ? aura : const Color(0xFF7995A0),
                    ),
              child: Text(
                glyph,
                style: TextStyle(
                  color: color,
                  fontSize: fontSize,
                  height: 1.12,
                  fontWeight: FontWeight.w800,
                  shadows: lit
                      ? [
                          Shadow(
                            color: aura.withValues(alpha: lit ? .98 : .35),
                            blurRadius: sung
                                ? 26
                                : lit
                                ? 21
                                : 9,
                          ),
                          Shadow(
                            color: const Color(0xFFFFC978).withValues(
                              alpha: sung
                                  ? .58
                                  : lit
                                  ? .38
                                  : .1,
                            ),
                            blurRadius: sung
                                ? 44
                                : lit
                                ? 34
                                : 18,
                          ),
                        ]
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Offset _glyphOrbit(double time, int index, double fontSize) => Offset(
  (math.sin(time * 1.1 + index * .83) * .84 +
          math.cos(time * .7 - index * .46) * .36) *
      fontSize,
  (math.sin(time * 1.4 - index * .67) * .98 +
          math.cos(time * .6 + index * .46) * .62) *
      fontSize,
);

class _GlyphTrailPainter extends CustomPainter {
  const _GlyphTrailPainter({
    required this.time,
    required this.index,
    required this.fontSize,
    required this.strength,
    required this.trailColor,
  });
  final double time;
  final int index;
  final double fontSize;
  final double strength;
  final Color trailColor;

  @override
  void paint(Canvas canvas, Size size) {
    final current = _glyphOrbit(time, index, fontSize);
    final anchor = Offset(size.width * .5, size.height * .8);
    Offset point(double step) {
      final past = time - step * .045;
      return anchor +
          _glyphOrbit(past, index, fontSize) -
          current +
          Offset(
            math.sin(past * 3 + index) * step * fontSize * .035,
            step * fontSize * .065,
          );
    }

    Offset? previous;
    for (var segment = 0; segment < 34; segment++) {
      final next = point(segment.toDouble());
      if (previous != null) {
        final fade = 1 - segment / 34;
        canvas.drawLine(
          previous,
          next,
          Paint()
            ..color = trailColor.withValues(alpha: strength * fade * .48)
            ..strokeWidth = 7
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        canvas.drawLine(
          previous,
          next,
          Paint()
            ..color = trailColor.withValues(alpha: strength * fade)
            ..strokeWidth = 1.8
            ..strokeCap = StrokeCap.round,
        );
      }
      previous = next;
    }
  }

  @override
  bool shouldRepaint(covariant _GlyphTrailPainter oldDelegate) =>
      oldDelegate.time != time ||
      oldDelegate.strength != strength ||
      oldDelegate.fontSize != fontSize ||
      oldDelegate.index != index;
}

bool _glyphHasStarted(LyricLine line, Duration position, int index, int count) {
  final words = line.words;
  if (words != null &&
      words.isNotEmpty &&
      words.map((word) => word.text).join() == line.text) {
    var offset = 0;
    for (final word in words) {
      offset += word.text.characters.length;
      if (index < offset) return position >= word.start;
    }
  }
  final duration =
      (line.end ?? line.start + const Duration(seconds: 5)) - line.start;
  return (position - line.start).inMicroseconds >=
      duration.inMicroseconds * index / math.max(1, count);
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
    final length = word.text.characters.length;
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
