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

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';

import 'lumiere_stage_scene.dart';

/// Glyphs are slices of a cached, fully shaped paragraph, not separate widgets.
/// All motion is a function of the lyric clock, so seeking needs no replay.
class LumiereLyricCanvas extends StatefulWidget {
  const LumiereLyricCanvas({
    super.key,
    required this.controller,
    required this.onSeek,
    required this.scale,
    required this.compact,
    required this.lineGap,
    required this.isPlaying,
  });

  final LyricController controller;
  final ValueChanged<Duration> onSeek;
  final double scale;
  final bool compact;
  final double lineGap;
  final bool isPlaying;

  @override
  State<LumiereLyricCanvas> createState() => _LumiereLyricCanvasState();
}

class _LumiereLyricCanvasState extends State<LumiereLyricCanvas> {
  final _cache = _LyricAtlasCache();
  _LumiereLyricPainter? _painter;
  @override
  void initState() {
    super.initState();
    _cache.prepareHalo();
    widget.controller.lyricNotifier.addListener(_onLyrics);
  }

  void _onLyrics() {
    _cache.clear();
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant LumiereLyricCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.lyricNotifier.removeListener(_onLyrics);
      widget.controller.lyricNotifier.addListener(_onLyrics);
      _cache.clear();
    }
  }

  @override
  void dispose() {
    widget.controller.lyricNotifier.removeListener(_onLyrics);
    _cache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clock = LumiereStageScope.maybeOf(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    final style = DefaultTextStyle.of(context).style.copyWith(
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: Colors.white,
      shadows: const [],
      decoration: TextDecoration.none,
    );
    final painter = _LumiereLyricPainter(
      controller: widget.controller,
      clock: clock,
      cache: _cache,
      scale: widget.scale,
      compact: widget.compact,
      lineGap: widget.lineGap,
      still: still,
      direction: Directionality.of(context),
      textScaler: scaler,
      pixelRatio: MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0),
      style: style,
      stageOffset: () {
        final box = context.findRenderObject();
        final surface = clock?.surface;
        if (box is RenderBox && box.attached && surface != null) {
          return box.localToGlobal(Offset.zero, ancestor: surface);
        }
        return Offset.zero;
      },
    );
    _painter = painter;
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final line = _painter?.lineAt(details.localPosition);
          if (line != null) widget.onSeek(line.start);
        },
        child: RepaintBoundary(
          child: CustomPaint(painter: painter, size: Size.infinite),
        ),
      ),
    );
  }
}

class _Glyph {
  _Glyph(this.text, this.box, this.start, this.end, this.seed);
  final String text;
  final Rect box;
  final double start;
  final double end;
  final double seed;
  late final bool drawable = text.trim().isNotEmpty;
}

