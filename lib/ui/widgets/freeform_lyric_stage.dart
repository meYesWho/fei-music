import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';

import 'draw_light_stage_background.dart';
import 'stage_karaoke_text.dart';

List<int> visibleLyricIndices({
  required int lineCount,
  required int activeIndex,
}) {
  if (lineCount <= 0) return const [];
  final active = activeIndex.clamp(0, lineCount - 1).toInt();
  return [
    active,
    if (active + 1 < lineCount) active + 1,
    if (active + 2 < lineCount) active + 2,
  ];
}

/// The current line and two upcoming lines; only the current line animates.
class FreeformLyricStage extends StatelessWidget {
  const FreeformLyricStage({
    super.key,
    required this.controller,
    required this.onSeek,
    this.scale = 1,
    this.compact = false,
    this.isPlaying = true,
    this.lineGap = 0,
  });

  final LyricController controller;
  final ValueChanged<Duration> onSeek;
  final double scale;
  final bool compact;
  final bool isPlaying;
  final double lineGap;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          controller.activeIndexNotifiter,
          controller.lyricNotifier,
        ]),
        builder: (context, _) {
          final lines = controller.lyricNotifier.value?.lines ?? const [];
          if (lines.isEmpty) return const SizedBox.expand();
          final indices = visibleLyricIndices(
            lineCount: lines.length,
            activeIndex: controller.activeIndexNotifiter.value,
          );
          return LayoutBuilder(
            builder: (context, constraints) {
              final inset = math.min(
                compact ? 12.0 : 24.0,
                constraints.maxWidth * .08,
              );
              final width = math.max(
                0.0,
                math.min(1100.0, constraints.maxWidth - inset * 2),
              );
              final fontSize =
                  (constraints.maxHeight * .12).clamp(18.0, 56.0) * scale;
              final gap = ((compact ? 8.0 : 14.0) + lineGap).clamp(
                0.0,
                constraints.maxHeight * .18,
              );
              final rowHeight = math.min(
                math.max(48.0, fontSize * 1.8),
                math.max(0.0, (constraints.maxHeight - gap * 2) / 3),
              );
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var slot = 0; slot < 3; slot++) ...[
                      if (slot > 0) SizedBox(height: gap),
                      SizedBox(
                        width: width,
                        height: rowHeight,
                        // Reserve all three slots so the current line does not
                        // jump vertically when the song approaches its end.
                        child: slot >= indices.length
                            ? null
                            : GestureDetector(
                                key: ValueKey('stage-line-${indices[slot]}'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => onSeek(lines[indices[slot]].start),
                                child: Center(
                                  child: slot == 0
                                      ? _StageCurrentLineEffect(
                                          key: ValueKey((
                                            controller,
                                            lines[indices[slot]],
                                          )),
                                          isPlaying: isPlaying,
                                          child: _StageParagraph(
                                            text: lines[indices[slot]].text,
                                            line: lines[indices[slot]],
                                            controller: controller,
                                            isPlaying: isPlaying,
                                            fallbackEnd:
                                                indices[slot] + 1 < lines.length
                                                ? lines[indices[slot] + 1].start
                                                : null,
                                            width: width,
                                            fontSize: fontSize,
                                            active: true,
                                          ),
                                        )
                                      : _StageParagraph(
                                          text: lines[indices[slot]].text,
                                          width: width,
                                          fontSize:
                                              fontSize *
                                              (slot == 1 ? .72 : .54),
                                          active: false,
                                          inactiveColor: slot == 1
                                              ? const Color(0xFFABBBD6)
                                              : const Color(0xFF747CA5),
                                        ),
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
  );
}

class _StageParagraph extends StatelessWidget {
  const _StageParagraph({
    required this.text,
    required this.width,
    required this.fontSize,
    required this.active,
    this.line,
    this.controller,
    this.fallbackEnd,
    this.isPlaying = false,
    this.inactiveColor = const Color(0xFFABBBD6),
  });

  final String text;
  final double width;
  final double fontSize;
  final bool active;
  final LyricLine? line;
  final LyricController? controller;
  final Duration? fallbackEnd;
  final bool isPlaying;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: SizedBox(
      width: width,
      child: active
          ? StageKaraokeText(
              controller: controller!,
              line: line!,
              fallbackEnd: fallbackEnd,
              isPlaying: isPlaying,
              style: TextStyle(
                fontSize: fontSize,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: inactiveColor,
                  fontSize: fontSize,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
    ),
  );
}

/// Animate a cached paragraph for one short entrance, never one widget per glyph.
class _StageCurrentLineEffect extends StatefulWidget {
  const _StageCurrentLineEffect({
    super.key,
    required this.isPlaying,
    required this.child,
  });

  final bool isPlaying;
  final Widget child;

  @override
  State<_StageCurrentLineEffect> createState() =>
      _StageCurrentLineEffectState();
}

class _StageCurrentLineEffectState extends State<_StageCurrentLineEffect>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );
  late final _curve = CurvedAnimation(
    parent: _entry,
    curve: Curves.easeOutCubic,
  );
  late final _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: .88,
        end: 1.035,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 68,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1.035,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      weight: 32,
    ),
  ]).animate(_entry);
  late final _slide = Tween<Offset>(
    begin: const Offset(.025, .42),
    end: Offset.zero,
  ).animate(_curve);
  late final _opacity = Tween<double>(begin: .30, end: 1).animate(_curve);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncEntrance();
  }

  @override
  void didUpdateWidget(covariant _StageCurrentLineEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncEntrance();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _entry.value = 1;
  }

  void _syncEntrance() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!widget.isPlaying ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      _entry.value = 1;
    } else if (!_entry.isCompleted && !_entry.isAnimating) {
      _entry.forward();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _curve.dispose();
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: SlideTransition(
      position: _slide,
      child: ScaleTransition(
        key: const ValueKey('stage-current-scale'),
        scale: _scale,
        child: CustomPaint(
          painter: const _StageLineGlowPainter(),
          foregroundPainter: _StageLineSparkPainter(_entry),
          child: RepaintBoundary(child: widget.child),
        ),
      ),
    ),
  );
}

