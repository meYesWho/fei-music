import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_lyric/core/lyric_style.dart';

enum LyricSwitchAnimationPreset {
  gentle,
  lively,
  perspectiveFlip,
  sideSlide,
  disabled;

  String get label => switch (this) {
    LyricSwitchAnimationPreset.gentle => '柔和',
    LyricSwitchAnimationPreset.lively => '灵动',
    LyricSwitchAnimationPreset.perspectiveFlip => '透视翻页',
    LyricSwitchAnimationPreset.sideSlide => '侧滑入场',
    LyricSwitchAnimationPreset.disabled => '关闭',
  };

  String get description => switch (this) {
    LyricSwitchAnimationPreset.gentle => '轻缓缩放，过渡自然',
    LyricSwitchAnimationPreset.lively => '弹性放大，切换更醒目',
    LyricSwitchAnimationPreset.perspectiveFlip => '轻微立体翻转，像翻动歌词卡片',
    LyricSwitchAnimationPreset.sideSlide => '歌词从侧边滑入，切换利落轻快',
    LyricSwitchAnimationPreset.disabled => '直接切换，不播放行间动画',
  };

  String get storageValue => name;

  Duration get enterDuration => switch (this) {
    LyricSwitchAnimationPreset.gentle => const Duration(milliseconds: 300),
    LyricSwitchAnimationPreset.lively => const Duration(milliseconds: 440),
    LyricSwitchAnimationPreset.perspectiveFlip => const Duration(
      milliseconds: 460,
    ),
    LyricSwitchAnimationPreset.sideSlide => const Duration(milliseconds: 340),
    LyricSwitchAnimationPreset.disabled => Duration.zero,
  };

  Duration get exitDuration => switch (this) {
    LyricSwitchAnimationPreset.gentle => const Duration(milliseconds: 260),
    LyricSwitchAnimationPreset.lively => const Duration(milliseconds: 320),
    LyricSwitchAnimationPreset.perspectiveFlip => const Duration(
      milliseconds: 340,
    ),
    LyricSwitchAnimationPreset.sideSlide => const Duration(milliseconds: 260),
    LyricSwitchAnimationPreset.disabled => Duration.zero,
  };

  Curve get enterCurve => switch (this) {
    LyricSwitchAnimationPreset.gentle => Curves.easeOutCubic,
    LyricSwitchAnimationPreset.lively => Curves.easeOutBack,
    LyricSwitchAnimationPreset.perspectiveFlip ||
    LyricSwitchAnimationPreset.sideSlide => Curves.easeOutCubic,
    LyricSwitchAnimationPreset.disabled => Curves.linear,
  };

  Curve get exitCurve => switch (this) {
    LyricSwitchAnimationPreset.gentle => Curves.easeInCubic,
    LyricSwitchAnimationPreset.lively => Curves.easeInOutCubic,
    LyricSwitchAnimationPreset.perspectiveFlip ||
    LyricSwitchAnimationPreset.sideSlide => Curves.easeInOutCubic,
    LyricSwitchAnimationPreset.disabled => Curves.linear,
  };

  bool get hasLineTransform => this == perspectiveFlip || this == sideSlide;

  /// Local transform for the entire line, including wrapped text and translation.
  /// Departing lines settle back into the list instead of disappearing.
  Matrix4 lineTransform(
    double progress, {
    required bool entering,
    required Size size,
  }) {
    final t = progress.clamp(0.0, 1.0);
    if (!hasLineTransform || t == 1 || (!entering && t == 0)) {
      return Matrix4.identity();
    }
    final amount = entering ? 1 - t : -math.sin(math.pi * t);
    if (this == sideSlide) {
      final distance = math.min(32.0, size.width * .10);
      return Matrix4.translationValues(
        distance * amount * (entering ? 1 : .4),
        0,
        0,
      );
    }
    final pivotX = size.width / 2;
    final pivotY = size.height / 2;
    final perspective = Matrix4.identity()
      ..setEntry(3, 2, .0015)
      ..rotateX(amount * (entering ? .62 : .20));
    return Matrix4.identity()
      ..translateByDouble(pivotX, pivotY, 0, 1)
      ..multiply(perspective)
      ..translateByDouble(-pivotX, -pivotY, 0, 1);
  }

  Widget buildPreviewTransition(Widget child, Animation<double> animation) {
    if (this == disabled) return child;
    if (!hasLineTransform) {
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: .94, end: 1).animate(animation),
          child: child,
        ),
      );
    }
    return FadeTransition(
      opacity: animation,
      child: LayoutBuilder(
        builder: (context, constraints) => AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) => Transform(
            transform: lineTransform(
              animation.value,
              entering: true,
              size: constraints.biggest,
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  LyricStyle applyTo(LyricStyle style, {bool reduceMotion = false}) {
    final enabled =
        this != LyricSwitchAnimationPreset.disabled && !reduceMotion;
    return style.copyWith(
      enableSwitchAnimation: enabled,
      switchEnterDuration: enabled ? enterDuration : Duration.zero,
      switchExitDuration: enabled ? exitDuration : Duration.zero,
      switchEnterCurve: enterCurve,
      switchExitCurve: exitCurve,
    );
  }

  static LyricSwitchAnimationPreset fromStorage(String? value) =>
      LyricSwitchAnimationPreset.values.firstWhere(
        (preset) => preset.storageValue == value,
        orElse: () => LyricSwitchAnimationPreset.gentle,
      );
}
