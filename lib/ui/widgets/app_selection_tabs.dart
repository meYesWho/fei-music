import 'package:flutter/material.dart';

/// 首页、听书和搜索共用的紧凑选项导航。
class AppSelectionTabs extends StatelessWidget {
  const AppSelectionTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
    this.icons,
    this.showSelectedShadow = true,
  }) : assert(icons == null || icons.length == labels.length);

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;
  final List<IconData>? icons;
  final bool showSelectedShadow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final idleFill = Color.alphaBlend(
      scheme.primary.withValues(alpha: .07),
      scheme.surface,
    );
    final idleText = Color.lerp(scheme.onSurfaceVariant, scheme.primary, .24)!;
    final visualHeight =
        (MediaQuery.textScalerOf(context).scale(14) * 1.25 + 14).clamp(
          36.0,
          double.infinity,
        );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    const radius = BorderRadius.all(Radius.circular(12));

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: padding,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final tab in labels.indexed) ...[
                if (tab.$1 > 0) const SizedBox(width: 6),
                Semantics(
                  selected: selectedIndex == tab.$1,
                  button: true,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: radius,
                      onTap: () => onChanged(tab.$1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: AnimatedContainer(
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          height: visualHeight,
                          constraints: const BoxConstraints(minWidth: 44),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: selectedIndex == tab.$1
                                ? scheme.primary
                                : idleFill,
                            gradient: selectedIndex == tab.$1
                                ? LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color.alphaBlend(
                                        scheme.onPrimary.withValues(alpha: .12),
                                        scheme.primary,
                                      ),
                                      scheme.primary,
                                    ],
                                  )
                                : null,
                            boxShadow:
                                showSelectedShadow && selectedIndex == tab.$1
                                ? [
                                    BoxShadow(
                                      color: scheme.primary.withValues(
                                        alpha: .16,
                                      ),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                            border: Border.all(
                              color: selectedIndex == tab.$1
                                  ? scheme.onPrimary.withValues(alpha: .2)
                                  : scheme.primary.withValues(alpha: .18),
                            ),
                            borderRadius: radius,
                          ),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (icons != null) ...[
                                  ExcludeSemantics(
                                    child: Icon(
                                      icons![tab.$1],
                                      size: 16,
                                      color: selectedIndex == tab.$1
                                          ? scheme.onPrimary
                                          : idleText,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  tab.$2,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.25,
                                    fontWeight: selectedIndex == tab.$1
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selectedIndex == tab.$1
                                        ? scheme.onPrimary
                                        : idleText,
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
              ],
            ],
          ),
        ),
      ),
    );
  }
}
