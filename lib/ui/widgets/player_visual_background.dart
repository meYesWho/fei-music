import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/player_visual_style.dart';
import '../../models/music_models.dart';
import 'retryable_network_image.dart';

class PlayerVisualBackground extends StatefulWidget {
  const PlayerVisualBackground({
    super.key,
    required this.song,
    required this.style,
    required this.isPlaying,
    this.immersive = false,
  });

  final Song? song;
  final PlayerBackgroundStyle style;
  final bool isPlaying;
  final bool immersive;

  @override
  State<PlayerVisualBackground> createState() => _PlayerVisualBackgroundState();
}

class _PlayerVisualBackgroundState extends State<PlayerVisualBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
    animationBehavior: AnimationBehavior.normal,
  );

  @override
  void initState() {
    super.initState();
    _updateAnimation();
  }

  @override
  void didUpdateWidget(covariant PlayerVisualBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.style != widget.style) {
      _updateAnimation();
    }
  }

  void _updateAnimation() {
    if (!widget.isPlaying ||
        widget.immersive ||
        widget.style == PlayerBackgroundStyle.coverBlur) {
      _animation.stop();
      return;
    }
    if (!_animation.isAnimating) _animation.repeat();
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final coverUrl = song?.coverUrl;
    final immersive = widget.immersive;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) => CustomPaint(
          painter: _PlayerVisualBackgroundPainter(
            style: widget.immersive
                ? PlayerBackgroundStyle.coverBlur
                : widget.style,
            phase: _animation.value,
            playing: widget.isPlaying,
            songSeed: song?.hash.hashCode ?? 0,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (coverUrl != null && coverUrl.isNotEmpty)
                ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: immersive ? 0 : 26,
                    sigmaY: immersive ? 0 : 26,
                  ),
                  child: RetryableNetworkImage(
                    url: coverUrl,
                    cacheWidth: 720,
                    cacheHeight: 720,
                  ),
                ),
              if (immersive)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xCC000000),
                        Color(0x88000000),
                        Color(0xCC000000),
                      ],
                      stops: [0, .5, 1],
                    ),
                  ),
                )
              else
                ColoredBox(
                  color: Colors.black.withValues(
                    alpha: coverUrl == null || coverUrl.isEmpty ? .12 : .54,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerVisualBackgroundPainter extends CustomPainter {
  const _PlayerVisualBackgroundPainter({
    required this.style,
    required this.phase,
    required this.playing,
    required this.songSeed,
  });

  final PlayerBackgroundStyle style;
  final double phase;
  final bool playing;
  final int songSeed;

  @override
  void paint(Canvas canvas, Size size) {
    if (style == PlayerBackgroundStyle.coverBlur) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF090B11),
      );
      return;
    }

    final rect = Offset.zero & size;
    final colors = switch (style) {
      PlayerBackgroundStyle.fluidAurora => const [
        Color(0xFF0B1021),
        Color(0xFF121226),
        Color(0xFF090B11),
      ],
      PlayerBackgroundStyle.rhythmHalo => const [
        Color(0xFF100D1C),
        Color(0xFF12121D),
        Color(0xFF090B11),
      ],
      PlayerBackgroundStyle.starlightNebula => const [
        Color(0xFF090D19),
        Color(0xFF111323),
        Color(0xFF07090F),
      ],
      PlayerBackgroundStyle.coverBlur => const [
        Color(0xFF090B11),
        Color(0xFF090B11),
        Color(0xFF090B11),
      ],
    };
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(rect),
    );
    switch (style) {
      case PlayerBackgroundStyle.coverBlur:
        break;
      case PlayerBackgroundStyle.fluidAurora:
        _paintAurora(canvas, size);
      case PlayerBackgroundStyle.rhythmHalo:
        _paintRhythmHalo(canvas, size);
      case PlayerBackgroundStyle.starlightNebula:
        _paintNebula(canvas, size);
    }
  }

  void _paintAurora(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);
    final speed = playing ? 1.0 : .25;
    final drift = phase * math.pi * 2 * speed;
    final blobs = [
      (const Color(0xFF3AA6B9), .30, .30, .52, 0.0),
      (const Color(0xFF7456C8), .72, .44, .55, 2.1),
      (const Color(0xFF228C78), .42, .76, .48, 4.2),
      (const Color(0xFFC4688E), .90, .80, .42, 5.4),
    ];
    for (final blob in blobs) {
      final color = blob.$1;
      final x = blob.$2 + math.sin(drift + blob.$5) * .09;
      final y = blob.$3 + math.cos(drift * .72 + blob.$5) * .08;
      final radius = shortest * blob.$4;
      final center = Offset(size.width * x, size.height * y);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: .58),
              color.withValues(alpha: .25),
              color.withValues(alpha: 0),
            ],
            stops: const [0, .38, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 48),
      );
    }
  }

  void _paintRhythmHalo(Canvas canvas, Size size) {
    final center = Offset(size.width * .5, size.height * .42);
    final baseRadius = math.min(size.width, size.height) * .30;
    final breath = playing ? (math.sin(phase * math.pi * 2) + 1) * .5 : .2;
    final radius = baseRadius * (1 + breath * .045);
    for (var layer = 5; layer >= 0; layer--) {
      final inset = layer * 9.0;
      final layerRadius = radius + inset;
      final alpha =
          (.035 + (5 - layer) * .009) * (playing ? .72 + breath * .28 : .6);
      canvas.drawCircle(
        center,
        layerRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = layer == 0 ? 2.4 : 1.2
          ..color = Color.lerp(
            const Color(0xFF59D6E6),
            const Color(0xFF9C6BFA),
            (layer / 5 + phase) % 1,
          )!.withValues(alpha: alpha),
      );
    }
    for (var i = 0; i < 3; i++) {
      final radius = baseRadius * (1.45 + i * .55 + breath * .035);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFF8B79FC).withValues(alpha: .06 - i * .012),
      );
    }
    final glowRect = Rect.fromCircle(center: center, radius: baseRadius * 1.65);
    canvas.drawCircle(
      center,
      baseRadius * 1.65,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x553D8CA8), Color(0x003D8CA8)],
        ).createShader(glowRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 42),
    );
  }

  void _paintNebula(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);
    final cloud = [
      (const Color(0xFF4359A9), .24, .33, .52),
      (const Color(0xFF7D4A92), .74, .52, .48),
      (const Color(0xFF276D77), .36, .78, .40),
    ];
    for (final item in cloud) {
      final radius = shortest * item.$4;
      final center = Offset(
        size.width * (item.$2 + math.sin(phase * math.pi * 2 + item.$3) * .025),
        size.height * (item.$3 + math.cos(phase * math.pi * 2 + item.$2) * .02),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              item.$1.withValues(alpha: .20),
              item.$1.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 38),
      );
    }
    final random = math.Random(songSeed ^ 0x6D2B79F5);
    final starPaint = Paint()..color = const Color(0xFFD8E7FF);
    for (var i = 0; i < 76; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final radius = .45 + random.nextDouble() * 1.15;
      final twinkle =
          .34 + .66 * ((math.sin(phase * math.pi * 2 + i * 1.73) + 1) * .5);
      starPaint.color = const Color(
        0xFFD8E7FF,
      ).withValues(alpha: (playing ? twinkle : .58) * (.26 + radius * .16));
      canvas.drawCircle(Offset(x, y), radius, starPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PlayerVisualBackgroundPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.style != style ||
      oldDelegate.playing != playing ||
      oldDelegate.songSeed != songSeed;
}
