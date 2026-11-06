import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';

/// The full player owns this canvas; lyrics remain transparent above it.
class DrawLightStageBackground extends StatelessWidget {
  const DrawLightStageBackground({super.key, this.isPlaying = true});

  final bool isPlaying;

  static CustomPainter _painter(double phase, bool reducedQuality) =>
      DrawLightStageMotionPainter(phase: phase, reducedQuality: reducedQuality);

  @override
  Widget build(BuildContext context) => StageBackgroundCanvas(
    isPlaying: isPlaying,
    painterBuilder: _painter,
    basePainterBuilder: () => const DrawLightStageBasePainter(),
  );
}

/// The static layer retains its display list in a separate repaint boundary.
/// Only the light and dust layer updates while music is playing.
class StageBackgroundCanvas extends StatefulWidget {
  const StageBackgroundCanvas({
    super.key,
    required this.isPlaying,
    required this.painterBuilder,
    required this.basePainterBuilder,
  });

  final bool isPlaying;
  final CustomPainter Function(double phase, bool reducedQuality)
  painterBuilder;
  final CustomPainter Function() basePainterBuilder;

  @override
  State<StageBackgroundCanvas> createState() => _StageBackgroundCanvasState();
}

class _StageBackgroundCanvasState extends State<StageBackgroundCanvas>
    with WidgetsBindingObserver {
  Timer? _timer;
  double _phase = 0;
  bool _foreground = true;
  bool _reducedQuality = false;
  bool _motionStopped = false;
  int _slowFrames = 0;
  int _goodFrames = 0;
  int? _healthySinceMicros;

  Duration get _motionInterval => _reducedQuality
      ? const Duration(milliseconds: 125)
      : const Duration(milliseconds: 50);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant StageBackgroundCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTimer();
  }

  bool get _canAnimate =>
      widget.isPlaying &&
      _foreground &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.valuesOf(context).enabled;

  void _syncTimer() {
    if (!_canAnimate) {
      _timer?.cancel();
      _timer = null;
      _slowFrames = 0;
      _goodFrames = 0;
      _healthySinceMicros = null;
      return;
    }
    if (_timer == null && !_motionStopped) _startTimer();
  }

  void _startTimer() {
    final interval = _motionInterval;
    _timer = Timer.periodic(interval, (_) {
      if (!mounted || !_canAnimate) return;
      setState(() {
        _phase = (_phase + interval.inMicroseconds / 24000000) % 1;
      });
    });
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (_canAnimate && !_motionStopped) _startTimer();
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!mounted || !_canAnimate || _motionStopped || timings.isEmpty) return;
    var qualityChanged = false;
    for (final timing in timings) {
      final workMicros =
          timing.buildDuration.inMicroseconds +
          timing.rasterDuration.inMicroseconds;
      if (workMicros > 24000) {
        _slowFrames++;
        _goodFrames = 0;
        _healthySinceMicros = null;
        if (!_reducedQuality && _slowFrames >= 3) {
          _reducedQuality = true;
          _slowFrames = 0;
          qualityChanged = true;
          // Remaining timings in this batch were produced before the slower
          // painter existed. Evaluate them only after a reduced frame runs.
          break;
        } else if (_reducedQuality && _slowFrames >= 6) {
          // Keep the last complete stage frame. Do not repeatedly restart a
          // struggling device's animation during this visit to the player.
          _motionStopped = true;
          qualityChanged = true;
          break;
        }
      } else {
        _slowFrames = 0;
        if (_reducedQuality && workMicros < 12000) {
          _goodFrames++;
          final frameTime = timing.timestampInMicroseconds(
            FramePhase.vsyncStart,
          );
          _healthySinceMicros ??= frameTime;
          // Require a sustained quiet period before increasing work again.
          // Other UI animations must not cause rapid quality oscillation.
          if (_goodFrames >= 60 &&
              frameTime - _healthySinceMicros! >= 10000000) {
            _reducedQuality = false;
            _goodFrames = 0;
            _healthySinceMicros = null;
            qualityChanged = true;
            break;
          }
        } else {
          _goodFrames = 0;
          _healthySinceMicros = null;
        }
      }
    }
    if (qualityChanged) {
      _restartTimer();
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: widget.basePainterBuilder(),
              isComplex: true,
              size: Size.infinite,
            ),
          ),
          RepaintBoundary(
            child: CustomPaint(
              painter: widget.painterBuilder(_phase, _reducedQuality),
              size: Size.infinite,
            ),
          ),
        ],
      ),
    ),
  );
}

class DrawLightStageBasePainter extends CustomPainter {
  const DrawLightStageBasePainter();

  @override
  void paint(Canvas canvas, Size size) => _paintStageBase(canvas, size);

  @override
  bool shouldRepaint(covariant DrawLightStageBasePainter oldDelegate) => false;
}

/// Combined painter retained for callers and paint-budget tests.
class DrawLightStagePainter extends CustomPainter {
  const DrawLightStagePainter({this.phase = 0, this.reducedQuality = false});

  final double phase;
  final bool reducedQuality;

  @override
  void paint(Canvas canvas, Size size) {
    _paintStageBase(canvas, size);
    _paintStageMotion(canvas, size, phase, reducedQuality);
  }

  @override
  bool shouldRepaint(covariant DrawLightStagePainter oldDelegate) =>
      phase != oldDelegate.phase ||
      reducedQuality != oldDelegate.reducedQuality;
}

/// Motion-only painter used above the cached static layer.
class DrawLightStageMotionPainter extends DrawLightStagePainter {
  const DrawLightStageMotionPainter({super.phase, super.reducedQuality});

  @override
  void paint(Canvas canvas, Size size) =>
      _paintStageMotion(canvas, size, phase, reducedQuality);
}

