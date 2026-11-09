import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' hide LineMetrics;
import 'package:flutter_lyric/core/lyric_controller.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_lyric/core/lyric_style.dart';
import 'package:flutter_lyric/core/lyric_styles.dart';
import 'package:flutter_lyric/render/lyric_layout.dart';
import 'package:flutter_lyric/render/lyric_painter.dart';
import 'package:flutter_lyric/widgets/mixins/lyric_layout_mixin.dart';
import 'package:flutter_lyric/widgets/mixins/lyric_line_highlight.dart';
import 'package:flutter_lyric/widgets/mixins/lyric_line_switch_mixin.dart';
import 'package:flutter_lyric/widgets/mixins/lyric_mask_mixin.dart';
import 'package:flutter_lyric/widgets/mixins/lyric_scroll_mixin.dart';
import 'package:flutter_lyric/widgets/mixins/lyric_touch_mixin.dart';

import '../../core/lyric_visual_effects.dart';

/// 在 flutter_lyric 的基础上给非当前行增加随距离递增的高斯模糊。
class BlurredLyricView extends StatelessWidget {
  const BlurredLyricView({
    super.key,
    required this.controller,
    this.width,
    this.height,
    this.style,
    this.maxBlurSigma = 6.0,
    this.blurStep = 1.4,
    this.drawLightEnabled = false,
  });

  final LyricController controller;
  final double? width;
  final double? height;
  final LyricStyle? style;
  final bool drawLightEnabled;

  /// 距离当前行最远时的最大模糊强度。
  final double maxBlurSigma;

  /// 每远离当前行一行时增加的模糊强度。
  final double blurStep;

  @override
  Widget build(BuildContext context) => _BlurredLyricSurface(
    // The upstream mixins attach listeners once in initState. Recreate their
    // state when the controller changes so every listener follows its source.
    key: ObjectKey(controller),
    view: this,
  );
}

class _BlurredLyricSurface extends StatefulWidget {
  const _BlurredLyricSurface({super.key, required this.view});

  final BlurredLyricView view;

  LyricController get controller => view.controller;
  LyricStyle? get style => view.style;
  double? get width => view.width;
  double? get height => view.height;
  double get maxBlurSigma => view.maxBlurSigma;
  double get blurStep => view.blurStep;
  bool get drawLightEnabled => view.drawLightEnabled;

  @override
  State<_BlurredLyricSurface> createState() => _BlurredLyricViewState();
}

class _BlurredLyricViewState extends State<_BlurredLyricSurface>
    with
        TickerProviderStateMixin,
        LyricLayoutMixin,
        LyricScrollMixin,
        LyricMaskMixin,
        LyricTouchMixin,
        LyricLineHightlightMixin,
        LyricLineSwitchMixin {
  @override
  LyricController get controller => widget.controller;

  bool _reduceMotion = false;

  @override
  LyricStyle get style {
    final base = lyricStyleWithoutLineTransitions(
      widget.style ?? LyricStyles.default1,
      reduceMotion: _reduceMotion,
    );
    if (!widget.drawLightEnabled) return base;
    // Draw Light uses a warm white spotlight palette.
    return base.copyWith(
      textStyle: base.textStyle.copyWith(
        color: Colors.white.withValues(alpha: .38),
      ),
      activeStyle: base.activeStyle.copyWith(
        color: Colors.white.withValues(alpha: .46),
      ),
      translationStyle: base.translationStyle.copyWith(
        color: Colors.white.withValues(alpha: .48),
      ),
      translationActiveColor: Colors.white.withValues(alpha: .92),
      activeHighlightColor: const Color(0xFFFFF4DC),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion != reduceMotion) {
      _reduceMotion = reduceMotion;
      onStyleChange();
    }
  }

  @override
  LyricLayout? layout;

  @override
  Size lyricSize = Size.zero;

  @override
  final scrollYNotifier = ValueNotifier<double>(0.0);

  @override
  void onLayoutChange(LyricLayout layout) {
    super.onLayoutChange(layout);
    updateHighlightWidth();
    updateScrollY(animate: false);
  }

  @override
  void didUpdateWidget(covariant _BlurredLyricSurface oldWidget) {
    if (widget.style != oldWidget.style ||
        widget.maxBlurSigma != oldWidget.maxBlurSigma ||
        widget.blurStep != oldWidget.blurStep ||
        widget.drawLightEnabled != oldWidget.drawLightEnabled) {
      onStyleChange();
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  Widget build(BuildContext context) {
    final lyricView = wrapTouchWidget(
      context,
      SizedBox(
        width: widget.width ?? double.infinity,
        height: widget.height ?? double.infinity,
        child: Padding(
          padding: style.contentPadding.copyWith(top: 0, bottom: 0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              if (size.width != lyricSize.width ||
                  size.height != lyricSize.height) {
                lyricSize = size;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  computeLyricLayout();
                });
              }
              if (layout == null) return const SizedBox.shrink();
              Widget result = ListenableBuilder(
                listenable: controller.progressNotifier,
                builder: (context, _) => buildLineSwitch((
                  context,
                  switchState,
                ) {
                  return buildActiveHighlightWidth((double value) {
                    return ValueListenableBuilder(
                      valueListenable: scrollYNotifier,
                      builder: (context, double scrollY, child) {
                        return CustomPaint(
                          painter: _BlurredLyricPainter(
                            layout: layout!,
                            onShowLineRectsChange: (rects) {
                              showLineRects = rects;
                            },
                            style: style,
                            playIndex: controller.activeIndexNotifiter.value,
                            activeHighlightWidth: value,
                            isSelecting: controller.isSelectingNotifier.value,
                            scrollY: scrollY,
                            onAnchorIndexChange: (index) {
                              scheduleMicrotask(() {
                                controller.selectedIndexNotifier.value = index;
                              });
                            },
                            switchState: switchState,
                            maxBlurSigma: widget.maxBlurSigma,
                            blurStep: widget.blurStep,
                            drawLightEnabled: widget.drawLightEnabled,
                            progress:
                                controller.progressNotifier.value +
                                Duration(milliseconds: controller.lyricOffset),
                          ),
                          size: lyricSize,
                        );
                      },
                    );
                  });
                }),
              );
              return wrapMaskIfNeed(result);
            },
          ),
        ),
      ),
    );
    return lyricView;
  }
}

