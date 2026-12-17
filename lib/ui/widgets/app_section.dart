import 'package:flutter/material.dart';

/// Raised surface for a homepage content section.
class HomeSectionSurface extends StatelessWidget {
  const HomeSectionSurface({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.symmetric(horizontal: 12),
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: isDark ? .48 : .72),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? .30 : .09),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
          if (!isDark)
            BoxShadow(
              color: Colors.white.withValues(alpha: .78),
              blurRadius: 1,
              offset: const Offset(0, 1),
            ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 统一的分区标题（标题 + 可选尾部操作）。
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.action,
    this.titleStyle,
  });

  final String title;
  final Widget? action;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: Theme.of(context).colorScheme.onSurface,
                )
                .merge(titleStyle),
          ),
        ),
        ?action,
      ],
    );
  }
}

/// 通用横向卡片列表（标题 + 横向滚动）。
class AppHorizontalRail<T> extends StatelessWidget {
  const AppHorizontalRail({
    super.key,
    required this.title,
    required this.items,
    required this.height,
    required this.itemBuilder,
    this.itemWidth,
    this.titleStyle,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
    this.separatorWidth = 12,
    this.action,
    this.topPadding = 20,
    this.headerPadding,
    this.headerSpacing = 12,
    this.elevatedSurface = false,
  });

  final String title;
  final List<T> items;
  final double height;
  final double? itemWidth;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final EdgeInsetsGeometry padding;
  final double separatorWidth;
  final Widget? action;
  final TextStyle? titleStyle;
  final double topPadding;
  final double headerSpacing;
  final EdgeInsetsGeometry? headerPadding;
  final bool elevatedSurface;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: headerPadding ?? padding,
          child: AppSectionHeader(
            title: title,
            action: action,
            titleStyle: titleStyle,
          ),
        ),
        SizedBox(height: headerSpacing),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: padding,
            itemCount: items.length,
            separatorBuilder: (_, _) => SizedBox(width: separatorWidth),
            itemBuilder: (context, index) {
              final item = items[index];
              final child = itemBuilder(context, item);
              final sized = itemWidth == null
                  ? child
                  : SizedBox(width: itemWidth, child: child);
              // 桌面端显示手型光标，增强可点击感知。
              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: sized,
              );
            },
          ),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: elevatedSurface
          ? HomeSectionSurface(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: content,
            )
          : content,
    );
  }
}
