/*
Adapted from AvaloniaSilkEffects Lumiere / Folia.
MIT License

Copyright (c) 2026 Linsxyx

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../controllers/player_controller.dart';
import '../../models/music_models.dart' as models;

/// Lavender light and cool white keep the stage aligned with the app palette.
abstract final class LumiereStageColors {
  static const light = Color(0xFFCBB5FF);
  static const lit = Color(0xFFE6DCFF);
  static const unlit = Color(0xFFA39CB8);
  static const white = Color(0xFFF6F2FF);
}

// Background, dust and glyphs use this same height-normalized light field.
double lumiereSmooth(double value) {
  final t = value.clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double _fract(double value) => value - value.floorToDouble();

double lumiereHash(double value) {
  var p = _fract(value * .1031);
  p *= p + 33.33;
  p *= p + p;
  return _fract(p);
}

double _noise(double value) {
  final base = value.floorToDouble();
  final k = lumiereSmooth(value - base);
  return ui.lerpDouble(lumiereHash(base), lumiereHash(base + 1), k)!;
}

double _step(double a, double b, double value) =>
    lumiereSmooth((value - a) / (b - a));

int _seedOf(String text) {
  var seed = 2166136261;
  for (final value in text.codeUnits) {
    seed = ((seed ^ value) * 16777619) & 0x7fffffff;
  }
  return seed;
}

enum LumiereTypography { horizontal, crossed, vertical }

class LumiereShot {
  const LumiereShot(this.start, this.end, this.kind);

  final double start;
  final double end;
  final int kind;

  LumiereTypography get typography => switch (kind) {
    0 || 3 => LumiereTypography.crossed,
    5 => LumiereTypography.vertical,
    _ => LumiereTypography.horizontal,
  };
}

/// Compile once per song. Quiet gaps and groups of lines determine the cuts;
/// all subsequent frames are resolved directly from playback time, including seek.
class LumiereProgram {
  const LumiereProgram(this.shots);

  final List<LumiereShot> shots;

  factory LumiereProgram.compile(
    List<models.LyricLine> lines,
    String identity,
  ) {
    final seed = _seedOf(identity);
    if (lines.isEmpty) {
      return LumiereProgram([
        for (var index = 0; index < 80; index++)
          LumiereShot(index * 18.0, (index + 1) * 18.0, (seed + index * 5) % 6),
      ]);
    }
    final starts = <double>[0];
    var count = 0;
    for (var i = 0; i < lines.length; i++) {
      final time = lines[i].time.inMicroseconds / 1000000;
      final previous = i > 0 ? lines[i - 1] : null;
      final gap = previous == null
          ? time
          : time -
                (previous.time +
                            (previous.duration ?? const Duration(seconds: 3)))
                        .inMicroseconds /
                    1000000;
      if (time > starts.last + 5 &&
          (count >= 4 || time - starts.last >= 22 || gap >= 3.5)) {
        starts.add(time);
        count = 0;
      }
      count++;
    }
    return LumiereProgram([
      for (var i = 0; i < starts.length; i++)
        LumiereShot(
          starts[i],
          i + 1 < starts.length ? starts[i + 1] : double.infinity,
          (seed + i * 5) % 6,
        ),
    ]);
  }

  int indexAt(double time) {
    var low = 0;
    var high = shots.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (shots[middle].start <= time) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return math.max(0, low - 1);
  }
}

class LumiereBeam {
  const LumiereBeam({
    required this.origin,
    required this.direction,
    required this.halfWidth,
    required this.spread,
    required this.intensity,
    required this.phase,
    this.length = .85,
    this.softness = .6,
    this.streaks = .6,
    this.frequency = 7,
    this.core = .75,
    this.gobo = false,
    this.color = LumiereStageColors.light,
  });

  final Offset origin;
  final Offset direction;
  final double halfWidth;
  final double spread;
  final double intensity;
  final double phase;
  final double length;
  final double softness;
  final double streaks;
  final double frequency;
  final double core;
  final bool gobo;
  final Color color;

  // Keep this formula in sync with beamMask in lumiere_light.frag.
  double at(Offset p) {
    final delta = p - origin;
    final along = delta.dx * direction.dx + delta.dy * direction.dy;
    if (along <= 0) return 0;
    final perp = -delta.dx * direction.dy + delta.dy * direction.dx;
    final half = (halfWidth + along * spread).abs() + .0001;
    final s = perp.abs() / half;
    final edge = 1 - _step(1 - math.max(softness, .02), 1, s);
    if (edge <= 0) return 0;
    final signed = s * perp.sign;
    final streak = 1 - streaks + streaks * _noise(signed * frequency + phase);
    var mask = 1.0;
    if (gobo) {
      final band = _fract(signed * 3 + phase * .25);
      mask =
          .12 +
          .88 * math.min(1.0, 1 - _step(.49, .61, band) + _step(.94, 1, band));
    }
    return edge *
        streak *
        (1 - core + core * (1 - s * s)) *
        math.exp(-along / length) *
        mask *
        _step(0, halfWidth.abs() * 2 + .01, along) *
        intensity;
  }
}

class LumiereLightFrame {
  const LumiereLightFrame({
    required this.time,
    required this.size,
    required this.beams,
    required this.glare,
    required this.glareGain,
    required this.kind,
  });

  final double time;
  final Size size;
  final List<LumiereBeam> beams;
  final Offset glare;
  final double glareGain;
  final int kind;

  factory LumiereLightFrame.resolve(
    LumiereProgram program,
    double time,
    Size size, {
    bool still = false,
  }) {
    final index = program.indexAt(time);
    final shot = program.shots[index];
    final motion = still ? 0.0 : time;
    final mix = still ? 1.0 : lumiereSmooth((time - shot.start) / .9);
    final aspect = size.width / math.max(1.0, size.height);
    final beams = <LumiereBeam>[];
    void rig(int kind, double gain) {
      if (gain < .001) return;
      void beam(
        double x,
        double y,
        double angle,
        double spread,
        double intensity, {
        double width = .025,
        double sway = .035,
        double offset = 0,
        bool gobo = false,
        Color color = LumiereStageColors.light,
      }) {
        final direction =
            angle + math.sin(motion / 11 * math.pi * 2 + offset) * sway;
        beams.add(
          LumiereBeam(
            origin: Offset(x * aspect, y),
            direction: Offset(math.cos(direction), math.sin(direction)),
            halfWidth: width,
            spread: math.tan(spread),
            intensity: intensity * gain,
            phase: motion * .08 + offset,
            gobo: gobo,
            color: color,
          ),
        );
      }

      const down = math.pi / 2;
      switch (kind) {
        case 0: // 天井: a shaft surrounded by a soft fan.
          beam(.5, -.04, down, .09, 1.15, sway: .055);
          beam(.5, -.04, down, .3, .36, sway: .025);
          beam(.5, -.04, down, .55, .12, sway: .02);
        case 1: // 扇光: three slowly separating shafts.
          for (var i = -1; i <= 1; i++) {
            beam(
              .5,
              -.04,
              down + i * .26,
              .045,
              .85,
              width: .009,
              sway: .055,
              offset: i * .7,
            );
          }
        case 2: // 交汇: crossing lights in ice blue and lavender.
          beam(
            .1,
            .04,
            down - .36,
            .09,
            1.2,
            sway: .08,
            color: const Color(0xFFA5CFFF),
          );
          beam(.9, .04, down + .36, .09, 1.2, sway: .08, offset: math.pi);
        case 3: // 双柱: two parallel top lights.
          beam(.33, -.04, down, .065, 1.0, sway: .065);
          beam(.67, -.04, down, .065, 1.0, sway: .065, offset: math.pi);
        case 4: // 窗隙: shadows inside one broad, dusty shaft.
          beam(
            .2,
            -.06,
            down - .23,
            .32,
            1.3,
            width: .04,
            sway: .025,
            gobo: true,
          );
          beam(.2, -.06, down - .23, .48, .16, sway: .025);
        default: // 放映: a side projector through floating dust.
          beam(-.06, .28, .28, .2, 1.25, sway: .08);
          beam(-.06, .28, .28, .36, .24, sway: .08);
      }
    }

    if (index > 0 && mix < 1) rig(program.shots[index - 1].kind, 1 - mix);
    rig(shot.kind, mix);
    Offset glareOf(int kind) => switch (kind) {
      4 => Offset(aspect * .2, 0),
      5 => const Offset(0, .28),
      _ => Offset(aspect * .5, 0),
    };
    final glare = index == 0
        ? glareOf(shot.kind)
        : Offset.lerp(
            glareOf(program.shots[index - 1].kind),
            glareOf(shot.kind),
            still ? 1 : lumiereSmooth((time - shot.start) / 1.6),
          )!;
    return LumiereLightFrame(
      time: motion,
      size: size,
      beams: beams,
      glare: glare,
      glareGain: shot.kind == 3 ? .3 : .9,
      kind: shot.kind,
    );
  }

  double lightAt(Offset pixel) {
    final point = pixel / math.max(1.0, size.height);
    var light = 0.0;
    for (final beam in beams) {
      light += beam.at(point);
    }
    return 1 - math.exp(-light);
  }

  /// GLSL uniform order is deliberately identical to LumiereLightField.cs.
  void writeShader(ui.FragmentShader shader, {bool reducedQuality = false}) {
    var index = 0;
    void values(List<double> data) {
      for (final value in data) {
        shader.setFloat(index++, value);
      }
    }

    values([1]); // uAlpha
    for (var group = 0; group < 6; group++) {
      for (var i = 0; i < 6; i++) {
        if (i >= beams.length) {
          values([0, 0, 0, 0]);
          continue;
        }
        final b = beams[i];
        values(switch (group) {
          0 => [b.origin.dx, b.origin.dy, b.direction.dx, b.direction.dy],
          1 => [b.halfWidth, b.spread, b.softness, b.length],
          2 => [b.intensity, b.streaks, b.frequency, b.phase],
          3 => [b.color.r, b.color.g, b.color.b, b.core],
          4 => [b.gobo ? 1 : 0, 6, .55, b.phase * .25],
          _ => [0, 0, 0, 0],
        });
      }
    }
    values([size.width, size.height, time, beams.length.toDouble()]); // uFrame
    values([1.05, .12, 2.4, .9]); // uFogA
    values([.008, -.04, .035, reducedQuality ? 2 : 4]); // uFogB
    values([.8, .74, 1]); // uFogColor
    values([glare.dx, glare.dy, .12, glareGain]);
    values([.45, 0, 0, 0]); // uGlareB
    values([
      LumiereStageColors.light.r,
      LumiereStageColors.light.g,
      LumiereStageColors.light.b,
    ]); // uGlareColor
    values([0, 0, 0, 0]); // uDark: base is cached behind the shader
    values([0, 0, 0, 0]); // uCaustic
    values([0, 0, 1, 1]); // uCausticFloor
    values([0, 0, 0, 0]); // uCausticB
    values([0, 0, 0, 0]); // uWave
    values([0, 0, 1, 0]); // uWaveB
    values([
      size.width / math.max(1.0, size.height) * .5,
      .5,
      .4,
      .25,
    ]); // uShield
    values([.45, 0, 0, 0]); // uShieldB
  }
}

/// One clock for the light field and glyphs, sampled from actual playback time.
class LumiereStageClock extends ChangeNotifier {
  double time = 0;
  bool still = false;
  bool reducedQuality = false;
  LumiereProgram program = LumiereProgram.compile(const [], 'lumiere');
  LumiereLightFrame? _cached;
  final GlobalKey surfaceKey = GlobalKey();

  void refresh(double position) {
    time = math.max(0, position);
    _cached = null;
    notifyListeners();
  }

  LumiereLightFrame frame(Size size) {
    if (_cached == null || _cached!.size != size) {
      _cached = LumiereLightFrame.resolve(program, time, size, still: still);
    }
    return _cached!;
  }

  RenderBox? get surface {
    final render = surfaceKey.currentContext?.findRenderObject();
    return render is RenderBox && render.hasSize ? render : null;
  }
}

class LumiereStageScope extends StatefulWidget {
  const LumiereStageScope({
    super.key,
    required this.player,
    required this.child,
  });

  final PlayerController player;
  final Widget child;

  static LumiereStageClock? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StageClockScope>()?.clock;

  @override
  State<LumiereStageScope> createState() => _LumiereStageScopeState();
}

class _LumiereStageScopeState extends State<LumiereStageScope> {
  final _clock = LumiereStageClock();
  late final Ticker _ticker;
  List<models.LyricLine> _lyrics = const [];
  String? _identity;
  int _slow = 0;
  int _healthy = 0;

  @override
  void initState() {
    super.initState();
    _ticker = Ticker((_) => _sample());
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
    widget.player.addListener(_sync);
    widget.player.positionNotifier.addListener(_onPositionChanged);
    _syncProgram();
    _sample();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock.still = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(covariant LumiereStageScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_sync);
      oldWidget.player.positionNotifier.removeListener(_onPositionChanged);
      widget.player.addListener(_sync);
      widget.player.positionNotifier.addListener(_onPositionChanged);
    }
    _sync();
  }

  void _syncProgram() {
    final song = widget.player.currentSong;
    final identity = '${song?.source}:${song?.hash}:${song?.id}';
    if (identity != _identity || !listEquals(_lyrics, widget.player.lyrics)) {
      _identity = identity;
      _lyrics = List.of(widget.player.lyrics);
      _clock.program = LumiereProgram.compile(_lyrics, identity);
    }
  }

  bool get _running =>
      widget.player.drawLightLyricsEnabled &&
      widget.player.isPlaying &&
      !widget.player.isScrubbing;

  void _sync() {
    _syncProgram();
    _sample();
    // Keep glyphs and light on vsync even when reducing rendering detail.
    // Timer sampling introduces uneven frames and caps motion at 12–30 fps.
    if (_running && !_clock.still) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void _onPositionChanged() {
    if (!_ticker.isActive) _sample();
  }

  void _sample() {
    if (!widget.player.drawLightLyricsEnabled) return;
    _clock.refresh(widget.player.smoothPosition.inMicroseconds / 1000000);
  }

  void _onTimings(List<ui.FrameTiming> timings) {
    if (!mounted || !_running || _clock.still) return;
    final refreshRate = View.of(context).display.refreshRate;
    final budgetMicros = 1000000 / (refreshRate > 0 ? refreshRate : 60);
    for (final timing in timings) {
      // UI and raster work are pipelined. Either stage missing the actual
      // display deadline matters, rather than their sum against a fixed 24ms.
      final workMicros = math.max(
        timing.buildDuration.inMicroseconds,
        timing.rasterDuration.inMicroseconds,
      );
      final slow = workMicros > budgetMicros * 1.05;
      _slow = slow ? _slow + 1 : 0;
      _healthy = workMicros < budgetMicros * .7 ? _healthy + 1 : 0;
      if (!_clock.reducedQuality && _slow >= 4) {
        _clock.reducedQuality = true;
        _healthy = 0;
        _sync();
        break;
      }
      if (_clock.reducedQuality && _healthy >= 300) {
        _clock.reducedQuality = false;
        _slow = 0;
        _sync();
        break;
      }
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_sync);
    widget.player.positionNotifier.removeListener(_onPositionChanged);
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _StageClockScope(
    clock: _clock,
    child: SizedBox.expand(key: _clock.surfaceKey, child: widget.child),
  );
}

class _StageClockScope extends InheritedWidget {
  const _StageClockScope({required this.clock, required super.child});
  final LumiereStageClock clock;

  @override
  bool updateShouldNotify(_StageClockScope oldWidget) =>
      clock != oldWidget.clock;
}
