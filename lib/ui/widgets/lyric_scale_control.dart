import 'package:flutter/material.dart';

import 'lyric_slider_row.dart';

/// 歌词字号：0.7x ~ 1.6x，步进按钮 + 滑块，方便精确调到想要的档位。
class LyricScaleControl extends StatelessWidget {
  const LyricScaleControl({
    super.key,
    required this.value,
    required this.onChanged,
  });

  static const _min = .7;
  static const _max = 1.6;

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final percent = (value * 100).round();
    final isDefault = (value - 1).abs() < .01;
    return LyricSliderRow(
      label: '字号',
      valueText: '$percent%',
      value: value,
      min: _min,
      max: _max,
      divisions: 18,
      step: .05,
      sliderKey: const ValueKey('lyric-font-scale'),
      onChanged: onChanged,
      onReset: isDefault ? null : () => onChanged(1),
    );
  }
}
