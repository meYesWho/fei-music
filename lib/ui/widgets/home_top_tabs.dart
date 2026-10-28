import 'package:flutter/material.dart';

class HomeTopTabs extends StatelessWidget {
  const HomeTopTabs({required this.index, required this.onChanged, super.key});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const tabs = <(String, IconData)>[
      ('推荐', Icons.auto_awesome_rounded),
      ('电台', Icons.radio_rounded),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(0.0, 224.0).toDouble();
        final scaledFontSize = MediaQuery.textScalerOf(context).scale(16);
        final stackLabel = (width - 16) / 2 < scaledFontSize * 2 + 38;
        final contentHeight = stackLabel
            ? 20 + 4 + scaledFontSize * 1.25 + 8
            : scaledFontSize * 1.25 + 16;
        final height = contentHeight.clamp(52.0, double.infinity).toDouble();

        return SizedBox(
          width: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: .42),
              ),
              boxShadow: [
                BoxShadow(
                  color: scheme.shadow.withValues(alpha: .05),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: SizedBox(
                height: height,
                child: Row(
                  children: [
                    for (final tab in tabs.indexed)
                      Expanded(
                        child: Semantics(
                          selected: index == tab.$1,
                          button: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => onChanged(tab.$1),
                                child: AnimatedContainer(
                                  height: double.infinity,
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                                  curve: Curves.easeOutCubic,
                                  decoration: BoxDecoration(
                                    gradient: index == tab.$1
                                        ? LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              Color.lerp(
                                                scheme.primary,
                                                scheme.surface,
                                                .08,
                                              )!,
                                              scheme.primary,
                                            ],
                                          )
                                        : null,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: index == tab.$1
                                          ? scheme.onPrimary.withValues(
                                              alpha: .16,
                                            )
                                          : Colors.transparent,
                                    ),
                                    boxShadow: index == tab.$1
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
                                  ),
                                  child: Flex(
                                    direction: stackLabel
                                        ? Axis.vertical
                                        : Axis.horizontal,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      ExcludeSemantics(
                                        child: Icon(
                                          tab.$2.$2,
                                          size: 20,
                                          color: index == tab.$1
                                              ? scheme.onPrimary
                                              : scheme.primary,
                                        ),
                                      ),
                                      SizedBox(
                                        width: stackLabel ? 0 : 8,
                                        height: stackLabel ? 4 : 0,
                                      ),
                                      Text(
                                        tab.$2.$1,
                                        style: TextStyle(
                                          fontSize: 16,
                                          height: 1.25,
                                          fontWeight: FontWeight.w800,
                                          color: index == tab.$1
                                              ? scheme.onPrimary
                                              : scheme.onSurfaceVariant,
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
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
