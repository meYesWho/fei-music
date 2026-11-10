import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';

import 'lumiere_stage_scene.dart';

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
/// The shared playback clock drives the volumetric field and illuminated dust.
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
  static Future<ui.FragmentProgram>? _program;
  Timer? _timer;
  LumiereStageClock? _clock;
  ui.FragmentShader? _shader;
  double _phase = 0;
  bool _foreground = true;
  bool _reducedQuality = false;
  bool _motionStopped = false;
  int _slowFrames = 0;
  int _goodFrames = 0;
  int? _healthySinceMicros;

  Duration get _motionInterval => _reducedQuality
      ? const Duration(milliseconds: 120)
      : const Duration(milliseconds: 50);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
    _loadShader();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  Future<void> _loadShader() async {
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'lib/assets/shaders/lumiere_light.frag',
      ));
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
    } catch (error) {
      // A Canvas light-field fallback remains available on unsupported renderers.
      debugPrint('Lumiere shader unavailable: $error');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock = LumiereStageScope.maybeOf(context);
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
    if (_clock != null || !_canAnimate) {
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
    if (_clock != null ||
        !mounted ||
        !_canAnimate ||
        _motionStopped ||
        timings.isEmpty)
      return;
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
    _shader?.dispose();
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
              painter: _LumiereFieldPainter(
                clock: _clock,
                shader: _shader,
                phase: _phase,
                reducedQuality: _reducedQuality,
                fallback: widget.painterBuilder(_phase, _reducedQuality),
              ),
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

class _LumiereFieldPainter extends CustomPainter {
  _LumiereFieldPainter({
    required this.clock,
    required this.shader,
    required this.phase,
    required this.reducedQuality,
    required this.fallback,
  }) : super(repaint: clock);

  final LumiereStageClock? clock;
  final ui.FragmentShader? shader;
  final double phase;
  final bool reducedQuality;
  final CustomPainter fallback;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final frame =
        clock?.frame(size) ??
        LumiereLightFrame.resolve(_fallbackProgram, phase * 24, size);
    final reduced = clock?.reducedQuality ?? reducedQuality;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final effect = shader;
    if (effect != null) {
      frame.writeShader(effect, reducedQuality: reduced);
      canvas.drawRect(Offset.zero & size, Paint()..shader = effect);
    } else if (clock == null) {
      fallback.paint(canvas, size);
      canvas.restore();
      return;
    } else {
      _paintBeams(canvas, frame);
    }
    _paintLightDetails(canvas, frame, reduced);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LumiereFieldPainter oldDelegate) =>
      clock != oldDelegate.clock ||
      shader != oldDelegate.shader ||
      phase != oldDelegate.phase ||
      reducedQuality != oldDelegate.reducedQuality;
}

final _fallbackProgram = LumiereProgram.compile(const [], 'lumiere');

void _paintStageBase(Canvas canvas, Size size) {
  if (size.isEmpty) return;
  canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF0C1026), Color(0xFF050713), Color(0xFF080D1B)],
        stops: [0, .6, 1],
      ).createShader(Offset.zero & size),
  );
}

/// The fallback uses the same beam geometry rather than a separate neon effect.
void _paintBeams(Canvas canvas, LumiereLightFrame frame) {
  final height = frame.size.height;
  for (final beam in frame.beams) {
    final origin = beam.origin * height;
    final end = origin + beam.direction * (height * 1.5);
    final normal = Offset(-beam.direction.dy, beam.direction.dx);
    final near = beam.halfWidth * height;
    final far = (beam.halfWidth + 1.5 * beam.spread).abs() * height;
    final path = Path()
      ..moveTo((origin - normal * near).dx, (origin - normal * near).dy)
      ..lineTo((origin + normal * near).dx, (origin + normal * near).dy)
      ..lineTo((end + normal * far).dx, (end + normal * far).dy)
      ..lineTo((end - normal * far).dx, (end - normal * far).dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(origin, end, [
          beam.color.withValues(alpha: (.32 * beam.intensity).clamp(0.0, .7)),
          beam.color.withValues(alpha: 0),
        ])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
  }
}

void _paintLightDetails(Canvas canvas, LumiereLightFrame frame, bool reduced) {
  final size = frame.size;
  final height = size.height;
  final time = frame.time;
  final paint = Paint();
  final count = reduced ? 36 : 100;
  // Dust is only bright inside a shaft; it does not sparkle everywhere at once.
  for (var i = 0; i < count; i++) {
    final seed = lumiereHash(i + 17);
    final x =
        (lumiereHash(i + 193) * size.width +
        math.sin(time * .13 + seed * 20) * height * .018);
    final y =
        ((seed - time * (.004 + lumiereHash(i + 81) * .009)) % 1) * height;
    final point = Offset(x, y);
    final illumination = frame.lightAt(point);
    final alpha =
        (.035 + illumination * .65) * (.65 + .35 * math.sin(time * .7 + i));
    paint.color = Color.lerp(
      const Color(0xFFC8D6FF),
      LumiereStageColors.lit,
      illumination,
    )!.withValues(alpha: alpha);
    canvas.drawCircle(point, .45 + lumiereHash(i + 43) * 1.1, paint);
  }
  // Fine optical markings around the source, not a full-screen grid.
  final source = frame.glare * height;
  final radius = size.shortestSide * .3;
  final art = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .65
    ..color = const Color(0xFFD1DCFF).withValues(alpha: .14);
  canvas.drawArc(
    Rect.fromCircle(center: source, radius: radius),
    .12,
    math.pi - .24,
    false,
    art,
  );
  for (var i = 1; i < 18; i++) {
    final angle = i / 18 * math.pi;
    final direction = Offset(math.cos(angle), math.sin(angle));
    canvas.drawLine(
      source + direction * (radius - (i % 3 == 0 ? 8 : 4)),
      source + direction * radius,
      art,
    );
  }
  // Sparse foreground bokeh adds depth without passing over the current text.
  if (!reduced) {
    for (var i = 0; i < 4; i++) {
      final seed = lumiereHash(i + 611);
      final point = Offset(
        size.width * (i.isEven ? .06 : .94),
        size.height * ((seed - time * .003) % 1),
      );
      final radius = size.shortestSide * (.025 + seed * .035);
      canvas.drawCircle(
        point,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(
                0xFFC3D6FF,
              ).withValues(alpha: .025 + frame.lightAt(point) * .035),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: point, radius: radius)),
      );
    }
  }
}

void _paintStageMotion(
  Canvas canvas,
  Size size,
  double phase,
  bool reducedQuality,
) {
  if (size.isEmpty) return;
  final frame = LumiereLightFrame.resolve(_fallbackProgram, phase * 24, size);
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  _paintBeams(canvas, frame);
  _paintLightDetails(canvas, frame, reducedQuality);
  canvas.restore();
}
