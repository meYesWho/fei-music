import 'dart:math' as math;

import 'package:flutter/material.dart';

class StartupLoadingScreen extends StatefulWidget {
  const StartupLoadingScreen({super.key, this.errorMessage, this.onRetry});

  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  State<StartupLoadingScreen> createState() => _StartupLoadingScreenState();
}

class _StartupLoadingScreenState extends State<StartupLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  bool? _disableMotion;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant StartupLoadingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.errorMessage != widget.errorMessage) _syncMotion();
  }

  void _syncMotion() {
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final preferenceChanged = _disableMotion != disableMotion;
    _disableMotion = disableMotion;
    if (disableMotion || widget.errorMessage != null) {
      _motion.stop();
    } else if (preferenceChanged || !_motion.isAnimating) {
      _motion.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF172629);
    const mutedInk = Color(0xFF53666A);
    const accent = Color(0xFF15867E);
    final errorMessage = widget.errorMessage;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F7F5),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - 48),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFF172F31),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: Color(0xFFB7F1D7),
                        size: 42,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      '慧声飞扬',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(color: ink, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    if (errorMessage == null) ...[
                      Text(
                        '正在准备播放体验',
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: mutedInk),
                      ),
                      const SizedBox(height: 22),
                      _buildAudioMark(accent),
                    ] else ...[
                      Text(
                        errorMessage,
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: mutedInk),
                      ),
                      if (widget.onRetry != null) ...[
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: widget.onRetry,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('重试'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAudioMark(Color color) {
    if (_disableMotion == true) {
      return _bars(color, const [10, 18, 26, 18, 10], 'startup-static-mark');
    }

    return AnimatedBuilder(
      key: const ValueKey('startup-animated-mark'),
      animation: _motion,
      builder: (context, _) {
        final heights = List<double>.generate(5, (index) {
          final wave = math.sin((_motion.value * math.pi * 2) + index * .85);
          return 9 + ((wave + 1) * 9);
        });
        return _bars(color, heights, null);
      },
    );
  }

  Widget _bars(Color color, List<double> heights, String? key) {
    return SizedBox(
      key: key == null ? null : ValueKey(key),
      height: 30,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final height in heights)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Container(
                width: 4,
                height: height,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