class _StageLineGlowPainter extends CustomPainter {
  const _StageLineGlowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final glow = Offset.zero & size;
    canvas.drawOval(
      glow,
      Paint()
        ..shader = const RadialGradient(
          radius: 1.0,
          colors: [Color(0x2828E7F5), Color(0x14B235F4), Colors.transparent],
          stops: [0, .45, 1],
        ).createShader(glow),
    );
    final underline = Rect.fromLTWH(
      size.width * .2,
      size.height * .94,
      size.width * .6,
      1,
    );
    canvas.drawRect(
      underline,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Colors.transparent,
            Color(0x9928E7F5),
            Color(0x88EF66EF),
            Colors.transparent,
          ],
        ).createShader(underline),
    );
  }

  @override
  bool shouldRepaint(covariant _StageLineGlowPainter oldDelegate) => false;
}

class _StageLineSparkPainter extends CustomPainter {
  _StageLineSparkPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final progress = animation.value;
    if (size.isEmpty || progress == 0 || progress == 1) return;
    final point = Offset(size.width * (.2 + progress * .6), size.height * .94);
    final paint = Paint()
      ..color = const Color(
        0xFFFFE3B0,
      ).withValues(alpha: math.sin(progress * math.pi))
      ..strokeWidth = 1.4;
    canvas.drawLine(point - const Offset(12, 0), point, paint);
    canvas.drawCircle(point, 2, paint);
  }

  @override
  bool shouldRepaint(covariant _StageLineSparkPainter oldDelegate) =>
      animation != oldDelegate.animation;
}

/// Lives behind the entire player, outside the lyric viewport and SafeArea.
class FreeformLyricStageBackground extends StatelessWidget {
  const FreeformLyricStageBackground({super.key, this.isPlaying = true});

  final bool isPlaying;

  static CustomPainter _painter(double phase, bool reducedQuality) =>
      FreeformLyricAtmospherePainter(
        phase: phase,
        reducedQuality: reducedQuality,
      );

  @override
  Widget build(BuildContext context) => StageBackgroundCanvas(
    isPlaying: isPlaying,
    painterBuilder: _painter,
    basePainterBuilder: () => const DrawLightStageBasePainter(),
  );
}

/// Uses the same bounded stage treatment as the car player.
class FreeformLyricAtmospherePainter extends DrawLightStageMotionPainter {
  const FreeformLyricAtmospherePainter({
    super.phase = 0,
    super.reducedQuality = false,
  });
}
