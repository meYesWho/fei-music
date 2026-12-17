import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/music_models.dart';
import '../../models/player_visual_style.dart';
import 'song_artwork.dart';

class PlayerCoverStage extends StatelessWidget {
  const PlayerCoverStage({
    super.key,
    required this.song,
    required this.style,
    required this.isPlaying,
    required this.borderRadius,
    this.armLifted = false,
  });

  final Song song;
  final PlayerCoverStyle style;
  final bool isPlaying;
  final double borderRadius;
  final bool armLifted;

  @override
  Widget build(BuildContext context) => switch (style) {
    PlayerCoverStyle.classic => SongArtwork(
      song: song,
      size: double.infinity,
      borderRadius: borderRadius,
    ),
    PlayerCoverStyle.vinyl => _VinylTurntableArtwork(
      song: song,
      isPlaying: isPlaying,
      armLifted: armLifted,
    ),
    PlayerCoverStyle.prism => _PrismCoverArtwork(
      song: song,
      borderRadius: borderRadius,
      isPlaying: isPlaying,
    ),
    PlayerCoverStyle.immersive => _ImmersiveCoverArtwork(song: song),
  };
}

class _ImmersiveCoverArtwork extends StatelessWidget {
  const _ImmersiveCoverArtwork({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = math.max(constraints.maxWidth, constraints.maxHeight) * 1.08;
      return Center(
        child: SizedBox.square(
          dimension: side,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .16, .50, .84, 1],
              colors: [
                Colors.transparent,
                Color(0xCCFFFFFF),
                Colors.white,
                Color(0xCCFFFFFF),
                Colors.transparent,
              ],
            ).createShader(bounds),
            child: Opacity(
              opacity: .88,
              child: SongArtwork(song: song, size: side, borderRadius: 0),
            ),
          ),
        ),
      );
    },
  );
}

class _VinylTurntableArtwork extends StatefulWidget {
  const _VinylTurntableArtwork({
    required this.song,
    required this.isPlaying,
    required this.armLifted,
  });

  final Song song;
  final bool isPlaying;
  final bool armLifted;

  @override
  State<_VinylTurntableArtwork> createState() => _VinylTurntableArtworkState();
}

class _VinylTurntableArtworkState extends State<_VinylTurntableArtwork>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
    animationBehavior: AnimationBehavior.normal,
  );

  @override
  void initState() {
    super.initState();
    _setRotationState();
  }

  @override
  void didUpdateWidget(covariant _VinylTurntableArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) _setRotationState();
  }

  void _setRotationState() {
    if (widget.isPlaying) {
      if (!_rotation.isAnimating) _rotation.repeat();
    } else {
      _rotation.stop();
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox.square(
          dimension: 304,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedBuilder(
                animation: _rotation,
                builder: (context, _) => Transform.rotate(
                  angle: _rotation.value * math.pi * 2,
                  child: RepaintBoundary(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const CustomPaint(
                          size: Size.square(304),
                          painter: _VinylDiscPainter(),
                        ),
                        ClipOval(
                          child: SongArtwork(
                            song: widget.song,
                            size: 78,
                            borderRadius: 39,
                          ),
                        ),
                        IgnorePointer(
                          child: CustomPaint(
                            size: const Size.square(304),
                            painter: const _VinylCenterLabelPainter(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(
                    0,
                    widget.armLifted ? -5 : 0,
                    0,
                  ),
                  child: CustomPaint(
                    size: const Size.square(304),
                    painter: _VinylTonearmPainter(lifted: widget.armLifted),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VinylDiscPainter extends CustomPainter {
  const _VinylDiscPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .475;
    final discRect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius + 3,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF68717F), Color(0xFF141820), Color(0xFF818B98)],
          stops: [0, .45, 1],
        ).createShader(discRect),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF353A42), Color(0xFF101216), Color(0xFF252A31)],
          stops: [0, .58, 1],
        ).createShader(discRect),
    );
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .55
      ..color = const Color(0xFFBAC2D0).withValues(alpha: .16);
    for (var i = 0; i < 62; i++) {
      final grooveRadius = radius * (.34 + i * .0097);
      canvas.drawCircle(center, grooveRadius, groovePaint);
    }
    final sheen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = const SweepGradient(
        colors: [
          Color(0x007ED7E8),
          Color(0x554F647C),
          Color(0x00E5D4B8),
          Color(0x44678E9B),
          Color(0x007ED7E8),
        ],
      ).createShader(discRect);
    canvas.drawCircle(center, radius - 5, sheen);
    canvas.drawCircle(center, 4, Paint()..color = const Color(0xFFBFC5CC));
    canvas.drawCircle(center, 1.5, Paint()..color = const Color(0xFF111318));
  }

  @override
  bool shouldRepaint(covariant _VinylDiscPainter oldDelegate) => false;
}

class _VinylCenterLabelPainter extends CustomPainter {
  const _VinylCenterLabelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(
      center,
      40,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFE4D5B5).withValues(alpha: .72),
    );
    canvas.drawCircle(center, 3.4, Paint()..color = const Color(0xFFE6D9BB));
  }

  @override
  bool shouldRepaint(covariant _VinylCenterLabelPainter oldDelegate) => false;
}

