import 'package:flutter/material.dart';

/// 歌词排版里统一的「标题 + 数值 + 重置 / 减号 + 滑块 + 加号」控件。
///
/// 字号与行间距共用这一套，保证两行视觉一致，并且步进按钮做到 44×44，
/// 手指点得准——纯滑块在弹层里太细，很难精确调到想要的档位。
class LyricSliderRow extends StatelessWidget {
  const LyricSliderRow({
    super.key,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onReset,
    this.sliderKey,
    this.divisions,
    this.step = 1,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  /// 为空表示不需要重置按钮高亮（例如已经是默认值）。
  final VoidCallback? onReset;

  final Key? sliderKey;
  final int? divisions;
  final double step;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clamped = value.clamp(min, max);
    final canDecrease = clamped > min + .001;
    final canIncrease = clamped < max - .001;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .1,
                  color: colors.onSurface,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                valueText,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 4),
            TextButton(
              onPressed: onReset,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.padded,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('重置'),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            _StepButton(
              icon: Icons.remove_rounded,
              onTap: canDecrease
                  ? () => onChanged((clamped - step).clamp(min, max))
                  : null,
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 6,
                  showValueIndicator: ShowValueIndicator.never,
                  activeTrackColor: colors.primary,
                  inactiveTrackColor: colors.primary.withValues(alpha: .16),
                  thumbColor: colors.primary,
                  overlayColor: colors.primary.withValues(alpha: .14),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 11,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 22,
                  ),
                  trackShape: const RoundedRectSliderTrackShape(),
                ),
                // 48 高度保证滑块整行都容易按到。
                child: SizedBox(
                  height: 48,
                  child: Slider(
                    key: sliderKey,
                    value: clamped,
                    min: min,
                    max: max,
                    divisions: divisions,
                    onChanged: onChanged,
                  ),
                ),
              ),
            ),
            _StepButton(
              icon: Icons.add_rounded,
              onTap: canIncrease
                  ? () => onChanged((clamped + step).clamp(min, max))
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}

/// 滑块两侧的加减按钮：圆形、44×44 热区，按下有明显底色反馈。
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: enabled
            ? colors.primary.withValues(alpha: .12)
            : colors.surfaceContainerHighest.withValues(alpha: .5),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 44,
            child: Icon(
              icon,
              size: 22,
              color: enabled
                  ? colors.primary
                  : colors.onSurfaceVariant.withValues(alpha: .4),
            ),
          ),
        ),
      ),
    );
  }
}
