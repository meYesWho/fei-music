import 'dart:ui';

import 'package:flutter/material.dart';
import '../../models/music_models.dart';

Future<AudioQuality?> showAudioQualitySheet({
  required BuildContext context,
  required AudioQuality selected,
  String title = '选择音质',
  String? subtitle,
}) {
  return showModalBottomSheet<AudioQuality>(
    context: context,
    showDragHandle: false,
    elevation: 0,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxWidth: 560,
      maxHeight: MediaQuery.sizeOf(context).height * .9,
    ),
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final colorScheme = theme.colorScheme;
      void select(AudioQuality? quality) {
        if (quality != null) Navigator.of(sheetContext).pop(quality);
      }

      final isDark = theme.brightness == Brightness.dark;
      final highContrast = MediaQuery.highContrastOf(sheetContext);
      const radius = BorderRadius.all(Radius.circular(28));
      final content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colorScheme.surface.withValues(
                alpha: highContrast ? 1 : (isDark ? .94 : .96),
              ),
              colorScheme.surfaceContainerLow.withValues(
                alpha: highContrast ? 1 : (isDark ? .87 : .89),
              ),
            ],
          ),
          border: Border.all(
            color: highContrast
                ? colorScheme.outline
                : colorScheme.onSurface.withValues(alpha: isDark ? .16 : .08),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.onSurfaceVariant.withValues(alpha: .3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.4,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                _SelectedQualitySummary(quality: selected),
                const SizedBox(height: 18),
                Text(
                  '音质选项',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                AudioQualityOptions(selected: selected, onChanged: select),
              ],
            ),
          ),
        ),
      );
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: ClipRRect(
          borderRadius: radius,
          child: highContrast
              ? content
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: content,
                ),
        ),
      );
    },
  );
}

class _SelectedQualitySummary extends StatelessWidget {
  const _SelectedQualitySummary({required this.quality});

  final AudioQuality quality;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.primary.withValues(alpha: .18)),
      ),
      child: Row(
        children: [
          Icon(_qualityIcon(quality), color: colors.primary, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前音质',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${quality.label} · ${quality.badge}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.check_circle_rounded, color: colors.primary, size: 20),
        ],
      ),
    );
  }
}

/// Inline single-choice options shared by settings and the player sheet.
class AudioQualityOptions extends StatelessWidget {
  const AudioQualityOptions({
    super.key,
    required this.selected,
    required this.onChanged,
    this.compact = false,
  });

  final bool compact;
  final AudioQuality selected;
  final ValueChanged<AudioQuality> onChanged;

  @override
  Widget build(BuildContext context) {
    return RadioGroup<AudioQuality>(
      groupValue: selected,
      onChanged: (quality) {
        if (quality != null) onChanged(quality);
      },
      child: compact
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: .6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    final stacked = constraints.maxWidth < 288 * textScale;
                    final options = [
                      for (final quality in AudioQuality.values)
                        _CompactQualityOption(
                          quality: quality,
                          selected: selected == quality,
                          onTap: () => onChanged(quality),
                        ),
                    ];
                    if (stacked) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < options.length; i++) ...[
                            if (i > 0) const SizedBox(height: 4),
                            options[i],
                          ],
                        ],
                      );
                    }
                    return Row(
                      children: [
                        for (var i = 0; i < options.length; i++) ...[
                          if (i > 0) const SizedBox(width: 4),
                          Expanded(child: options[i]),
                        ],
                      ],
                    );
                  },
                ),
              ),
            )
          : Column(
              children: [
                for (final quality in AudioQuality.values) ...[
                  if (quality != AudioQuality.values.first)
                    const SizedBox(height: 10),
                  _QualityOption(
                    quality: quality,
                    selected: selected == quality,
                    onTap: () => onChanged(quality),
                  ),
                ],
              ],
            ),
    );
  }
}

class _CompactQualityOption extends StatelessWidget {
  const _CompactQualityOption({
    required this.quality,
    required this.selected,
    required this.onTap,
  });
  final AudioQuality quality;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? colors.primaryContainer : Colors.transparent,
        elevation: selected ? 1 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(
            color: selected ? colors.primary : Colors.transparent,
          ),
        ),
        shadowColor: colors.shadow.withValues(alpha: .15),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34),
            child: Center(
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (selected) ...[
                          ExcludeSemantics(
                            child: Icon(
                              Icons.check_rounded,
                              size: 13,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 2),
                        ],
                        Flexible(
                          child: Text(
                            quality.label.replaceFirst('音质', ''),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.15,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: selected
                                  ? colors.onPrimaryContainer
                                  : colors.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      switch (quality) {
                        AudioQuality.standard => '流量较少',
                        AudioQuality.high => '流量适中',
                        AudioQuality.lossless => '流量较大',
                      },
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 1.15,
                        fontWeight: FontWeight.w500,
                        color: selected
                            ? colors.onPrimaryContainer.withValues(alpha: .8)
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QualityOption extends StatelessWidget {
  const _QualityOption({
    required this.quality,
    required this.selected,
    required this.onTap,
  });

  final AudioQuality quality;
  final bool selected;
  final VoidCallback onTap;

  String get _dataUsageHint => switch (quality) {
    AudioQuality.standard => '流量消耗较少',
    AudioQuality.high => '兼顾音质与流量',
    AudioQuality.lossless => '流量消耗较大',
  };

  String get _detail => switch (quality) {
    AudioQuality.standard => '适合移动网络与日常收听',
    AudioQuality.high => '清晰度与流量消耗更均衡',
    AudioQuality.lossless => '保留更多细节，文件与流量较大',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return MergeSemantics(
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: selected
                ? colors.primaryContainer.withValues(alpha: .68)
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: .08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(14) / 14;
                  final stacked = constraints.maxWidth < 280 * textScale;
                  final qualityIcon = Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: selected
                          ? colors.surface.withValues(alpha: .82)
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _qualityIcon(quality),
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      size: 22,
                    ),
                  );
                  final details = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        quality.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 7,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            quality.badge,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: selected
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _dataUsageHint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.25,
                        ),
                      ),
                    ],
                  );
                  final radio = Radio<AudioQuality>(
                    value: quality,
                    activeColor: colors.primary,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                  );
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [qualityIcon, const Spacer(), radio]),
                        const SizedBox(height: 8),
                        details,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      qualityIcon,
                      const SizedBox(width: 12),
                      Expanded(child: details),
                      const SizedBox(width: 8),
                      radio,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

IconData _qualityIcon(AudioQuality quality) => switch (quality) {
  AudioQuality.standard => Icons.data_usage_rounded,
  AudioQuality.high => Icons.high_quality_rounded,
  AudioQuality.lossless => Icons.graphic_eq_rounded,
};
