import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';

String lyricStyleLabel(bool drawLightEnabled) => drawLightEnabled ? '舞台' : '标准';

Future<void> showLyricStyleSheet({
  required BuildContext context,
  required PlayerController player,
}) async {
  final selected = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: RadioGroup<bool>(
          groupValue: player.drawLightLyricsEnabled,
          onChanged: (value) {
            if (value != null) Navigator.of(sheetContext).pop(value);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  '歌词样式',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
              ),
              const RadioListTile<bool>(
                value: false,
                title: Text('标准'),
                subtitle: Text('原有歌词样式'),
              ),
              const RadioListTile<bool>(
                value: true,
                title: Text('舞台'),
                subtitle: Text('当前句与下一句，简洁舞台歌词'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (selected != null) {
    await player.setDrawLightLyricsEnabled(selected);
  }
}

/// Inline selection in the player's lyric layout sheet.
class LyricStyleSelector extends StatelessWidget {
  const LyricStyleSelector({super.key, required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: player,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('歌词样式'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final enabled in [false, true])
              ChoiceChip(
                label: Text(lyricStyleLabel(enabled)),
                selected: player.drawLightLyricsEnabled == enabled,
                onSelected: (_) => player.setDrawLightLyricsEnabled(enabled),
              ),
          ],
        ),
      ],
    ),
  );
}