class _LyricAtlas {
  _LyricAtlas({
    required this.line,
    required Duration? next,
    required this.width,
    required this.style,
    required this.direction,
    required this.textScaler,
    required this.pixelRatio,
  }) : painter = TextPainter(
         text: TextSpan(text: line.text, style: style),
         textDirection: direction,
         textScaler: textScaler,
         maxLines: 2,
         textAlign: TextAlign.center,
       ) {
    painter.layout(maxWidth: width);
    var font = style.fontSize ?? 28;
    // Two lines keep long sentences legible instead of shrinking every line.
    for (var i = 0; i < 8 && painter.didExceedMaxLines; i++) {
      font *= .88;
      painter.text = TextSpan(
        text: line.text,
        style: style.copyWith(fontSize: font),
      );
      painter.layout(maxWidth: width);
    }
    fontSize = font;
    final graphemes = line.text.characters.toList(growable: false);
    final begin = line.start.inMicroseconds / 1000000;
    final end = math.max(
      begin + .1,
      (line.end ?? next ?? line.start + const Duration(seconds: 5))
              .inMicroseconds /
          1000000,
    );
    final starts = List<double>.generate(
      graphemes.length,
      (i) => begin + (end - begin) * i / math.max(1, graphemes.length),
    );
    final ends = List<double>.generate(
      graphemes.length,
      (i) => begin + (end - begin) * (i + 1) / math.max(1, graphemes.length),
    );
    var cursor = 0;
    for (final word in line.words ?? const <LyricWord>[]) {
      final letters = word.text.characters.toList(growable: false);
      if (letters.isEmpty) continue;
      var match = -1;
      for (
        var index = cursor;
        index + letters.length <= graphemes.length;
        index++
      ) {
        var equal = true;
        for (var j = 0; j < letters.length; j++) {
          if (graphemes[index + j] != letters[j]) {
            equal = false;
            break;
          }
        }
        if (equal) {
          match = index;
          break;
        }
      }
      if (match < 0) continue;
      final from = word.start.inMicroseconds / 1000000;
      final to = math.max(
        from,
        (word.end ??
                    line.end ??
                    next ??
                    line.start + const Duration(seconds: 5))
                .inMicroseconds /
            1000000,
      );
      for (var gap = cursor; gap < match; gap++) {
        starts[gap] = from;
        ends[gap] = from;
      }
      for (var j = 0; j < letters.length; j++) {
        starts[match + j] = from + (to - from) * j / letters.length;
        ends[match + j] = from + (to - from) * (j + 1) / letters.length;
      }
      cursor = match + letters.length;
    }
    final glyphs = <_Glyph>[];
    var offset = 0;
    var seed = 0.0;
    for (final unit in line.text.codeUnits) {
      seed = (seed * 31 + unit) % 100003;
    }
    for (var i = 0; i < graphemes.length; i++) {
      final nextOffset = offset + graphemes[i].length;
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: offset, extentOffset: nextOffset),
      );
      if (boxes.isNotEmpty) {
        glyphs.add(
          _Glyph(
            graphemes[i],
            boxes.first.toRect(),
            starts[i],
            ends[i],
            lumiereHash(seed + i * 17),
          ),
        );
      }
      offset = nextOffset;
    }
    this.glyphs = glyphs;
    _starPaths = List<Path?>.filled(glyphs.length, null);
    sources = [
      for (final glyph in glyphs)
        Rect.fromLTRB(
          (glyph.box.left + 2) * pixelRatio,
          (glyph.box.top + 2) * pixelRatio,
          (glyph.box.right + 2) * pixelRatio,
          (glyph.box.bottom + 2) * pixelRatio,
        ),
    ];
    final letters = glyphs.where((g) => g.text.trim().isNotEmpty).toList();
    canBeVertical =
        letters.isNotEmpty &&
        letters.length <= 18 &&
        letters.where((g) => g.text.runes.first >= 0x2e80).length /
                letters.length >
            .65;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);
    painter.paint(canvas, const Offset(2, 2));
    final picture = recorder.endRecording();
    try {
      image = picture.toImageSync(
        math.max(1, ((painter.width + 4) * pixelRatio).ceil()),
        math.max(1, ((painter.height + 4) * pixelRatio).ceil()),
      );
    } finally {
      picture.dispose();
    }
  }

  final LyricLine line;
  final double width;
  final TextStyle style;
  final TextDirection direction;
  final TextScaler textScaler;
  final double pixelRatio;
  final TextPainter painter;
  late final double fontSize;
  late final List<_Glyph> glyphs;
  late final List<Rect> sources;
  late final List<Path?> _starPaths;
  late final ui.Image image;

  late final bool canBeVertical;

  Path starFor(int index) {
    final cached = _starPaths[index];
    if (cached != null) return cached;
    final seed = glyphs[index].seed;
    final radius = fontSize * (.08 + seed * .08);
    final center = Offset(fontSize * (seed - .5) * .65, -fontSize * .25);
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * .15, center.dy - radius * .15)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx + radius * .15, center.dy + radius * .15)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * .15, center.dy + radius * .15)
      ..lineTo(center.dx - radius, center.dy)
      ..lineTo(center.dx - radius * .15, center.dy - radius * .15)
      ..close();
    _starPaths[index] = path;
    return path;
  }

  void dispose() {
    image.dispose();
    painter.dispose();
  }
}