class _VinylTonearmPainter extends CustomPainter {
  const _VinylTonearmPainter({required this.lifted});

  final bool lifted;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 304;
    canvas.save();
    canvas.scale(scale);
    final end = Offset(205, lifted ? 82 : 94);
    final arm = Path()
      ..moveTo(252, 18)
      ..cubicTo(272, 56, 233, 67, end.dx, end.dy);
    canvas.drawPath(
      arm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 8
        ..shader = const LinearGradient(
          colors: [Color(0xFF5C6570), Color(0xFFE2E7EB), Color(0xFF707984)],
        ).createShader(const Rect.fromLTWH(190, 10, 90, 100)),
    );
    canvas.drawPath(
      arm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.25
        ..color = const Color(0xFFF6F7F8).withValues(alpha: .86),
    );
    canvas.drawCircle(
      const Offset(252, 18),
      11,
      Paint()..color = const Color(0xFF4B535D),
    );
    canvas.drawCircle(
      const Offset(252, 18),
      7,
      Paint()
        ..shader =
            const RadialGradient(
              colors: [Color(0xFFF1F4F6), Color(0xFF65707A)],
            ).createShader(
              Rect.fromCircle(center: const Offset(252, 18), radius: 7),
            ),
    );
    final stylus = Path()
      ..moveTo(end.dx - 7, end.dy - 2)
      ..lineTo(end.dx + 7, end.dy + 2)
      ..lineTo(end.dx + 2, end.dy + 12)
      ..lineTo(end.dx - 4, end.dy + 8)
      ..close();
    canvas.drawPath(stylus, Paint()..color = const Color(0xFFE6E9EC));
    canvas.drawLine(
      Offset(end.dx, end.dy + 8),
      Offset(end.dx - 1, end.dy + 14),
      Paint()
        ..strokeWidth = 1.3
        ..color = const Color(0xFFFFE2A7),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VinylTonearmPainter oldDelegate) =>
      oldDelegate.lifted != lifted;
}

class _PrismCoverArtwork extends StatefulWidget {
  const _PrismCoverArtwork({
    required this.song,
    required this.borderRadius,
    required this.isPlaying,
  });

  final Song song;
  final double borderRadius;
  final bool isPlaying;

  @override
  State<_PrismCoverArtwork> createState() => _PrismCoverArtworkState();
}

class _PrismCoverArtworkState extends State<_PrismCoverArtwork>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
    animationBehavior: AnimationBehavior.normal,
  );

  @override
  void initState() {
    super.initState();
    _setFlowState();
  }

  @override
  void didUpdateWidget(covariant _PrismCoverArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) _setFlowState();
  }

  void _setFlowState() {
    if (widget.isPlaying) {
      if (!_flow.isAnimating) _flow.repeat();
    } else {
      _flow.stop();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(widget.borderRadius + 5);
    final haloColors = [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      const Color(0xFF8B72F5),
      const Color(0xFF5CD6D0),
      scheme.secondary,
      scheme.primary,
    ];
    return AnimatedBuilder(
      animation: _flow,
      builder: (context, _) => Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            for (var i = 0; i < haloColors.length; i++)
              BoxShadow(
                color: haloColors[i].withValues(alpha: .045 + (i % 3) * .012),
                blurRadius: 10 + i * 2.4,
                spreadRadius: i * .35,
              ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SongArtwork(
                song: widget.song,
                size: double.infinity,
                borderRadius: widget.borderRadius,
              ),
              IgnorePointer(
                child: CustomPaint(
                  painter: _PrismFramePainter(
                    colors: haloColors,
                    phase: _flow.value,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrismFramePainter extends CustomPainter {
  const _PrismFramePainter({required this.colors, required this.phase});

  final List<Color> colors;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    for (var layer = 0; layer < 4; layer++) {
      final inset = 2.0 + layer * 2.25;
      final rect = bounds.deflate(inset);
      final radius = 10.0 + layer * 1.5;
      final shader = SweepGradient(
        startAngle: -math.pi / 2 + phase * math.pi * 2,
        endAngle: math.pi * 1.5 + phase * math.pi * 2,
        colors: [
          colors[(layer + 0) % colors.length].withValues(alpha: .10),
          colors[(layer + 1) % colors.length].withValues(alpha: .82),
          Colors.white.withValues(alpha: .86),
          colors[(layer + 4) % colors.length].withValues(alpha: .78),
          colors[(layer + 0) % colors.length].withValues(alpha: .10),
        ],
        stops: const [0, .24, .48, .76, 1],
      ).createShader(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = layer == 0 ? 1.5 : 1
          ..shader = shader,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PrismFramePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.colors != colors;
}
