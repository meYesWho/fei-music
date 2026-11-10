import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';

/// One paragraph with at most four color spans, rather than a widget per letter.
class StageKaraokeText extends StatefulWidget {
  const StageKaraokeText({
    super.key,
    required this.controller,
    required this.line,
    required this.style,
    this.fallbackEnd,
    this.isPlaying = true,
    this.highlight = true,
  });

  final LyricController controller;
  final LyricLine line;
  final TextStyle style;
  final Duration? fallbackEnd;
  final bool isPlaying;
  final bool highlight;

  @override
  State<StageKaraokeText> createState() => _StageKaraokeTextState();
}

class _StageKaraokeTextState extends State<StageKaraokeText>
    with WidgetsBindingObserver {
  late _GlyphTimeline _timeline;
  late ({int completed, int? active}) _highlight;
  final _sweep = ValueNotifier<double>(0);
  _GlyphPaintLayout? _layout;
  late int _lastPaintPosition;
  bool _foreground = true;

  int get _position =>
      widget.controller.progressNotifier.value.inMicroseconds +
      widget.controller.lyricOffset * 1000;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _reloadTimeline();
    widget.controller.progressNotifier.addListener(_onProgress);
  }

  void _reloadTimeline() {
    _timeline = _GlyphTimeline(widget.line, widget.fallbackEnd);
    _highlight = _timeline.at(_position);
    _updateSweep();
    _lastPaintPosition = _position;
  }

  bool get _canAnimate {
    return widget.highlight &&
        widget.isPlaying &&
        _foreground &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
  }

  void _updateSweep() =>
      _sweep.value = _timeline.fraction(_position, _highlight.active);

  void _syncEffects() {
    if (_canAnimate) _updateSweep();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncEffects();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    setState(() => _foreground = foreground);
    _syncEffects();
  }

  @override
  void didUpdateWidget(covariant StageKaraokeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.progressNotifier.removeListener(_onProgress);
      widget.controller.progressNotifier.addListener(_onProgress);
    }
    if (oldWidget.line != widget.line ||
        oldWidget.fallbackEnd != widget.fallbackEnd) {
      _reloadTimeline();
    } else {
      _highlight = _timeline.at(_position);
      _updateSweep();
    }
    _syncEffects();
  }

  void _onProgress() {
    if (!widget.highlight) return;
    final position = _position;
    final next = _timeline.at(position);
    if (next != _highlight) {
      setState(() => _highlight = next);
      _updateSweep();
      _lastPaintPosition = position;
    } else if (_canAnimate && (position - _lastPaintPosition).abs() >= 33333) {
      // Within a letter, advance at most 30 times per playback second. Repaint
      // its own small layer; the paragraph and its layout remain cached.
      _lastPaintPosition = position;
      _updateSweep();
    }
  }

  @override
  void dispose() {
    widget.controller.progressNotifier.removeListener(_onProgress);
    WidgetsBinding.instance.removeObserver(this);
    _sweep.dispose();
    _layout?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    var offset = 0;
    void append(int end, Color color) {
      if (end <= offset) return;
      spans.add(
        TextSpan(
          text: _timeline.slice(offset, end),
          style: TextStyle(color: color),
        ),
      );
      offset = end;
    }

    if (widget.highlight) {
      append(_highlight.completed, const Color(0xFFBDF5FF));
    }
    append(_timeline.length, const Color(0xFFE3DEEF));
    return LayoutBuilder(
      builder: (context, constraints) {
        final style = DefaultTextStyle.of(context).style.merge(widget.style);
        final direction = Directionality.of(context);
        final scaler = MediaQuery.textScalerOf(context);
        final layout = _layout;
        if (layout == null ||
            layout.text != widget.line.text ||
            layout.style != style ||
            layout.width != constraints.maxWidth ||
            layout.direction != direction ||
            layout.scaler != scaler) {
          layout?.dispose();
          _layout = _GlyphPaintLayout(
            text: widget.line.text,
            style: style,
            width: constraints.maxWidth,
            direction: direction,
            scaler: scaler,
          );
        }
        final active = widget.highlight ? _highlight.active : null;
        final box = active == null
            ? null
            : _layout!.box(
                _timeline._offsets[active],
                _timeline._offsets[active + 1],
              );
        return RepaintBoundary(
          key: const ValueKey('stage-karaoke-boundary'),
          child: CustomPaint(
            key: const ValueKey('stage-karaoke-light'),
            foregroundPainter: _GlyphLightPainter(
              layout: _layout!,
              box: box,
              sweep: _sweep,
            ),
            child: RepaintBoundary(
              child: Text.rich(
                TextSpan(children: spans),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: _layout!.fittedStyle,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One measured paragraph shared by all glyph light frames. No per-letter
/// widgets, shadow passes, or paragraph layout in the animation callback.
class _GlyphPaintLayout {
  _GlyphPaintLayout({
    required this.text,
    required this.style,
    required this.width,
    required this.direction,
    required this.scaler,
  }) : painter = TextPainter(
         text: TextSpan(
           text: text,
           style: style.copyWith(color: const Color(0xFFBDF5FF)),
         ),
         textDirection: direction,
         textAlign: TextAlign.center,
         textScaler: scaler,
         maxLines: 1,
         ellipsis: '…',
       ) {
    painter.layout();
    final naturalWidth = painter.width;
    var fitStyle = style;
    if (naturalWidth > width && naturalWidth > 0) {
      // Scale the paragraph rather than allocating an oversized text layer or
      // hiding the final letters behind an ellipsis. Leave room for rounding.
      fitStyle = style.copyWith(
        fontSize:
            (style.fontSize ?? 14) * math.max(0.0, width - 1) / naturalWidth,
      );
    }
    void measure(TextStyle candidate) {
      painter.text = TextSpan(
        text: text,
        style: candidate.copyWith(color: const Color(0xFFBDF5FF)),
      );
      painter.layout(minWidth: width, maxWidth: width);
    }

    measure(fitStyle);
    if (painter.didExceedMaxLines) {
      // Android's accessibility scaling is nonlinear. Confirm the actual
      // layout, with a bounded search only when creating this cached paragraph.
      var lower = 0.0;
      var upper = fitStyle.fontSize ?? 14;
      for (var i = 0; i < 10; i++) {
        final middle = (lower + upper) / 2;
        measure(style.copyWith(fontSize: middle));
        if (painter.didExceedMaxLines) {
          upper = middle;
        } else {
          lower = middle;
        }
      }
      fitStyle = style.copyWith(fontSize: lower);
      measure(fitStyle);
    }
    fittedStyle = fitStyle;
  }

  final String text;
  final TextStyle style;
  final double width;
  final TextDirection direction;
  final TextScaler scaler;
  final TextPainter painter;
  late final TextStyle fittedStyle;

  TextBox? box(int start, int end) {
    final boxes = painter.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
    );
    return boxes.isEmpty ? null : boxes.first;
  }

  void dispose() => painter.dispose();
}

class _GlyphLightPainter extends CustomPainter {
  _GlyphLightPainter({
    required this.layout,
    required this.box,
    required this.sweep,
  }) : super(repaint: sweep);

  final _GlyphPaintLayout layout;
  final TextBox? box;
  final ValueNotifier<double> sweep;

  @override
  void paint(Canvas canvas, Size size) {
    final glyph = box;
    if (glyph == null || size.isEmpty) return;
    final rect = glyph.toRect();
    if (rect.isEmpty) return;
    final rtl = glyph.direction == TextDirection.rtl;
    final x = rtl
        ? rect.right - rect.width * sweep.value
        : rect.left + rect.width * sweep.value;
    final filled = Rect.fromLTRB(
      rtl ? x : rect.left,
      rect.top,
      rtl ? rect.right : x,
      rect.bottom,
    );
    canvas.save();
    canvas.clipRect(filled);
    layout.painter.paint(canvas, Offset.zero);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlyphLightPainter oldDelegate) =>
      layout != oldDelegate.layout ||
      box != oldDelegate.box ||
      sweep != oldDelegate.sweep;
}

/// Timing and UTF-16 offsets are prepared once per lyric. Each playback update
/// only performs two binary searches; unchanged highlights do not rebuild.
class _GlyphTimeline {
  _GlyphTimeline(LyricLine line, Duration? fallbackEnd) : _text = line.text {
    final glyphs = _text.characters.toList(growable: false);
    var offset = 0;
    _offsets.add(0);
    for (final glyph in glyphs) {
      offset += glyph.length;
      _offsets.add(offset);
    }
    if (glyphs.isEmpty) return;

    final lineStart = line.start.inMicroseconds;
    final candidateEnd = (line.end ?? fallbackEnd)?.inMicroseconds;
    final lineEnd = candidateEnd != null && candidateEnd > lineStart
        ? candidateEnd
        : lineStart + const Duration(seconds: 5).inMicroseconds;
    final words = line.words;
    if (words != null &&
        words.isNotEmpty &&
        words.map((word) => word.text).join() == line.text) {
      var valid = true;
      int? previousEnd;
      for (var i = 0; i < words.length; i++) {
        final word = words[i];
        final count = word.text.characters.length;
        if (count == 0) continue;
        final start = word.start.inMicroseconds;
        final end =
            word.end?.inMicroseconds ??
            (i + 1 < words.length
                ? words[i + 1].start.inMicroseconds
                : lineEnd);
        if (end <= start || (previousEnd != null && start < previousEnd)) {
          valid = false;
          break;
        }
        _append(start, end, count);
        previousEnd = end;
      }
      if (valid && _starts.length == glyphs.length) return;
      _starts.clear();
      _ends.clear();
    }
    // Ordinary LRC has only line timing. Spread its letters over the line's
    // duration, using the next line as its end when no explicit end exists.
    _append(lineStart, lineEnd, glyphs.length);
  }

  final String _text;
  final _offsets = <int>[];
  final _starts = <int>[];
  final _ends = <int>[];

  int get length => _starts.length;
  String slice(int start, int end) =>
      _text.substring(_offsets[start], _offsets[end]);

  double fraction(int position, int? active) {
    if (active == null) return 0;
    final duration = _ends[active] - _starts[active];
    return duration <= 0
        ? 1
        : ((position - _starts[active]) / duration).clamp(0.0, 1.0);
  }

  void _append(int start, int end, int count) {
    for (var i = 0; i < count; i++) {
      _starts.add(start + (end - start) * i ~/ count);
      _ends.add(start + (end - start) * (i + 1) ~/ count);
    }
  }

  int _upperBound(List<int> times, int position) {
    var left = 0;
    var right = times.length;
    while (left < right) {
      final middle = (left + right) ~/ 2;
      if (times[middle] <= position) {
        left = middle + 1;
      } else {
        right = middle;
      }
    }
    return left;
  }

  ({int completed, int? active}) at(int position) {
    final current = _upperBound(_starts, position) - 1;
    return (
      completed: _upperBound(_ends, position),
      active: current >= 0 && position < _ends[current] ? current : null,
    );
  }
}
