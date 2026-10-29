import 'package:flutter/material.dart';

/// Creates tabs on first visit, retains their state, and pauses hidden tickers.
/// Each visited tab has a separate repaint boundary for its local animations.
class LazyIndexedStack extends StatefulWidget {
  const LazyIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<LazyIndexedStack> {
  final _built = <int>{};

  @override
  void initState() {
    super.initState();
    _built.add(widget.index);
  }

  @override
  void didUpdateWidget(covariant LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _built.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _built.contains(i)
              ? TickerMode(
                  enabled: i == widget.index,
                  child: RepaintBoundary(child: widget.children[i]),
                )
              : const SizedBox.shrink(),
      ],
    );
  }
}