typedef _AtlasLayout = ({
  double width,
  TextStyle style,
  TextDirection direction,
  TextScaler textScaler,
  double pixelRatio,
});

class _LyricPaintBuffers {
  final paint = Paint()..filterQuality = FilterQuality.low;
  final starPaint = Paint();
  final transforms = <ui.RSTransform>[];
  final sources = <Rect>[];
  final colors = <Color>[];
  final ghostTransforms = <ui.RSTransform>[];
  final ghostSources = <Rect>[];
  final ghostColors = <Color>[];
  final haloTransforms = <ui.RSTransform>[];
  final haloSources = <Rect>[];
  final haloColors = <Color>[];
  final stars = <({Offset point, double rotation, Path path, Color color})>[];

  void reset() {
    transforms.clear();
    sources.clear();
    colors.clear();
    ghostTransforms.clear();
    ghostSources.clear();
    ghostColors.clear();
    haloTransforms.clear();
    haloSources.clear();
    haloColors.clear();
    stars.clear();
  }
}

class _LyricAtlasCache {
  final Map<int, _LyricAtlas> lines = {};
  final buffers = _LyricPaintBuffers();
  static const haloSize = 128.0;
  static const haloSource = Rect.fromLTWH(0, 0, haloSize, haloSize);
  ui.Image? _halo;
  _AtlasLayout? _layout;
  int? _current;
  int _generation = 0;
  bool _warmupScheduled = false;

  ui.Image get halo => _halo!;

  // A neutral halo is tinted per glyph by drawAtlas, rather than creating a
  // native radial shader for every lit letter on every display frame.
  void prepareHalo() {
    if (_halo != null) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(haloSize / 2, haloSize / 2);
    canvas.drawCircle(
      center,
      haloSize / 2,
      Paint()
        ..shader = ui.Gradient.radial(center, haloSize / 2, const [
          Colors.white,
          Colors.transparent,
        ]),
    );
    final picture = recorder.endRecording();
    try {
      _halo = picture.toImageSync(haloSize.toInt(), haloSize.toInt());
    } finally {
      picture.dispose();
    }
  }

  void configure(_AtlasLayout layout) {
    if (_layout == layout) return;
    clear();
    _layout = layout;
  }

  void clear() {
    _generation++;
    _warmupScheduled = false;
    _current = null;
    for (final line in lines.values) {
      line.dispose();
    }
    lines.clear();
    buffers.reset();
  }

  void dispose() {
    clear();
    _halo?.dispose();
    _halo = null;
  }

  void trim(int current) {
    if (_current == current) return;
    _current = current;
    final retired = lines.keys
        .where((index) => (index - current).abs() > 3)
        .toList();
    for (final index in retired) {
      lines.remove(index)?.dispose();
    }
  }

  void warmNext(int current, int count, void Function(int) prepare) {
    if (_warmupScheduled) return;
    int? next;
    for (
      var index = current + 1;
      index <= current + 3 && index < count;
      index++
    ) {
      if (!lines.containsKey(index)) {
        next = index;
        break;
      }
    }
    if (next == null) return;
    final index = next;
    final generation = _generation;
    _warmupScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      // Ignore a callback after song, typography, viewport or ownership changes.
      if (_generation != generation) return;
      _warmupScheduled = false;
      if (_current != current || lines.containsKey(index)) return;
      prepare(index);
    });
  }
}

class _Slot {
  const _Slot(
    this.center,
    this.scale,
    this.alpha,
    this.rotation,
    this.vertical,
  );
  final Offset center;
  final double scale;
  final double alpha;
  final double rotation;
  final bool vertical;
}