const _warmWhite = Color(0xFFFFEDD0);
const _base = Color(0xFF080D13);
const _particleLimit = 48;
final _particlePositions = List<Offset>.generate(
  _particleLimit,
  (index) =>
      Offset(((index * 37 + 11) % 101) / 100, ((index * 61 + 19) % 103) / 102),
);

void _paintStageBase(Canvas canvas, Size size) {
  if (size.isEmpty) return;
  final bounds = Offset.zero & size;
  canvas.drawRect(bounds, Paint()..color = _base);
  canvas.drawRect(
    bounds,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF25343A), Color(0xFF111C23), _base],
        stops: [0, .48, 1],
      ).createShader(bounds),
  );

  // Broad color washes and light shafts retain their display list together.
  // Radial gradients create soft light without blur passes or saveLayer.
  for (final (x, y, width, height, color) in const [
    (.12, -.05, .95, .75, Color(0x407CB8C8)),
    (.92, .08, 1.05, .85, Color(0x466A496E)),
    (.50, .86, 1.30, .32, Color(0x287D9EAA)),
  ]) {
    final glow = Rect.fromCenter(
      center: Offset(size.width * x, size.height * y),
      width: size.width * width,
      height: size.height * height,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(glow),
    );
  }

  for (final (x, width, opacity) in const [
    (.10, .10, .06),
    (.30, .075, .09),
    (.51, .13, .13),
    (.73, .08, .07),
    (.91, .11, .04),
  ]) {
    final top = size.width * x;
    final shaft = Path()
      ..moveTo(top - width * size.width * .25, 0)
      ..lineTo(top + width * size.width * .25, 0)
      ..lineTo(top + width * size.width, size.height * .88)
      ..lineTo(top - width * size.width, size.height * .88)
      ..close();
    canvas.drawPath(
      shaft,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -1),
          radius: 1.8,
          colors: [
            _warmWhite.withValues(alpha: opacity),
            const Color(0xFFB1C5C3).withValues(alpha: opacity * .32),
            Colors.transparent,
          ],
        ).createShader(shaft.getBounds()),
    );
  }

  // A few fixed points add depth even when motion is disabled.
  final dust = Paint()..color = const Color(0x26E9D9BB);
  for (var i = 0; i < 8; i++) {
    final anchor = _particlePositions[i * 5];
    canvas.drawCircle(
      Offset(anchor.dx * size.width, anchor.dy * size.height),
      .45 + (i % 3) * .15,
      dust,
    );
  }

  canvas.drawRect(
    bounds,
    Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, -.28),
        radius: 1.05,
        colors: [Colors.transparent, Color(0x5502070D)],
        stops: [0.54, 1],
      ).createShader(bounds),
  );
}

void _paintStageMotion(
  Canvas canvas,
  Size size,
  double phase,
  bool reducedQuality,
) {
  if (size.isEmpty) return;
  final bounds = Offset.zero & size;
  final time = phase * math.pi * 2;
  final source = Offset(
    size.width * (.5 + math.sin(time) * .10),
    size.height * (.12 + math.cos(time) * .025),
  );

  // A narrow moving highlight keeps the stage alive without repainting the
  // expensive base gradients and broad shafts.
  final shaft = Path()
    ..moveTo(source.dx - size.width * .018, 0)
    ..lineTo(source.dx + size.width * .018, 0)
    ..lineTo(source.dx + size.width * .13, size.height * .88)
    ..lineTo(source.dx - size.width * .13, size.height * .88)
    ..close();
  canvas.drawPath(
    shaft,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          _warmWhite.withValues(alpha: reducedQuality ? .035 : .07),
          const Color(
            0xFFB1C5C3,
          ).withValues(alpha: reducedQuality ? .012 : .025),
          Colors.transparent,
        ],
      ).createShader(bounds),
  );
  canvas.drawCircle(
    source,
    size.shortestSide * .24,
    Paint()
      ..shader =
          RadialGradient(
            colors: [
              _warmWhite.withValues(alpha: reducedQuality ? .10 : .18),
              _warmWhite.withValues(alpha: reducedQuality ? .02 : .045),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(center: source, radius: size.shortestSide * .24),
          ),
  );

  final count = reducedQuality
      ? math.min(18, math.max(10, (size.shortestSide / 38).round()))
      : (size.shortestSide / 20).clamp(20, _particleLimit).round();
  final particlePaint = Paint();
  for (var i = 0; i < count; i++) {
    final anchor = _particlePositions[i];
    final x = anchor.dx * size.width;
    final y = anchor.dy * size.height;
    final twinkle = .5 + .5 * math.sin(time + i * 1.7);
    final bright = i % 13 == 0;
    final radius = bright ? 1.1 : .35 + (i % 5) * .10;
    final drift = reducedQuality ? 1.5 : 3.0;
    final point = Offset(x + math.sin(time + i) * drift, y);
    final alpha = bright ? .38 + twinkle * .28 : .10 + twinkle * .20;
    canvas.drawCircle(
      point,
      radius,
      particlePaint
        ..color = (bright ? _warmWhite : const Color(0xFFAEC4C4)).withValues(
          alpha: alpha,
        ),
    );
    if (bright && !reducedQuality) {
      final length = 3.5 + twinkle * 2;
      particlePaint
        ..color = _warmWhite.withValues(alpha: alpha * .72)
        ..strokeWidth = .6;
      canvas.drawLine(
        point - Offset(length, 0),
        point + Offset(length, 0),
        particlePaint,
      );
      canvas.drawLine(
        point - Offset(0, length),
        point + Offset(0, length),
        particlePaint,
      );
    }
  }
}
