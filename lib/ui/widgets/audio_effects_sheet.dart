import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/player_controller.dart';
import 'liquid_glass_ui.dart';

Future<void> showAudioEffectsSheet({
  required BuildContext context,
  required PlayerController player,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(builder: (_) => AudioEffectsPage(player: player)),
);

class AudioEffectsPage extends StatefulWidget {
  const AudioEffectsPage({super.key, required this.player});
  final PlayerController player;
  @override
  State<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

class _AudioEffectsPageState extends State<AudioEffectsPage> {
  var _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: colors.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: LiquidGlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            flexibleSpace: const LiquidGlassCard(
              borderRadius: 0,
              blurSigma: 18,
              enableTouchFlex: false,
              child: SizedBox.expand(),
            ),
            leading: IconButton(
              tooltip: '返回',
              constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 28),
            ),
            title: const Text('音效设置'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('完成'),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: AnimatedBuilder(
                  animation: widget.player,
                  builder: (context, _) {
                    if (!widget.player.isAudioEffectsSupported) {
                      return _UnsupportedView(colorScheme: colors);
                    }
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                          child: _EffectTabs(
                            index: _tabIndex,
                            onChanged: (index) =>
                                setState(() => _tabIndex = index),
                          ),
                        ),
                        Expanded(
                          child: _tabIndex == 0
                              ? _EqualizerPanel(player: widget.player)
                              : _EnhancePanel(player: widget.player),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EffectTabs extends StatelessWidget {
  const _EffectTabs({required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => LiquidGlassCard(
    borderRadius: 30,
    blurSigma: 16,
    padding: const EdgeInsets.all(5),
    enableTouchFlex: false,
    child: Row(
      children: [
        for (final entry in const ['音效', '增强'].indexed)
          Expanded(
            child: Semantics(
              selected: index == entry.$1,
              child: Material(
                color: index == entry.$1
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => onChanged(entry.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: Text(
                      entry.$2,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: index == entry.$1
                            ? Theme.of(context).colorScheme.onPrimaryContainer
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _EqualizerPanel extends StatelessWidget {
  const _EqualizerPanel({required this.player});
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final config = player.equalizerConfig;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        _SectionHeading(
          title: '均衡器预设',
          subtitle: '选择一种听感，或继续微调频段',
          colorScheme: colors,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 640
                ? 4
                : constraints.maxWidth >= 300
                ? 2
                : 1;
            final width = (constraints.maxWidth - (columns - 1) * 16) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                SizedBox(
                  width: width,
                  child: _PresetCard(
                    name: '关闭',
                    description: '保留原始频响',
                    icon: Icons.power_settings_new_rounded,
                    selected: !player.equalizerEnabled,
                    onTap: () => player.setEqualizerEnabled(false),
                  ),
                ),
                for (final preset in PlayerController.equalizerPresets)
                  SizedBox(
                    width: width,
                    child: _PresetCard(
                      name: preset.name,
                      description: _presetDescription(preset.name),
                      icon: _presetIcon(preset.name),
                      selected:
                          player.equalizerEnabled &&
                          player.equalizerPresetName == preset.name,
                      onTap: () async {
                        await player.applyEqualizerPreset(preset);
                        await player.setEqualizerEnabled(true);
                      },
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        _SectionHeading(
          title: '频段调节',
          subtitle: player.equalizerEnabled ? '拖动滑块，改动会即时应用' : '启用均衡器后可调整各频段',
          colorScheme: colors,
          compact: true,
        ),
        const SizedBox(height: 10),
        _ContentSurface(
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('均衡器'),
                subtitle: Text(
                  player.equalizerEnabled ? player.equalizerPresetName : '关闭',
                ),
                value: player.equalizerEnabled,
                onChanged: player.setEqualizerEnabled,
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 80,
                child: CustomPaint(
                  painter: _EqualizerCurvePainter(
                    colorScheme: colors,
                    levels: player.equalizerLevels,
                    min: config.minMillibels,
                    max: config.maxMillibels,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(
                    '${config.minMillibels / 100} 至 +${config.maxMillibels / 100} dB',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: player.resetEqualizer,
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: const Text('重置'),
                  ),
                ],
              ),
              SizedBox(
                height: 244,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (
                        var index = 0;
                        index < config.bands.length &&
                            index < player.equalizerLevels.length;
                        index++
                      )
                        _EqualizerBandSlider(
                          label: _frequencyLabel(config.bands[index].centerHz),
                          value: player.equalizerLevels[index],
                          min: config.minMillibels,
                          max: config.maxMillibels,
                          enabled: player.equalizerEnabled,
                          onChanged: (value) => player.setEqualizerBandLevel(
                            index,
                            value,
                            persist: false,
                          ),
                          onChangeEnd: (value) =>
                              player.setEqualizerBandLevel(index, value),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '左右滑动调整各频段，设置自动保存',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.name,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final cardColor = isDark ? colors.surfaceContainer : colors.surface;
    final selectedColor = Color.alphaBlend(
      colors.primary.withValues(alpha: isDark ? .18 : .09),
      cardColor,
    );
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primary.withValues(alpha: .14)
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 19,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: colors.primary,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            name,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: selected
          ? LiquidGlassCard(
              padding: EdgeInsets.zero,
              borderRadius: 18,
              blurSigma: 0,
              backgroundColor: selectedColor,
              borderColor: colors.primary.withValues(alpha: isDark ? .85 : .65),
              enableTouchFlex: false,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: onTap,
                  child: content,
                ),
              ),
            )
          : Material(
              color: cardColor,
              elevation: 1,
              shadowColor: Colors.black.withValues(alpha: isDark ? .18 : .08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: colors.outlineVariant.withValues(
                    alpha: isDark ? .9 : .8,
                  ),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: onTap, child: content),
            ),
    );
  }
}

class _ContentSurface extends StatelessWidget {
  const _ContentSurface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final isDark = colors.brightness == Brightness.dark;
    return LiquidGlassCard(
      borderRadius: 20,
      blurSigma: highContrast ? 0 : 14,
      enableTouchFlex: false,
      backgroundColor: highContrast
          ? colors.surface
          : colors.surface.withValues(alpha: isDark ? .76 : .82),
      borderColor: highContrast
          ? colors.outline
          : colors.onSurface.withValues(alpha: isDark ? .16 : .1),
      padding: const EdgeInsets.all(16),
      child: Material(color: Colors.transparent, child: child),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.subtitle,
    required this.colorScheme,
    this.compact = false,
  });

  final String title;
  final String subtitle;
  final ColorScheme colorScheme;
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 3,
        height: compact ? 34 : 40,
        margin: const EdgeInsets.only(top: 2, right: 11),
        decoration: BoxDecoration(
          color: colorScheme.primary,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

String _presetDescription(String name) => switch (name) {
  '平直' => '均衡自然',
  '流行' => '明亮有活力',
  '摇滚' => '节奏更鲜明',
  '人声' => '突出人声细节',
  '低音' => '低频更饱满',
  '古典' => '细腻而舒展',
  '电子' => '低频与高频增强',
  _ => '均衡器预设',
};

IconData _presetIcon(String name) => switch (name) {
  '平直' => Icons.horizontal_rule_rounded,
  '流行' => Icons.music_note_rounded,
  '摇滚' => Icons.graphic_eq_rounded,
  '人声' => Icons.mic_none_rounded,
  '低音' => Icons.speaker_rounded,
  '古典' => Icons.piano_rounded,
  '电子' => Icons.bolt_rounded,
  _ => Icons.tune_rounded,
};

class _EqualizerBandSlider extends StatelessWidget {
  const _EqualizerBandSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final ValueChanged<int> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dbValue = value / 100;
    return SizedBox(
      width: 68,
      child: Column(
        children: [
          SizedBox(
            height: 28,
            child: Text(
              dbValue == 0 ? '0' : dbValue.toStringAsFixed(1),
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            child: RotatedBox(
              quarterTurns: -1,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 17,
                    disabledThumbRadius: 17,
                  ),
                  activeTrackColor: colorScheme.primary,
                  inactiveTrackColor: colorScheme.outlineVariant,
                ),
                child: Slider(
                  value: value.toDouble(),
                  min: min.toDouble(),
                  max: max.toDouble(),
                  onChanged: enabled ? (next) => onChanged(next.round()) : null,
                  onChangeEnd: enabled
                      ? (next) => onChangeEnd(next.round())
                      : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: enabled
                  ? colorScheme.onSurface
                  : colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EnhancePanel extends StatelessWidget {
  const _EnhancePanel({required this.player});
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bassPercent = (player.bassBoostStrength * 100).round();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        _SectionHeading(
          title: '声音增强',
          subtitle: '选择需要的增强方式，随时可以关闭',
          colorScheme: colors,
        ),
        const SizedBox(height: 18),
        if (player.isBassBoostSupported)
          _ContentSurface(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: _FeatureIcon(
                    icon: Icons.speaker_rounded,
                    colorScheme: colors,
                  ),
                  title: const Text('低音增强'),
                  subtitle: const Text('增强低频的力度与厚度'),
                  value: player.bassBoostEnabled,
                  onChanged: player.setBassBoostEnabled,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      '强度',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        label: '$bassPercent%',
                        value: player.bassBoostStrength,
                        onChanged: player.bassBoostEnabled
                            ? (value) => player.setBassBoostStrength(
                                value,
                                persist: false,
                              )
                            : null,
                        onChangeEnd: player.bassBoostEnabled
                            ? player.setBassBoostStrength
                            : null,
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text('$bassPercent%', textAlign: TextAlign.end),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        _ContentSurface(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: _FeatureIcon(
              icon: Icons.volume_up_rounded,
              colorScheme: colors,
            ),
            title: const Text('音量均衡'),
            subtitle: Text(
              player.isVolumeNormalizationSupported
                  ? '减少歌曲之间的音量差异'
                  : '当前设备暂不支持，为避免杂音已停用',
            ),
            value: player.volumeNormalizationEnabled,
            onChanged: player.isVolumeNormalizationSupported
                ? player.setVolumeNormalizationEnabled
                : null,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '设置即时生效并自动保存',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _FeatureIcon extends StatelessWidget {
  const _FeatureIcon({required this.icon, required this.colorScheme});

  final IconData icon;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    alignment: Alignment.center,
    child: Icon(icon, color: colorScheme.onPrimaryContainer, size: 21),
  );
}

class _EqualizerCurvePainter extends CustomPainter {
  const _EqualizerCurvePainter({
    required this.colorScheme,
    required this.levels,
    required this.min,
    required this.max,
  });

  final ColorScheme colorScheme;
  final List<int> levels;
  final int min;
  final int max;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = colorScheme.outlineVariant.withValues(alpha: .56)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final zeroY = _levelToY(0, size.height);
    final zeroPaint = Paint()
      ..color = colorScheme.primary.withValues(alpha: .62)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), zeroPaint);

    if (levels.isEmpty) {
      return;
    }

    final linePaint = Paint()
      ..color = colorScheme.primary
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (var index = 0; index < levels.length; index++) {
      final x = levels.length == 1
          ? size.width / 2
          : size.width * index / (levels.length - 1);
      final y = _levelToY(levels[index], size.height);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, linePaint);
  }

  double _levelToY(int level, double height) {
    final span = (max - min).abs();
    if (span == 0) {
      return height / 2;
    }
    final normalized = ((level - min) / span).clamp(0.0, 1.0);
    return height * (1 - normalized);
  }

  @override
  bool shouldRepaint(covariant _EqualizerCurvePainter oldDelegate) {
    return oldDelegate.levels != levels ||
        oldDelegate.min != min ||
        oldDelegate.max != max ||
        oldDelegate.colorScheme != colorScheme;
  }
}

class _UnsupportedView extends StatelessWidget {
  const _UnsupportedView({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 42,
              color: colorScheme.primary,
            ),
            const SizedBox(height: 14),
            Text(
              '当前平台暂不支持音效调节',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Android 设备播放时可使用多段均衡器、预设和低音增强。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _frequencyLabel(int hz) {
  if (hz >= 1000) {
    final khz = hz / 1000;
    return khz == khz.roundToDouble()
        ? '${khz.round()}k'
        : '${khz.toStringAsFixed(1)}k';
  }
  return '$hz';
}
