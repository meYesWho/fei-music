import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/core/lyric_styles.dart';
import 'package:kgka_music_hl/core/lyric_switch_animation.dart';

void main() {
  test('presets configure lyric line switch animation', () {
    final gentle = LyricSwitchAnimationPreset.gentle.applyTo(
      LyricStyles.default1,
    );
    final lively = LyricSwitchAnimationPreset.lively.applyTo(
      LyricStyles.default1,
    );
    final disabled = LyricSwitchAnimationPreset.disabled.applyTo(
      LyricStyles.default1,
    );

    expect(gentle.enableSwitchAnimation, isTrue);
    expect(gentle.switchEnterDuration, const Duration(milliseconds: 300));
    expect(gentle.switchExitDuration, const Duration(milliseconds: 260));
    expect(gentle.switchEnterCurve, Curves.easeOutCubic);
    expect(gentle.switchExitCurve, Curves.easeInCubic);
    expect(gentle.lineGap, LyricStyles.default1.lineGap);
    expect(lively.enableSwitchAnimation, isTrue);
    expect(lively.switchEnterDuration, const Duration(milliseconds: 440));
    expect(lively.switchExitDuration, const Duration(milliseconds: 320));
    expect(lively.switchEnterCurve, Curves.easeOutBack);
    expect(lively.switchExitCurve, Curves.easeInOutCubic);
    expect(disabled.enableSwitchAnimation, isFalse);
    expect(disabled.switchEnterDuration, Duration.zero);
    expect(disabled.switchExitDuration, Duration.zero);
  });

  test('preset survives storage encoding and unknown values fall back', () {
    expect(
      LyricSwitchAnimationPreset.fromStorage(
        LyricSwitchAnimationPreset.lively.storageValue,
      ),
      LyricSwitchAnimationPreset.lively,
    );
    expect(
      LyricSwitchAnimationPreset.fromStorage('unknown'),
      LyricSwitchAnimationPreset.gentle,
    );
    expect(
      LyricSwitchAnimationPreset.fromStorage(null),
      LyricSwitchAnimationPreset.gentle,
    );
  });

  test('system reduced motion disables line switch animation', () {
    for (final preset in [...LyricSwitchAnimationPreset.values]) {
      final style = preset.applyTo(LyricStyles.default1, reduceMotion: true);
      expect(style.enableSwitchAnimation, isFalse);
      expect(style.switchEnterDuration, Duration.zero);
      expect(style.switchExitDuration, Duration.zero);
    }
  });

  test('new effects persist and preserve layout and highlighting settings', () {
    for (final name in ['perspectiveFlip', 'sideSlide']) {
      final preset = LyricSwitchAnimationPreset.fromStorage(name);
      expect(preset.storageValue, name);
      final style = preset.applyTo(LyricStyles.default1);
      expect(style.enableSwitchAnimation, isTrue);
      expect(style.lineGap, LyricStyles.default1.lineGap);
      expect(
        style.activeHighlightColor,
        LyricStyles.default1.activeHighlightColor,
      );
    }
  });

  test('slide translates sideways while flip adds perspective rotation', () {
    const size = Size(300, 80);
    final slide = LyricSwitchAnimationPreset.fromStorage('sideSlide');
    final flip = LyricSwitchAnimationPreset.fromStorage('perspectiveFlip');
    final slideFrame = slide.lineTransform(.5, entering: true, size: size);
    final flipFrame = flip.lineTransform(.5, entering: true, size: size);
    expect(slideFrame.entry(0, 3), greaterThan(0));
    expect(slideFrame.entry(2, 1), 0);
    expect(flipFrame.entry(2, 1).abs(), greaterThan(.01));
    expect(flipFrame.entry(3, 1).abs(), greaterThan(0));
    for (final preset in [slide, flip]) {
      expect(
        preset.lineTransform(1, entering: true, size: size).isIdentity(),
        isTrue,
      );
      expect(
        preset.lineTransform(0, entering: false, size: size).isIdentity(),
        isTrue,
      );
      expect(
        preset.lineTransform(1, entering: false, size: size).isIdentity(),
        isTrue,
      );
    }
  });
}
