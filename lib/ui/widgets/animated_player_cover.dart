import 'package:flutter/material.dart';

/// Gentle motion inside the existing cover bounds. Pausing keeps its position.
class AnimatedPlayerCover extends StatefulWidget {
  const AnimatedPlayerCover({
    super.key,
    required this.enabled,
    required this.isPlaying,
    required this.child,
    required this.borderRadius,
  });

  final bool enabled;
  final bool isPlaying;
  final Widget child;
  final double borderRadius;

  @override
  State<AnimatedPlayerCover> createState() => _AnimatedPlayerCoverState();
}

class _AnimatedPlayerCoverState extends State<AnimatedPlayerCover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  bool _reduceMotion = false;
  bool _reversing = false;

  @override
  void initState() {
    super.initState();
    _motion.addStatusListener((status) {
      if (status == AnimationStatus.completed) _reversing = true;
      if (status == AnimationStatus.dismissed) _reversing = false;
      if ((status == AnimationStatus.completed ||
              status == AnimationStatus.dismissed) &&
          widget.enabled &&
          widget.isPlaying &&
          !_reduceMotion) {
        _startMotion();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant AnimatedPlayerCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled ||
        oldWidget.isPlaying != widget.isPlaying) {
      _syncMotion();
    }
  }

  void _startMotion() {
    if (_reversing) {
      _motion.reverse();
    } else {
      _motion.forward();
    }
  }

  void _syncMotion() {
    if (!widget.enabled || _reduceMotion) {
      _motion.stop();
      _motion.value = 0;
      _reversing = false;
    } else if (widget.isPlaying) {
      _startMotion();
    } else {
      _motion.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(widget.borderRadius),
    child: AnimatedBuilder(
      animation: _motion,
      child: RepaintBoundary(child: widget.child),
      builder: (context, child) {
        final progress = Curves.easeInOut.transform(_motion.value);
        return Transform.scale(
          key: const ValueKey('dynamic-cover-transform'),
          scale: 1 + .075 * progress,
          alignment: const Alignment(.35, -.25),
          child: child,
        );
      },
    ),
  );
}
