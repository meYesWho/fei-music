import 'package:flutter/material.dart';

import '../../controllers/theme_controller.dart';
import '../widgets/settings_widgets.dart';

class PlaybackPanelSettingsPage extends StatefulWidget {
  const PlaybackPanelSettingsPage({super.key, required this.theme});

  final ThemeController theme;

  @override
  State<PlaybackPanelSettingsPage> createState() =>
      _PlaybackPanelSettingsPageState();
}

class _PlaybackPanelSettingsPageState extends State<PlaybackPanelSettingsPage> {
  double? _draftWidth;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.theme,
      builder: (context, _) {
        final theme = widget.theme;
        final colors = Theme.of(context).colorScheme;
        final fraction = _draftWidth ?? theme.carPanelWidthFraction;
        final panel = Expanded(
          flex: (fraction * 100).round(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(Icons.lyrics_rounded, color: colors.onPrimaryContainer),
                  for (final width in [1.0, .7, .9])
                    FractionallySizedBox(
                      widthFactor: width,
                      child: Container(
                        height: 4,
                        color: colors.onPrimaryContainer.withValues(alpha: .5),
                      ),
                    ),
                  Icon(
                    Icons.play_circle_fill_rounded,
                    color: colors.onPrimaryContainer,
                  ),
                ],
              ),
            ),
          ),
        );
        return Scaffold(
          appBar: AppBar(title: const Text('播放面板')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(
                '调整车机横屏布局中的歌词播放面板。',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: AspectRatio(
                    aspectRatio: 2.5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          key: const ValueKey('playback-panel-preview'),
                          textDirection: theme.carPanelOnRight
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          children: [
                            panel,
                            const SizedBox(width: 12),
                            Expanded(
                              flex: ((1 - fraction) * 100).round(),
                              child: Center(
                                child: Text(
                                  '浏览区域',
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              const SettingsSectionHeader(title: '面板位置'),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                key: const ValueKey('playback-panel-side'),
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.align_horizontal_left_rounded),
                    label: Text('左侧'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.align_horizontal_right_rounded),
                    label: Text('右侧'),
                  ),
                ],
                selected: {theme.carPanelOnRight},
                onSelectionChanged: (selected) =>
                    theme.setCarPanelOnRight(selected.single),
              ),
              const SizedBox(height: 28),
              const SettingsSectionHeader(title: '面板宽度'),
              const SizedBox(height: 8),
              SettingsCard(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Row(
                      children: [
                        const Expanded(child: Text('占屏幕宽度')),
                        Text(
                          '${(fraction * 100).round()}%',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Slider(
                    key: const ValueKey('playback-panel-width'),
                    min: .26,
                    max: .66,
                    divisions: 40,
                    value: fraction,
                    label: '${(fraction * 100).round()}%',
                    semanticFormatterCallback: (value) =>
                        '${(value * 100).round()}%',
                    onChanged: (value) => setState(() => _draftWidth = value),
                    onChangeEnd: (value) {
                      theme.setCarPanelWidthFraction(value);
                      setState(() => _draftWidth = null);
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      '窄屏会自动调整宽度，为播放按钮和浏览内容保留足够空间。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() => _draftWidth = null);
                    theme.setCarPanelOnRight(false);
                    theme.setCarPanelWidthFraction(.40);
                  },
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('恢复默认布局'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
