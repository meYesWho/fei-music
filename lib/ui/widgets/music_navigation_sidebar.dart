import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../services/app_haptics.dart';
import 'artwork.dart';
import 'liquid_glass_ui.dart';
import 'liquid_navigation_track.dart';

/// Wide-screen navigation owns its player, leaving the content unobstructed.
class MusicNavigationSidebar extends StatelessWidget {
  const MusicNavigationSidebar({
    super.key,
    required this.currentIndex,
    required this.onSelected,
    required this.player,
    required this.onOpenPlayer,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;
  final PlayerController player;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: wide ? 224 : 208,
      child: SafeArea(
        right: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 16),
          child: LiquidGlassCard(
            key: const ValueKey('wide-navigation-sidebar'),
            borderRadius: 28,
            blurSigma: 16,
            enableTouchFlex: false,
            backgroundColor: scheme.surface.withValues(alpha: dark ? .56 : .65),
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 440;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (constraints.maxHeight >= 280)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          4,
                          compact ? 2 : 12,
                          4,
                          compact ? 14 : 30,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                Icons.graphic_eq_rounded,
                                color: scheme.primary,
                                size: 21,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '慧声飞扬',
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: wide ? 17 : 15,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.5,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    SizedBox(
                      height:
                          112 +
                          (MediaQuery.textScalerOf(context).scale(15) - 15)
                                  .clamp(0, 20) *
                              2,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: ColoredBox(
                          color: scheme.primary.withValues(
                            alpha: dark ? .06 : .04,
                          ),
                          child: RotatedBox(
                            quarterTurns: 1,
                            child: LiquidNavigationTrack(
                              selectedIndex: currentIndex,
                              effectsEnabled:
                                  ThemeController.instance.liquidGlassEnabled,
                              centerWidth: 0,
                              onChanged: (index) {
                                AppHaptics.selectionClick();
                                onSelected(index);
                              },
                              child: RotatedBox(
                                quarterTurns: -1,
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: _destination(
                                        context,
                                        0,
                                        Icons.home_outlined,
                                        Icons.home_rounded,
                                        '首页',
                                      ),
                                    ),
                                    Expanded(
                                      child: _destination(
                                        context,
                                        1,
                                        Icons.person_outline_rounded,
                                        Icons.person_rounded,
                                        '我的',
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
                    const Spacer(),
                    if (!compact)
                      Padding(
                        padding: const EdgeInsets.only(left: 6, bottom: 10),
                        child: Text(
                          '正在播放',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    _SidebarPlayer(
                      player: player,
                      onOpenPlayer: onOpenPlayer,
                      compact: compact,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _destination(
    BuildContext context,
    int index,
    IconData icon,
    IconData selectedIcon,
    String label,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final selected = currentIndex == index;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('wide-navigation-$index'),
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            AppHaptics.selectionClick();
            onSelected(index);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  size: 24,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (selected)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarPlayer extends StatelessWidget {
  const _SidebarPlayer({
    required this.player,
    required this.onOpenPlayer,
    required this.compact,
  });
  final PlayerController player;
  final VoidCallback onOpenPlayer;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.currentSong;
        return Container(
          key: const ValueKey('wide-sidebar-player'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: .72),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.primary.withValues(alpha: .1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: song == null ? null : onOpenPlayer,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Artwork(
                        url: song?.coverUrl,
                        size: compact ? 32 : 42,
                        borderRadius: 10,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song?.title ?? '音乐，随时相伴',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              song?.artist ?? '从首页发现好音乐',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ListenableBuilder(
                listenable: player.positionNotifier,
                builder: (context, _) {
                  final duration = player.duration.inMilliseconds;
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      value: duration > 0
                          ? (player.positionNotifier.value.inMilliseconds /
                                    duration)
                                .clamp(0.0, 1.0)
                          : 0,
                      backgroundColor: scheme.primary.withValues(alpha: .08),
                      color: scheme.primary.withValues(alpha: .65),
                    ),
                  );
                },
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: '上一首',
                    visualDensity: VisualDensity.compact,
                    onPressed: song == null ? null : player.previous,
                    icon: const Icon(Icons.skip_previous_rounded, size: 22),
                  ),
                  IconButton.filledTonal(
                    tooltip: player.isPlaying ? '暂停' : '播放',
                    visualDensity: VisualDensity.compact,
                    onPressed: song == null ? null : player.togglePlay,
                    icon: Icon(
                      player.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 24,
                    ),
                  ),
                  IconButton(
                    tooltip: '下一首',
                    visualDensity: VisualDensity.compact,
                    onPressed: song == null ? null : player.next,
                    icon: const Icon(Icons.skip_next_rounded, size: 22),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