class _LumiereLyricPainter extends CustomPainter {
  _LumiereLyricPainter({
    required this.controller,
    required this.clock,
    required this.cache,
    required this.scale,
    required this.compact,
    required this.lineGap,
    required this.still,
    required this.direction,
    required this.textScaler,
    required this.pixelRatio,
    required this.style,
    required this.stageOffset,
  }) : super(repaint: clock ?? controller.progressNotifier);

  final LyricController controller;
  final LumiereStageClock? clock;
  final _LyricAtlasCache cache;
  final double scale;
  final bool compact;
  final double lineGap;
  final bool still;
  final TextDirection direction;
  final TextScaler textScaler;
  final double pixelRatio;
  final TextStyle style;
  final Offset Function() stageOffset;
  final Map<int, Rect> _hitBoxes = {};
  final List<int> _order = [];
  TextStyle? _font;
  double? _fontSize;

  LyricLine? lineAt(Offset position) {
    final lines = controller.lyricNotifier.value?.lines;
    if (lines == null) return null;
    for (final index in _hitBoxes.keys.toList().reversed) {
      if (_hitBoxes[index]!.contains(position) && index < lines.length) {
        return lines[index];
      }
    }
    return null;
  }

  _Slot _slot(
    int relative,
    int current,
    Size size,
    LumiereTypography kind,
    bool vertical,
    double textHeight,
  ) {
    final center = Offset(size.width * .5, size.height * .48);
    if (relative == 0) return _Slot(center, 1, 1, 0, vertical);
    final sign = relative.sign;
    final near = relative.abs() == 1;
    final separation = math.max(
      math.min(size.height * .23, math.max(48.0, size.height * .17 + lineGap)),
      textHeight * .85 + math.max(10.0, lineGap),
    );
    if (vertical) {
      return _Slot(
        center + Offset(sign * size.width * (near ? .3 : .47), sign * 12),
        near ? .58 : .42,
        near ? .5 : 0,
        0,
        true,
      );
    }
    final crossed = kind == LumiereTypography.crossed && size.width > 260;
    final jitter = lumiereHash(current * 13 + (sign + 2) * 43);
    final x = sign * size.width * (crossed ? .1 + jitter * .07 : .025);
    final y = sign * separation * (near ? 1 : 1.9);
    return _Slot(
      center + Offset(x, y),
      near ? .65 : .45,
      near ? (relative < 0 ? .42 : .5) : 0,
      crossed ? sign * (.035 + jitter * .035) : 0,
      false,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _hitBoxes.clear();
    if (size.isEmpty) return;
    final lines = controller.lyricNotifier.value?.lines ?? const <LyricLine>[];
    if (lines.isEmpty) return;
    final time =
        (clock?.time ??
            controller.progressNotifier.value.inMicroseconds / 1000000) +
        controller.lyricOffset / 1000;
    // Slot movement begins slightly before the next line, as in Lumiere's lead.
    var current = 0;
    var low = 0;
    var high = lines.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (lines[middle].start.inMicroseconds / 1000000 <=
          time + (still ? 0 : .55)) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    current = math.max(0, low - 1);
    final surface = clock?.surface;
    final field =
        clock?.frame(surface?.size ?? size) ??
        LumiereLightFrame.resolve(
          const LumiereProgram([LumiereShot(0, double.infinity, 0)]),
          time,
          size,
          still: still,
        );
    final offset = stageOffset();
    final program = clock?.program;
    LumiereTypography typographyAt(int index) => program == null
        ? LumiereTypography.crossed
        : program
              .shots[program.indexAt(
                lines[index].start.inMicroseconds / 1000000,
              )]
              .typography;
    final kind = typographyAt(current);
    final previousKind = typographyAt(math.max(0, current - 1));
    final hero =
        (size.height * .105).clamp(22.0, compact ? 36.0 : 50.0) * scale;
    if (_fontSize != hero) {
      _fontSize = hero;
      _font = style.copyWith(fontSize: hero);
    }
    final font = _font!;
    final width = math.max(1.0, size.width * .84);
    cache.configure((
      width: width,
      style: font,
      direction: direction,
      textScaler: textScaler,
      pixelRatio: pixelRatio,
    ));
    cache.trim(current);
    _LyricAtlas atlasFor(int index) {
      final cached = cache.lines[index];
      if (cached != null &&
          cached.line == lines[index] &&
          cached.width == width &&
          cached.style == font &&
          cached.textScaler == textScaler &&
          cached.direction == direction &&
          cached.pixelRatio == pixelRatio) {
        return cached;
      }
      cached?.dispose();
      final atlas = _LyricAtlas(
        line: lines[index],
        next: index + 1 < lines.length ? lines[index + 1].start : null,
        width: width,
        style: font,
        direction: direction,
        textScaler: textScaler,
        pixelRatio: pixelRatio,
      );
      cache.lines[index] = atlas;
      return atlas;
    }

    final currentHeight = atlasFor(current).painter.height;
    final previousHeight = atlasFor(math.max(0, current - 1)).painter.height;
    final currentStart = lines[current].start.inMicroseconds / 1000000;
    // Finish a slot flight before the next one begins, even in dense rap lyrics.
    final flightDuration = current + 1 < lines.length
        ? (lines[current + 1].start.inMicroseconds / 1000000 - currentStart)
              .clamp(.08, 1.35)
        : 1.35;
    final progress = still || current == 0
        ? 1.0
        : ((time - currentStart + .55) / flightDuration).clamp(0.0, 1.0);
    _order.clear();
    for (
      var index = math.max(0, current - 2);
      index <= math.min(lines.length - 1, current + 2);
      index++
    ) {
      if (index == current) continue;
      final relative = index - current;
      final previousRelative = current == 0 || still ? relative : relative + 1;
      // Do not shape/rasterize lines that are transparent at both endpoints,
      // or the retired line after its flight has already finished.
      if (relative.abs() > 1 && (previousRelative.abs() > 1 || progress >= 1)) {
        continue;
      }
      _order.add(index);
    }
    _order.add(current);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final index in _order) {
      final atlas = atlasFor(index);
      final vertical =
          kind == LumiereTypography.vertical &&
          atlas.canBeVertical &&
          size.height > size.width * 1.1;
      final to = _slot(
        index - current,
        current,
        size,
        kind,
        vertical,
        currentHeight,
      );
      final from = current == 0 || still
          ? to
          : _slot(
              index - current + 1,
              current - 1,
              size,
              previousKind,
              previousKind == LumiereTypography.vertical &&
                  atlas.canBeVertical &&
                  size.height > size.width * 1.1,
              previousHeight,
            );
      _paintLine(
        canvas,
        size,
        atlas,
        from,
        to,
        progress,
        time,
        index,
        current,
        field,
        offset,
      );
    }
    canvas.restore();
    cache.warmNext(current, lines.length, (index) {
      atlasFor(index);
    });
  }

