import 'package:flutter/material.dart';
import '../design_tokens.dart';

import '../../models/music_models.dart';

Future<AudioQuality?> showAudioQualitySheet({
  required BuildContext context,
  required AudioQuality selected,
  String title = '选择音质',
  String? subtitle,
}) {
  return showModalBottomSheet<AudioQuality>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxWidth: 560,
      maxHeight: MediaQuery.sizeOf(context).height * .9,
    ),
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final colorScheme = theme.colorScheme;
      void select(AudioQuality? quality) {
        if (quality != null) Navigator.of(sheetContext).pop(quality);
      }

      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              AudioQualityOptions(selected: selected, onChanged: select),
            ],
          ),
        ),
      );
    },
  );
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
                child: Row(
                  children: [
                    for (final quality in AudioQuality.values)
                      Expanded(
                        child: _CompactQualityOption(
                          quality: quality,
                          selected: selected == quality,
                          onTap: () => onChanged(quality),
                        ),
                      ),
                  ],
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
        color: selected ? colors.surface : Colors.transparent,
        elevation: selected ? 1 : 0,
        shadowColor: colors.shadow.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Text(
                  quality.label.replaceFirst('音质', ''),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                  ),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return MergeSemantics(
      child: Material(
        color: selected ? colors.primaryContainer : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        quality.label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? colors.onPrimaryContainer
                              : colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        quality.badge,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: selected
                              ? colors.onPrimaryContainer
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Radio<AudioQuality>(
                  value: quality,
                  activeColor: colors.primary,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
