import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';
import 'draw_light_stage_background.dart';
import 'lumiere_stage_scene.dart';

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
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('歌词样式', style: Theme.of(sheetContext).textTheme.titleLarge),
            const SizedBox(height: 16),
            _LyricStyleOptions(
              selected: player.drawLightLyricsEnabled,
              onChanged: (value) => Navigator.of(sheetContext).pop(value),
            ),
          ],
        ),
      ),
    ),
  );
  if (selected != null && selected != player.drawLightLyricsEnabled) {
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
        Text('歌词样式', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 12),
        _LyricStyleOptions(
          selected: player.drawLightLyricsEnabled,
          onChanged: (value) {
            if (value != player.drawLightLyricsEnabled) {
              player.setDrawLightLyricsEnabled(value);
            }
          },
        ),
      ],
    ),
  );
}

class _LyricStyleOptions extends StatelessWidget {
  const _LyricStyleOptions({required this.selected, required this.onChanged});

  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stacked =
          constraints.maxWidth < 280 ||
          MediaQuery.textScalerOf(context).scale(14) > 20;
      final cards = [
        for (final stage in [false, true])
          _LyricStyleCard(
            stage: stage,
            selected: selected == stage,
            onTap: () => onChanged(stage),
          ),
      ];
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [cards[0], const SizedBox(height: 10), cards[1]],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: cards[0]),
          const SizedBox(width: 10),
          Expanded(child: cards[1]),
        ],
      );
    },
  );
}

class _LyricStyleCard extends StatelessWidget {
  const _LyricStyleCard({
    required this.stage,
    required this.selected,
    required this.onTap,
  });

  final bool stage;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const radius = BorderRadius.all(Radius.circular(16));
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected
              ? Color.alphaBlend(
                  colors.primary.withValues(alpha: .08),
                  colors.surface,
                )
              : colors.surfaceContainerLow,
          borderRadius: radius,
          border: Border.all(
            width: 1.5,
            color: selected
                ? colors.primary.withValues(alpha: .75)
                : colors.outlineVariant.withValues(alpha: .6),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(child: _LyricStylePreview(stage: stage)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        stage
                            ? Icons.auto_awesome_rounded
                            : Icons.lyrics_outlined,
                        size: 18,
                        color: selected
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          lyricStyleLabel(stage),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: selected ? colors.primary : colors.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: selected
                            ? colors.primary
                            : colors.outline.withValues(alpha: .55),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    stage ? '光束穿雾 · 流动歌词' : '简洁阅读 · 连续滚动',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Static miniature previews keep the selector quiet while the song is playing.
class _LyricStylePreview extends StatelessWidget {
  const _LyricStylePreview({required this.stage});

  final bool stage;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final active = stage ? LumiereStageColors.lit : colors.primary;
    final secondary = stage
        ? LumiereStageColors.unlit
        : colors.onSurfaceVariant;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: double.infinity,
        height: 80,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: stage
                  ? const [
                      Color(0xFF10182D),
                      Color(0xFF0B1020),
                      Color(0xFF080D1B),
                    ]
                  : [
                      colors.surfaceContainerHighest,
                      colors.surfaceContainerLow,
                    ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (stage)
                const Positioned.fill(
                  child: CustomPaint(
                    painter: DrawLightStagePainter(phase: .18),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '上一句歌词',
                        style: TextStyle(
                          color: secondary.withValues(alpha: .45),
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '当前歌词',
                        style: TextStyle(
                          color: active,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: stage ? 1 : .3,
                          shadows: stage
                              ? const [
                                  Shadow(
                                    color: Color(0x60CBB5FF),
                                    blurRadius: 8,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      SizedBox(height: stage ? 10 : 5),
                      Text(
                        '下一句歌词',
                        style: TextStyle(
                          color: secondary.withValues(alpha: stage ? .6 : .65),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
