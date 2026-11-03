import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../services/app_haptics.dart';

/// Restricts vertical track gestures to artwork or transport buttons, leaving
/// lyric scrolling, horizontal paging and the separate seek bar independent.
class TrackSwipeRegion extends StatefulWidget {
  const TrackSwipeRegion({
    super.key,
    required this.onNext,
    required this.onPrevious,
    required this.child,
    this.enabled = true,
  });

  final Future<void> Function() onNext;
  final Future<void> Function() onPrevious;
  final Widget child;
  final bool enabled;

  @override
  State<TrackSwipeRegion> createState() => _TrackSwipeRegionState();
}

class _TrackSwipeRegionState extends State<TrackSwipeRegion> {
  double _distance = 0;
  bool _dragging = false;
  bool _switching = false;
  bool _cancelled = false;

  void _reset() {
    setState(() {
      _distance = 0;
      _dragging = false;
    });
  }

  Future<void> _finish(DragEndDetails details) async {
    final distance = _distance;
    final velocity = details.primaryVelocity ?? 0;
    final farEnough = distance.abs() >= 48;
    final flick =
        distance.abs() >= 18 &&
        velocity.abs() >= 500 &&
        distance.sign == velocity.sign;
    _reset();
    if (_cancelled || _switching || !widget.enabled || (!farEnough && !flick)) {
      return;
    }

    _switching = true;
    try {
      AppHaptics.lightImpact();
      await (distance < 0 ? widget.onNext() : widget.onPrevious());
    } finally {
      _switching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) {
        _cancelled = false;
      },
      onPointerCancel: (_) {
        _cancelled = true;
        _reset();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: (_) {
          if (_switching) return;
          setState(() {
            _dragging = true;
            _distance = 0;
          });
        },
        onVerticalDragUpdate: (details) {
          if (_switching) return;
          setState(() {
            _distance += details.primaryDelta ?? 0;
          });
        },
        onVerticalDragEnd: (details) {
          unawaited(_finish(details));
        },
        onVerticalDragCancel: _reset,
        child: TweenAnimationBuilder<double>(
          tween: Tween(
            end: reduceMotion ? 0 : (_distance * .22).clamp(-28.0, 28.0),
          ),
          duration: _dragging || reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          builder: (context, offset, child) =>
              Transform.translate(offset: Offset(0, offset), child: child),
          child: widget.child,
        ),
      ),
    );
  }
}
