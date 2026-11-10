import 'package:flutter/material.dart';

/// Matches the lyric line-spacing control while retaining the saved scale range.
class LyricScaleControl extends StatelessWidget {
  const LyricScaleControl({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(child: Text('歌词字号')),
          Text('${(value * 100).round()}%'),
          const SizedBox(width: 8),
          TextButton(
            onPressed: (value - 1).abs() < .01 ? null : () => onChanged(1),
            child: const Text('重置'),
          ),
        ],
      ),
      Slider(
        key: const ValueKey('lyric-font-scale'),
        value: value.clamp(.7, 1.6),
        min: .7,
        max: 1.6,
        divisions: 18,
        label: '${(value * 100).round()}%',
        onChanged: onChanged,
      ),
    ],
  );
}
