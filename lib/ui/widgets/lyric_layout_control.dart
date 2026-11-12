import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/app_haptics.dart';

/// 歌词正文对齐方式（持久化于 SharedPreferences）。
///
/// 每个取值同时给出 flutter_lyric 的 `textAlign` 与 `contentAlignment`，
/// 保持文字对齐与整行容器对齐一致，避免靠右时出现"文字靠右、容器居中"。
enum LyricLayout {
  left(
    label: '靠左',
    icon: Icons.format_align_left_rounded,
    textAlign: TextAlign.left,
    contentAlignment: CrossAxisAlignment.start,
  ),
  center(
    label: '居中',
    icon: Icons.format_align_center_rounded,
    textAlign: TextAlign.center,
    contentAlignment: CrossAxisAlignment.center,
  ),
  right(
    label: '靠右',
    icon: Icons.format_align_right_rounded,
    textAlign: TextAlign.right,
    contentAlignment: CrossAxisAlignment.end,
  );

  const LyricLayout({
    required this.label,
    required this.icon,
    required this.textAlign,
    required this.contentAlignment,
  });

  final String label;
  final IconData icon;
  final TextAlign textAlign;
  final CrossAxisAlignment contentAlignment;
}

const lyricLayoutPreferenceKey = 'settings.lyric_layout';

LyricLayout lyricLayoutFromName(String? name) => LyricLayout.values.firstWhere(
  (layout) => layout.name == name,
  orElse: () => LyricLayout.left,
);

Future<LyricLayout> loadLyricLayout() async {
  final prefs = await SharedPreferences.getInstance();
  return lyricLayoutFromName(prefs.getString(lyricLayoutPreferenceKey));
}

Future<void> saveLyricLayout(LyricLayout layout) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(lyricLayoutPreferenceKey, layout.name);
}

/// 播放页歌词面板中的小型分段控件：一段底色胶囊 + 三个等宽选项。
///
/// 选中项用 primary 实底 + onPrimary 文字/图标，未选中保留背景色，
/// 供对齐方式与歌词模式共用，避免两处交互风格打架。
class LyricSegmentedControl<T> extends StatelessWidget {
  const LyricSegmentedControl({
    super.key,
    required this.values,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
    this.iconBuilder,
    this.keyBuilder,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelBuilder;
  final ValueChanged<T> onSelected;
  final IconData? Function(T value)? iconBuilder;
  final Key Function(T value)? keyBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final value in values)
            Expanded(
              child: _LyricSegment(
                key: keyBuilder?.call(value),
                label: labelBuilder(value),
                icon: iconBuilder?.call(value),
                selected: value == selected,
                onTap: () {
                  if (value == selected) return;
                  AppHaptics.selectionClick();
                  onSelected(value);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _LyricSegment extends StatelessWidget {
  const _LyricSegment({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(10);
    final foreground = selected ? colors.onPrimary : colors.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? colors.primary : Colors.transparent,
          borderRadius: radius,
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: .28),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 16, color: foreground),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .1,
                        color: foreground,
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

/// Inline alignment selector in the player's lyric layout sheet.
class LyricLayoutSelector extends StatelessWidget {
  const LyricLayoutSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final LyricLayout value;
  final ValueChanged<LyricLayout> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '对齐方式',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: .1,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        LyricSegmentedControl<LyricLayout>(
          values: LyricLayout.values,
          selected: value,
          labelBuilder: (layout) => layout.label,
          iconBuilder: (layout) => layout.icon,
          keyBuilder: (layout) => ValueKey('lyric-layout-${layout.name}'),
          onSelected: onChanged,
        ),
      ],
    );
  }
}