  void _paintLine(
    Canvas canvas,
    Size size,
    _LyricAtlas atlas,
    _Slot from,
    _Slot to,
    double phase,
    double time,
    int index,
    int current,
    LumiereLightFrame field,
    Offset stageOffset,
  ) {
    final k = lumiereSmooth(phase);
    final lineAlpha = ui.lerpDouble(from.alpha, to.alpha, k)!;
    if (lineAlpha < .003) return;
    final lineRotation = ui.lerpDouble(from.rotation, to.rotation, k)!;
    final count = atlas.glyphs.length;
    final cell = atlas.fontSize * 1.22;
    double fit(bool vertical) => vertical
        ? math.min(1.0, size.height * .75 / math.max(1.0, cell * count))
        : 1.0;
    final fromScale = from.scale * fit(from.vertical);
    final toScale = to.scale * fit(to.vertical);
    final drawScale = ui.lerpDouble(fromScale, toScale, k)!;
    Rect? hit;
    final buffers = cache.buffers..reset();
    final paint = buffers.paint;
    final transforms = buffers.transforms;
    final sources = buffers.sources;
    final colors = buffers.colors;
    final ghostTransforms = buffers.ghostTransforms;
    final ghostSources = buffers.ghostSources;
    final ghostColors = buffers.ghostColors;
    final stars = buffers.stars;
    final lineStart = atlas.line.start.inMicroseconds / 1000000;
    final gather = still
        ? 1.0
        : lumiereSmooth((time - (lineStart - 2.8)) / 1.6);
    final scatter = (1 - gather) * (1 - gather);
    final fromCos = math.cos(from.rotation);
    final fromSin = math.sin(from.rotation);
    final toCos = math.cos(to.rotation);
    final toSin = math.sin(to.rotation);
    for (var i = 0; i < count; i++) {
      final glyph = atlas.glyphs[i];
      if (!glyph.drawable) continue;
      final seed = glyph.seed;
      Offset local(bool vertical, double cosine, double sine) {
        final point = vertical
            ? Offset(0, (i - (count - 1) / 2) * cell)
            : glyph.box.center -
                  Offset(atlas.painter.width / 2, atlas.painter.height / 2);
        return Offset(
          point.dx * cosine - point.dy * sine,
          point.dx * sine + point.dy * cosine,
        );
      }

      final flight = still
          ? 1.0
          : lumiereSmooth(((phase - seed * .15) / .85).clamp(0.0, 1.0));
      final fromPoint =
          from.center + local(from.vertical, fromCos, fromSin) * fromScale;
      final toPoint = to.center + local(to.vertical, toCos, toSin) * toScale;
      var point = still || phase >= 1
          ? toPoint
          : _bezier(
              fromPoint,
              fromPoint +
                  Offset(
                    (seed - .5) * atlas.fontSize * 2.8,
                    -atlas.fontSize * (.5 + seed),
                  ),
              toPoint +
                  Offset(
                    (.5 - seed) * atlas.fontSize * 2,
                    atlas.fontSize * (.3 + seed),
                  ),
              toPoint,
              flight,
            );
      point +=
          Offset(
            (seed - .5) * atlas.fontSize * 5,
            math.sin(seed * 32) * atlas.fontSize * 3,
          ) *
          scatter;
      final age = time - glyph.start;
      final decay = still ? 0.0 : math.max(0.0, age - 1.6);
      final drift = math.min(
        index == current ? .3 : 1.5,
        .025 * math.pow(decay, 1.4),
      );
      point += Offset(
        (seed - .5) * atlas.fontSize * drift,
        -atlas.fontSize * drift * (.5 + seed),
      );
      if (!still) {
        point +=
            Offset(
              math.sin(time * .9 + seed * 30),
              math.cos(time * 1.13 + seed * 19),
            ) *
            (atlas.fontSize * .018);
      }
      final rotation =
          lineRotation +
          (still
              ? 0
              : math.sin(flight * math.pi) * (seed - .5) * .3 - drift * .04);
      final lit = lumiereSmooth(
        (time - glyph.start) / math.max(.3, glyph.end - glyph.start),
      );
      final flash = age <= 0
          ? 0.0
          : age < .15
          ? lumiereSmooth(age / .15)
          : math.exp(-(age - .15) / .45);
      final illumination = field.lightAt(point + stageOffset);
      final cold = Color.lerp(
        LumiereStageColors.unlit,
        LumiereStageColors.lit,
        illumination * .35,
      )!;
      final hot = Color.lerp(
        LumiereStageColors.lit,
        LumiereStageColors.white,
        (.08 * illumination + .1 * flash).clamp(0.0, 1.0),
      )!;
      final color = Color.lerp(cold, hot, lit)!;
      final alpha =
          (lineAlpha *
                  (.35 + .65 * gather) *
                  ui.lerpDouble(
                    .4 + illumination * .4,
                    .78 + illumination * .2,
                    lit,
                  )!)
              .clamp(0.0, 1.0);
      final source = atlas.sources[i];
      final extent = Rect.fromCenter(
        center: point,
        width: glyph.box.width * drawScale,
        height: glyph.box.height * drawScale,
      );
      hit = hit == null ? extent : hit.expandToInclude(extent);
      if (!still && !field.size.isEmpty && lit > .01 && !clockReduced) {
        final haloScale =
            atlas.fontSize * 1.8 * drawScale / _LyricAtlasCache.haloSize;
        buffers.haloTransforms.add(
          ui.RSTransform(
            haloScale,
            0,
            point.dx - _LyricAtlasCache.haloSize * haloScale / 2,
            point.dy - _LyricAtlasCache.haloSize * haloScale / 2,
          ),
        );
        buffers.haloSources.add(_LyricAtlasCache.haloSource);
        buffers.haloColors.add(
          hot.withValues(alpha: lineAlpha * lit * (.035 + illumination * .07)),
        );
      }
      // Batch the atlas slices with per-glyph transforms and tint. White
      // atlas pixels modulate with the supplied color, including its opacity.
      final cosine = math.cos(rotation) * drawScale;
      final sine = math.sin(rotation) * drawScale;
      final scos = cosine / pixelRatio;
      final ssin = sine / pixelRatio;
      final tx = point.dx - scos * source.width / 2 + ssin * source.height / 2;
      final ty = point.dy - ssin * source.width / 2 - scos * source.height / 2;
      ui.RSTransform transform(Offset localOffset) => ui.RSTransform(
        scos,
        ssin,
        tx + cosine * localOffset.dx - sine * localOffset.dy,
        ty + sine * localOffset.dx + cosine * localOffset.dy,
      );

      final flying = math.sin(flight * math.pi);
      if (!still && flying > .05 && !clockReduced) {
        for (var sample = 2; sample >= 1; sample--) {
          ghostTransforms.add(
            transform(Offset(sample * (seed - .5) * 4, sample * 3.0)),
          );
          ghostSources.add(source);
          ghostColors.add(color.withValues(alpha: alpha * flying * .045));
        }
      }
      transforms.add(transform(Offset.zero));
      sources.add(source);
      colors.add(color.withValues(alpha: alpha));
      if (!still && flash > .08 && i % 3 == 1 && !clockReduced) {
        stars.add((
          point: point,
          rotation: rotation,
          path: atlas.starFor(i),
          color: hot.withValues(alpha: flash * lineAlpha * .6),
        ));
      }
    }
    if (buffers.haloTransforms.isNotEmpty) {
      canvas.drawAtlas(
        cache.halo,
        buffers.haloTransforms,
        buffers.haloSources,
        buffers.haloColors,
        BlendMode.modulate,
        null,
        paint,
      );
    }
    if (ghostTransforms.isNotEmpty) {
      canvas.drawAtlas(
        atlas.image,
        ghostTransforms,
        ghostSources,
        ghostColors,
        BlendMode.modulate,
        null,
        paint,
      );
    }
    if (transforms.isNotEmpty) {
      canvas.drawAtlas(
        atlas.image,
        transforms,
        sources,
        colors,
        BlendMode.modulate,
        null,
        paint,
      );
    }
    for (final star in stars) {
      canvas.save();
      canvas.translate(star.point.dx, star.point.dy);
      canvas.rotate(star.rotation);
      canvas.scale(drawScale);
      canvas.drawPath(star.path, buffers.starPaint..color = star.color);
      canvas.restore();
    }
    if (hit != null && lineAlpha > .15) _hitBoxes[index] = hit.inflate(12);
  }

  bool get clockReduced => clock?.reducedQuality ?? false;

  static Offset _bezier(Offset a, Offset b, Offset c, Offset d, double t) {
    final u = 1 - t;
    return a * (u * u * u) +
        b * (3 * u * u * t) +
        c * (3 * u * t * t) +
        d * (t * t * t);
  }

  @override
  bool shouldRepaint(covariant _LumiereLyricPainter oldDelegate) => true;
}
