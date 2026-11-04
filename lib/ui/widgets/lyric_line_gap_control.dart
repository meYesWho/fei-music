import 'package:flutter/material.dart';

import '../../controllers/theme_controller.dart';

/// Shared by the full-player lyric sheet and the lyrics settings page.
class LyricLineGapControl extends StatelessWidget {
  const LyricLineGapControl({super.key, required this.theme});

  final ThemeController theme;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: theme,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('行间距')),
            Text(
              theme.lyricLineGap == 0
                  ? '默认'
                  : '默认 + ${theme.lyricLineGap.round()}',
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: theme.lyricLineGap == 0
                  ? null
                  : () => theme.setLyricLineGap(0),
              child: const Text('重置'),
            ),
          ],
        ),
        Slider(
          key: const ValueKey('lyric-line-gap'),
          value: theme.lyricLineGap,
          min: 0,
          max: 48,
          divisions: 24,
          label: theme.lyricLineGap == 0
              ? '默认'
              : '+${theme.lyricLineGap.round()}',
          onChanged: theme.setLyricLineGap,
        ),
      ],
    ),
  );
}
