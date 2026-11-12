import 'package:flutter/material.dart';

import '../../controllers/theme_controller.dart';
import 'lyric_slider_row.dart';

/// 歌词行间距：在默认值基础上加 0~48，播放页弹层与歌词设置页共用。
class LyricLineGapControl extends StatelessWidget {
  const LyricLineGapControl({super.key, required this.theme});

  final ThemeController theme;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: theme,
    builder: (context, _) {
      final gap = theme.lyricLineGap;
      return LyricSliderRow(
        label: '行间距',
        valueText: gap == 0 ? '默认' : '默认 +${gap.round()}',
        value: gap,
        min: 0,
        max: 48,
        divisions: 24,
        step: 2,
        sliderKey: const ValueKey('lyric-line-gap'),
        onChanged: theme.setLyricLineGap,
        onReset: gap == 0 ? null : () => theme.setLyricLineGap(0),
      );
    },
  );
}
