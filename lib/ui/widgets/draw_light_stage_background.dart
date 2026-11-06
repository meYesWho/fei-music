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

const _iceWhite = Color(0xFFE4FBFF);
const _base = Color(0xFF080D13);
const _particleLimit = 36;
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
        colors: [Color(0xFF171E34), Color(0xFF131526), _base],
        stops: [0, .48, 1],
      ).createShader(bounds),
  );

  // Broad color washes and light shafts retain their display list together.
  // Radial gradients create soft light without blur passes or saveLayer.
  for (final (x, y, width, height, color) in const [
    (.12, -.05, .95, .75, Color(0x6A16CFF1)),
    (.92, .08, 1.05, .85, Color(0x66B02AFF)),
    (.50, .86, 1.30, .32, Color(0x38EF2CBF)),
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
            _iceWhite.withValues(alpha: opacity),
            const Color(0xFF4BE9FF).withValues(alpha: opacity * .40),
            Colors.transparent,
          ],
        ).createShader(shaft.getBounds()),
    );
  }

  // A few fixed points add depth even when motion is disabled.
  final dust = Paint()..color = const Color(0x4075B8E8);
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
  // A visual club-light rhythm, independent of audio analysis. Keep its
  // brightness local to the lasers; never flash the entire screen.
  final pulse = math.pow(math.max(0.0, math.sin(time * 14)), 4).toDouble();
  final source = Offset(
    size.width * (.5 + math.sin(time) * .10),
    size.height * (.12 + math.cos(time) * .025),
  );

  // Group each feather across the fan so four moving lasers stay at three
  // draw calls, with no blur pass or intermediate layer.
  final rayCount = reducedQuality ? 1 : 4;
  final featherPaths = List<Path>.generate(3, (_) => Path());
  for (var ray = 0; ray < rayCount; ray++) {
    final originX = reducedQuality
        ? source.dx
        : size.width * (.10 + ray * .27 + math.sin(time * 2 + ray) * .06);
    final footX =
        size.width * (.10 + ray * .27 + math.sin(time * 2 + ray * 1.4) * .24);
    for (var feather = 0; feather < 3; feather++) {
      final spread = size.width * (.20 - feather * .055);
      featherPaths[feather]
        ..moveTo(originX - size.width * .008, 0)
        ..lineTo(originX + size.width * .008, 0)
        ..lineTo(footX + spread, size.height * .93)
        ..lineTo(footX - spread, size.height * .93)
        ..close();
    }
  }
  for (var feather = 0; feather < featherPaths.length; feather++) {
    final alpha = reducedQuality
        ? .035 + feather * .025
        : (.13 + feather * .07) * (.68 + pulse * .32);
    canvas.drawPath(
      featherPaths[feather],
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            const Color(0xFF16EAFF).withValues(alpha: alpha),
            const Color(0xFFFF2FAF).withValues(alpha: alpha),
            const Color(0xFF8D54FF).withValues(alpha: alpha),
            const Color(0xFF277BFF).withValues(alpha: alpha),
          ],
          stops: const [0, .34, .68, 1],
        ).createShader(bounds),
    );
  }
  canvas.drawCircle(
    source,
    size.shortestSide * .24,
    Paint()
      ..shader =
          RadialGradient(
            colors: [
              _iceWhite.withValues(alpha: reducedQuality ? .14 : .28),
              _iceWhite.withValues(alpha: reducedQuality ? .025 : .065),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(center: source, radius: size.shortestSide * .24),
          ),
  );

  final count = reducedQuality
      ? math.min(18, math.max(10, (size.shortestSide / 38).round()))
      : (size.shortestSide / 20).clamp(20, 28).round();
  final particlePaint = Paint();
  for (var i = 0; i < count; i++) {
    final anchor = _particlePositions[i];
    final x = anchor.dx * size.width;
    final y = anchor.dy * size.height;
    final twinkle = .5 + .5 * math.sin(time * 4 + i * 1.7);
    final bright = i % 13 == 0;
    final radius = bright ? 1.8 : .65 + (i % 5) * .18;
    final drift = reducedQuality ? 2.0 : 6.0;
    final point = Offset(
      x + math.sin(time * 2 + i) * drift,
      y + math.cos(time * 2 + i * .7) * drift * 1.6,
    );
    final alpha = bright ? .55 + twinkle * .30 : .18 + twinkle * .28;
    final particleColor = bright
        ? _iceWhite
        : const [
            Color(0xFF68EFFF),
            Color(0xFFFF53D0),
            Color(0xFFAB83FF),
            Color(0xFF8FBEFF),
          ][i % 4];
    canvas.drawCircle(
      point,
      radius,
      particlePaint..color = particleColor.withValues(alpha: alpha),
    );
    if (bright && !reducedQuality) {
      final length = 4.0 + twinkle * 3;
      particlePaint
        ..color = _iceWhite.withValues(alpha: alpha * .72)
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

  // The paired woofers give the light field a recognizable DJ-booth frame.
  // Their ring sweeps reuse the same timer and stop with reduced motion.
  final speakerRadius = size.shortestSide * .075;
  for (var side = 0; side < 2; side++) {
    final center = Offset(
      size.width * (side == 0 ? .105 : .895),
      size.height * .77,
    );
    final radius = speakerRadius * (.94 + pulse * .06);
    final outer = Rect.fromCircle(center: center, radius: radius);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = reducedQuality ? 1.1 : 1.8
      ..color = const Color(
        0xFF47EAFE,
      ).withValues(alpha: reducedQuality ? .38 : .52 + pulse * .28);
    canvas.drawArc(outer, 0, math.pi * 2, false, ring);
    if (!reducedQuality) {
      ring
        ..color = const Color(0xFFFF45C9).withValues(alpha: .52 + pulse * .28)
        ..strokeWidth = 1.2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * .70),
        time * (side == 0 ? .65 : -.65),
        math.pi * 1.35,
        false,
        ring,
      );
      final grille = Path();
      for (var spoke = 0; spoke < 6; spoke++) {
        final angle = time * .18 + spoke * math.pi / 3;
        final inner = radius * .45;
        final outer = radius * .68;
        grille
          ..moveTo(
            center.dx + math.cos(angle) * inner,
            center.dy + math.sin(angle) * inner,
          )
          ..lineTo(
            center.dx + math.cos(angle) * outer,
            center.dy + math.sin(angle) * outer,
          );
      }
      canvas.drawPath(
        grille,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFF9EF5FF).withValues(alpha: .42)
          ..strokeWidth = .8,
      );
    }
    canvas.drawCircle(
      center,
      radius * .36,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFB6FBFF).withValues(alpha: .55 + pulse * .2),
            const Color(0xFF28385E).withValues(alpha: .65),
          ],
        ).createShader(outer),
    );
  }

  // Fixed-size light choreography, not an audio spectrum. Its small number of
  // bars and rings stays inside the existing paint budget on any screen size.
  final floor = Rect.fromCenter(
    center: Offset(size.width * .5, size.height * .84),
    width: size.width * .82,
    height: size.shortestSide * .14,
  );
  final neon = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = reducedQuality ? 1 : 1.4
    ..shader = LinearGradient(
      colors: [
        const Color(0xFF16EAFF).withValues(alpha: .32 + pulse * .22),
        const Color(0xFFFF2FAF).withValues(alpha: .42 + pulse * .22),
        const Color(0xFF8D54FF).withValues(alpha: .32),
      ],
    ).createShader(floor);
  canvas.drawArc(floor, .08, math.pi - .16, false, neon);
  if (!reducedQuality) {
    canvas.drawArc(
      floor.inflate(size.shortestSide * .025),
      .25,
      math.pi - .5,
      false,
      neon,
    );
    neon.style = PaintingStyle.fill;
    for (var i = 0; i < 10; i++) {
      final wave = .5 + .5 * math.sin(time * 24 + i * .75);
      final height = size.shortestSide * (.015 + wave * .06 + pulse * .02);
      final x = size.width * (.28 + i * .048);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, floor.center.dy - height, size.width * .009, height),
          const Radius.circular(2),
        ),
        neon,
      );
    }
  }
}
