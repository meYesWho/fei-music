import 'package:flutter/material.dart';
import '../../services/app_haptics.dart';

class HomeTopTabs extends StatelessWidget {
  const HomeTopTabs({required this.index, required this.onChanged, super.key});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const tabs = <(String, IconData)>[
      ('推荐', Icons.auto_awesome_rounded),
      ('排行榜', Icons.leaderboard_rounded),
      ('电台', Icons.radio_rounded),
      ('听书', Icons.headphones_rounded),
    ];
    final style = DefaultTextStyle.of(
      context,
    ).style.copyWith(fontSize: 13, height: 1.25, fontWeight: FontWeight.w700);
    final textScaler = MediaQuery.textScalerOf(context);
    final widths = tabs.map((tab) {
      final painter = TextPainter(
        text: TextSpan(text: tab.$1, style: style),
        textDirection: Directionality.of(context),
        textScaler: textScaler,
      )..layout();
      final width = painter.width + 40;
      painter.dispose();
      return width;
    }).toList();
    final naturalWidth = widths.reduce((a, b) => a + b) + (tabs.length - 1) * 8;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = naturalWidth.clamp(0.0, constraints.maxWidth).toDouble();
        final stacked = width < naturalWidth;
        final visualHeight = stacked
            ? (textScaler.scale(13) * 1.25 + 32).clamp(36.0, double.infinity)
            : 36.0;
        return SizedBox(
          width: width,
          height: visualHeight + 12,
          child: Row(
            children: [
              for (final tab in tabs.indexed) ...[
                if (tab.$1 > 0) const SizedBox(width: 8),
                Expanded(
                  flex: (widths[tab.$1] * 100).round(),
                  child: Semantics(
                    selected: index == tab.$1,
                    button: true,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          AppHaptics.selectionClick();
                          onChanged(tab.$1);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            height: visualHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: index == tab.$1
                                  ? scheme.primary
                                  : scheme.surfaceContainerHigh,
                              border: Border.all(
                                color: index == tab.$1
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: IconTheme(
                              data: IconThemeData(
                                size: 16,
                                color: index == tab.$1
                                    ? scheme.onPrimary
                                    : scheme.onSurface,
                              ),
                              child: Builder(
                                builder: (context) => Flex(
                                  direction: stacked
                                      ? Axis.vertical
                                      : Axis.horizontal,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    ExcludeSemantics(child: Icon(tab.$2.$2)),
                                    SizedBox(
                                      width: stacked ? 0 : 4,
                                      height: stacked ? 4 : 0,
                                    ),
                                    Text(
                                      tab.$2.$1,
                                      maxLines: 1,
                                      style: style.copyWith(
                                        color: IconTheme.of(context).color,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