class _BlurredLyricPainter extends LyricPainter {
  _BlurredLyricPainter({
    required super.layout,
    required super.playIndex,
    required super.scrollY,
    required super.onAnchorIndexChange,
    required super.activeHighlightWidth,
    required super.switchState,
    required super.isSelecting,
    required super.onShowLineRectsChange,
    required super.style,
    required this.maxBlurSigma,
    required this.blurStep,
    required this.drawLightEnabled,
    required this.progress,
  });

  final double maxBlurSigma;
  final double blurStep;
  final bool drawLightEnabled;

  final Duration progress;

  @override
  void drawLine(
    Canvas canvas,
    LineMetrics metric,
    Size size,
    int index,
    bool isInAnchorArea,
  ) {
    if (drawLightEnabled && index == playIndex && !isSelecting) {
      final selection = lyricGlowSelection(metric.line, progress);
      if (selection != null) {
        final painter = metric.activeMaskPainter;
        final boxes = painter.getBoxesForSelection(selection);
        canvas.save();
        canvas.translate(calcContentAliginOffset(painter.width, size.width), 0);
        // Only the sung word gets a halo. One local blur layer per wrapped box;
        // decorations themselves are static and have no animation controllers.
        for (final box in boxes) {
          final rect = box.toRect();
          canvas.saveLayer(
            rect.inflate(18),
            Paint()
              ..imageFilter = ImageFilter.blur(sigmaX: 6, sigmaY: 6)
              ..colorFilter = const ColorFilter.mode(
                Color(0xFFFFE6B4),
                BlendMode.srcIn,
              ),
          );
          canvas.clipRect(rect);
          painter.paint(canvas, Offset.zero);
          canvas.restore();
        }
        canvas.restore();
      }
    }
    _drawBlurredLine(canvas, metric, size, index, isInAnchorArea);
  }

  void _drawBlurredLine(
    Canvas canvas,
    LineMetrics metric,
    Size size,
    int index,
    bool isInAnchorArea,
  ) {
    final distance = (index - playIndex).abs();
    final shouldStaySharp = distance == 0 || (isSelecting && isInAnchorArea);
    if (shouldStaySharp || maxBlurSigma <= 0) {
      super.drawLine(canvas, metric, size, index, isInAnchorArea);
      return;
    }

    final sigma = math.min(maxBlurSigma, blurStep * distance).toDouble();
    if (sigma <= 0) {
      super.drawLine(canvas, metric, size, index, isInAnchorArea);
      return;
    }

    final blurPaint = Paint()
      ..imageFilter = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
    canvas.saveLayer(null, blurPaint);
    super.drawLine(canvas, metric, size, index, isInAnchorArea);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BlurredLyricPainter oldDelegate) {
    return super.shouldRepaint(oldDelegate) ||
        oldDelegate.maxBlurSigma != maxBlurSigma ||
        oldDelegate.blurStep != blurStep ||
        oldDelegate.drawLightEnabled != drawLightEnabled ||
        oldDelegate.progress != progress ||
        oldDelegate.style != style;
  }
}
