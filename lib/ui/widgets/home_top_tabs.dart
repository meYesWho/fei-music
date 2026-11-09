import 'package:flutter/material.dart';
import '../../services/app_haptics.dart';

class HomeTopTabs extends StatelessWidget {
  const HomeTopTabs({required this.index, required this.onChanged, super.key});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const tabs = <(String, IconData)>[
      ('推荐', Icons.auto_awesome_rounded),
      ('排行榜', Icons.leaderboard_rounded),
      ('电台', Icons.radio_rounded),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(0.0, 320.0).toDouble();
        final fontSize = MediaQuery.textScalerOf(context).scale(14);
        final stacked = (width - 24) / tabs.length < fontSize * 3 + 32;
        final visualHeight =
            (stacked ? 18 + 4 + fontSize * 1.25 + 8 : fontSize * 1.25 + 12)
                .clamp(36.0, double.infinity)
                .toDouble();
        return SizedBox(
          width: width,
          height: visualHeight + 12,
          child: Row(
            children: [
              for (final tab in tabs.indexed)
                Expanded(
                  child: Semantics(
                    selected: index == tab.$1,
                    button: true,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        splashFactory: NoSplash.splashFactory,
                        highlightColor: scheme.primary.withValues(alpha: .045),
                        hoverColor: scheme.primary.withValues(alpha: .035),
                        focusColor: scheme.primary.withValues(alpha: .10),
                        onTap: () {
                          AppHaptics.selectionClick();
                          onChanged(tab.$1);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 3,
                          ),
                          child: AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            height: visualHeight,
                            decoration: BoxDecoration(
                              color: index == tab.$1
                                  ? Color.alphaBlend(
                                      scheme.primary.withValues(
                                        alpha: dark ? .18 : .085,
                                      ),
                                      scheme.surface.withValues(alpha: .80),
                                    )
                                  : scheme.surface.withValues(alpha: .35),
                              border: Border.all(
                                color: index == tab.$1
                                    ? scheme.primary.withValues(alpha: .14)
                                    : scheme.outlineVariant.withValues(
                                        alpha: .20,
                                      ),
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: IconTheme(
                              data: IconThemeData(
                                size: 18,
                                color: index == tab.$1
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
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
                                      width: stacked ? 0 : 6,
                                      height: stacked ? 4 : 0,
                                    ),
                                    Text(
                                      tab.$2.$1,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.25,
                                        fontWeight: index == tab.$1
                                            ? FontWeight.w700
                                            : FontWeight.w500,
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
          ),
        );
      },
    );
  }
}
