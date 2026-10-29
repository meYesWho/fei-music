import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_tokens.dart';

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
    const ink = Color(0xFF292438);
    const mutedInk = Color(0xFF696176);
    const accent = AppPalette.lavender;
    final errorMessage = widget.errorMessage;

    return Scaffold(
      backgroundColor: const Color(0xFFFAF7FF),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.35),
            radius: 1.15,
            colors: [Color(0xFFEAE1FA), Color(0xFFF7F2FF), Color(0xFFFCFAFF)],
            stops: [0, .52, 1],
          ),
        ),
        child: SafeArea(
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
                        width: 104,
                        height: 104,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .75),
                          borderRadius: BorderRadius.circular(32),
                          border: Border.all(color: Colors.white, width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: .18),
                              blurRadius: 36,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(26),
                          child: Image.asset(
                            'lib/assets/logo.png',
                            fit: BoxFit.contain,
                          ),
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
