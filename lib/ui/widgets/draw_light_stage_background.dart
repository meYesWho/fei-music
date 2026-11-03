import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The full player owns this canvas; lyrics remain transparent above it.
class DrawLightStageBackground extends StatefulWidget {
  const DrawLightStageBackground({super.key});

  @override
  State<DrawLightStageBackground> createState() =>
      _DrawLightStageBackgroundState();
}

class _DrawLightStageBackgroundState extends State<DrawLightStageBackground>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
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
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _animation,
          builder: (context, _) => CustomPaint(
            painter: DrawLightStagePainter(phase: _animation.value),
            size: Size.infinite,
          ),
        ),
      ),
    ),
  );
}

class DrawLightStagePainter extends CustomPainter {
  const DrawLightStagePainter({this.phase = 0});

  final double phase;
  static const _warmWhite = Color(0xFFFFEDD0);

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final time = phase * math.pi * 2;
    canvas.drawRect(bounds, Paint()..color = const Color(0xFF090A0C));
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.65, -.3),
          radius: 1.45,
          colors: [Color(0xFF292A28), Color(0xFF101113), Color(0xFF090A0C)],
        ).createShader(bounds),
    );

    // Broad halftone fields echo the stage backdrop without a visible panel edge.
    const columns = 90;
    final spacing = math.max(6.0, size.width / columns);
    final dots = Paint();
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        final nx = x / size.width;
        final ny = y / size.height;
        final field = math.sin(nx * 13 + ny * 7) * math.cos(ny * 11 - nx * 4);
        if (field < -.12) continue;
        dots.color = const Color(
          0xFF96968A,
        ).withValues(alpha: (.018 + field * .045).clamp(0.0, .065));
        canvas.drawCircle(Offset(x, y), spacing * .19, dots);
      }
    }

    // Narrow, downward light shafts drift by only a few pixels over 18 seconds.
    for (final (x, width, opacity) in [
      (.16, .024, .045),
      (.49, .018, .12),
      (.515, .011, .09),
      (.72, .032, .035),
    ]) {
      final top = size.width * (x + math.sin(time + x * 8) * .008);
      final bottom = top + math.sin(time + x * 5) * size.width * .018;
      final shaft = Path()
        ..moveTo(top - width * size.width * .2, 0)
        ..lineTo(top + width * size.width * .2, 0)
        ..lineTo(bottom + width * size.width, size.height)
        ..lineTo(bottom - width * size.width, size.height)
        ..close();
      canvas.drawPath(
        shaft,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _warmWhite.withValues(alpha: opacity),
              _warmWhite.withValues(alpha: opacity * .35),
              Colors.transparent,
            ],
          ).createShader(bounds),
      );
    }

    final random = math.Random(27);
    final count = (size.width * size.height / 4300).clamp(48, 260).round();
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final twinkle = .5 + .5 * math.sin(time + random.nextDouble() * 6.28);
      final bright = i % 13 == 0;
      final radius = bright ? 1.1 : .35 + random.nextDouble() * .45;
      final point = Offset(x, y);
      final alpha = bright ? .38 + twinkle * .28 : .10 + twinkle * .20;
      canvas.drawCircle(
        point,
        bright ? 7 : 2,
        Paint()
          ..color = _warmWhite.withValues(alpha: alpha * .2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(
        point,
        radius,
        Paint()..color = _warmWhite.withValues(alpha: alpha),
      );
      if (bright) {
        final star = Paint()
          ..color = _warmWhite.withValues(alpha: alpha * .8)
          ..strokeWidth = .6;
        final length = 3.5 + twinkle * 2;
        canvas.drawLine(
          point - Offset(length, 0),
          point + Offset(length, 0),
          star,
        );
        canvas.drawLine(
          point - Offset(0, length),
          point + Offset(0, length),
          star,
        );
      }
    }

    final inset = math.min(size.width, size.height) * .055;
    final length = math.min(size.width, size.height) * .035;
    final corners = Paint()
      ..color = _warmWhite.withValues(alpha: .26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final (x, y, dx, dy) in [
      (inset, inset, 1.0, 1.0),
      (size.width - inset, inset, -1.0, 1.0),
      (inset, size.height - inset, 1.0, -1.0),
      (size.width - inset, size.height - inset, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + length * dy)
          ..lineTo(x, y)
          ..lineTo(x + length * dx, y),
        corners,
      );
    }
  }

  @override
  bool shouldRepaint(covariant DrawLightStagePainter oldDelegate) =>
      phase != oldDelegate.phase;
}
