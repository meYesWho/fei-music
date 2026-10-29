import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

/// A moving glass lens behind the navigation targets. Only tab changes tick.
class LiquidNavigationTrack extends StatefulWidget {
  const LiquidNavigationTrack({
    super.key,
    required this.selectedIndex,
    required this.effectsEnabled,
    required this.child,
    this.centerWidth = 54,
  });

  final int selectedIndex;
  final bool effectsEnabled;
  final Widget child;
  final double centerWidth;

  @override
  State<LiquidNavigationTrack> createState() => _LiquidNavigationTrackState();
}

class _LiquidNavigationTrackState extends State<LiquidNavigationTrack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  late double _from;
  late double _to;

  double get _position =>
      lerpDouble(_from, _to, Curves.easeOutCubic.transform(_motion.value))!;

  @override
  void initState() {
    super.initState();
    _from = _to = widget.selectedIndex.toDouble();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(LiquidNavigationTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _from = _position;
      _to = widget.selectedIndex.toDouble();
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final animate =
        widget.effectsEnabled && !MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final tabWidth = (constraints.maxWidth - widget.centerWidth) / 2;
        return Stack(
          fit: StackFit.expand,
          children: [
            // The decorative lens never participates in navigation hit testing.
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _motion,
                builder: (context, _) {
                  final position = animate ? _position : _to;
                  final wave = animate
                      ? math.sin(_motion.value * math.pi)
                      : 0.0;
                  final stretch = wave * math.min(26, tabWidth * .2);
                  final width = tabWidth - 12 + stretch;
                  final left =
                      6 +
                      position * (tabWidth + widget.centerWidth) -
                      stretch / 2;
                  return Stack(
                    children: [
                      Positioned(
                        key: const ValueKey('liquid-nav-lens'),
                        left: left,
                        top: 5 + wave * 1.5,
                        width: width,
                        bottom: 5 + wave * 1.5,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(40),
                            boxShadow: [
                              BoxShadow(
                                color: scheme.primary.withValues(
                                  alpha: dark ? .18 : .12,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: ClipPath(
                            clipper: _DropletClipper(
                              wave * (_to >= _from ? 1 : -1),
                            ),
                            child: BackdropFilter(
                              enabled: widget.effectsEnabled,
                              filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                              child: CustomPaint(
                                foregroundPainter: _LensEdgePainter(
                                  scheme.primary,
                                  dark,
                                  wave,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      stops: const [0, .24, .55, 1],
                                      colors: [
                                        Colors.white.withValues(
                                          alpha: dark ? .22 : .8,
                                        ),
                                        scheme.primary.withValues(
                                          alpha: dark ? .18 : .08,
                                        ),
                                        scheme.primary.withValues(
                                          alpha: dark ? .1 : .14,
                                        ),
                                        Colors.white.withValues(
                                          alpha: dark ? .13 : .65,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            widget.child,
          ],
        );
      },
    );
  }
}

class _DropletClipper extends CustomClipper<Path> {
  const _DropletClipper(this.bend);
  final double bend;

  @override
  Path getClip(Size size) {
    final r = size.height / 2;
    final skew = bend * 5;
    return Path()
      ..moveTo(r, 0)
      ..cubicTo(size.width * .55, skew, size.width - r, 0, size.width - r, 0)
      ..cubicTo(
        size.width + skew,
        0,
        size.width - skew,
        size.height,
        size.width - r,
        size.height,
      )
      ..cubicTo(
        size.width * .45,
        size.height - skew,
        r,
        size.height,
        r,
        size.height,
      )
      ..cubicTo(-skew, size.height, skew, 0, r, 0)
      ..close();
  }

  @override
  bool shouldReclip(_DropletClipper oldClipper) => oldClipper.bend != bend;
}

class _LensEdgePainter extends CustomPainter {
  const _LensEdgePainter(this.tint, this.dark, this.wave);
  final Color tint;
  final bool dark;
  final double wave;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.8);
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .95),
            tint.withValues(alpha: .12),
            Colors.white.withValues(alpha: dark ? .35 : .8),
          ],
        ).createShader(rect),
    );
    final glint = Path()
      ..moveTo(size.height * .48, 3)
      ..quadraticBezierTo(
        size.width * (.48 + wave * .1),
        1,
        size.width - size.height * .48,
        3,
      );
    canvas.drawPath(
      glint,
      Paint()
        ..color = Colors.white.withValues(alpha: dark ? .42 : .95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LensEdgePainter oldDelegate) =>
      oldDelegate.tint != tint ||
      oldDelegate.dark != dark ||
      oldDelegate.wave != wave;
}
