import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';
import '../../services/app_haptics.dart';
import '../design_tokens.dart';
import 'song_artwork.dart';
import 'liquid_glass_ui.dart';
import 'toast.dart';

/// 宽屏播放队列：独立滚动的右侧面板，保留背景播放器的空间感。
Future<void> showPlaybackQueuePanel({
  required BuildContext context,
  required PlayerController player,
  required VoidCallback onOpenSearch,
  bool showClearAction = false,
}) async {
  final theme = Theme.of(context);
  final themes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: true).context,
  );
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final openSearch = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: theme.colorScheme.scrim.withValues(alpha: .48),
    transitionDuration: reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 240),
    pageBuilder: (context, animation, secondaryAnimation) => themes.wrap(
      _PlaybackQueuePanel(player: player, showClearAction: showClearAction),
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(.12, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
  if (openSearch == true && context.mounted) onOpenSearch();
}

class _PlaybackQueuePanel extends StatefulWidget {
  const _PlaybackQueuePanel({
    required this.player,
    required this.showClearAction,
  });

  final PlayerController player;
  final bool showClearAction;

  @override
  State<_PlaybackQueuePanel> createState() => _PlaybackQueuePanelState();
}

class _PlaybackQueuePanelState extends State<_PlaybackQueuePanel> {
  final _scrollController = ScrollController();
  double _rowExtent = 80;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final index = widget.player.currentIndex;
      if (index <= 0) return;
      final target = (index * _rowExtent).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.jumpTo(target);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final titleStyle = theme.textTheme.titleSmall?.copyWith(
      fontSize: 16,
      height: 1.25,
      fontWeight: FontWeight.w700,
    );
    final artistStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      height: 1.3,
      color: colors.onSurfaceVariant,
    );
    final scaler = MediaQuery.textScalerOf(context);
    _rowExtent = math.max(
      80,
      scaler.scale(16) * 1.25 + scaler.scale(14) * 1.3 + 28,
    );

    return SafeArea(
      minimum: const EdgeInsets.all(AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final panelWidth = math.min(
            constraints.maxWidth,
            (constraints.maxWidth * .42).clamp(360.0, 520.0),
          );
          return Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: panelWidth,
              height: constraints.maxHeight,
              child: LiquidGlassListSurface(
                child: AnimatedBuilder(
                  animation: widget.player,
                  builder: (context, _) {
                    final player = widget.player;
                    final queue = player.queue;
                    final activeIndex = player.currentIndex;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '播放队列',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      '${queue.length} 首歌曲${player.isPersonalFmActive ? ' · 私人 FM' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.showClearAction)
                                IconButton(
                                  tooltip: '清空队列，保留当前歌曲',
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  onPressed:
                                      queue.length > 1 &&
                                          player.currentSong != null
                                      ? () {
                                          AppHaptics.lightImpact();
                                          final song = player.currentSong!;
                                          Navigator.of(context).pop();
                                          unawaited(
                                            player.playSong(
                                              song,
                                              queue: [song],
                                              preservePersonalFmSession:
                                                  player.isPersonalFmActive,
                                            ),
                                          );
                                          Toast.success('已清空播放队列');
                                        }
                                      : null,
                                  icon: const Icon(
                                    Icons.playlist_remove_rounded,
                                  ),
                                ),
                              IconButton(
                                tooltip: '关闭播放队列',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                onPressed: () {
                                  AppHaptics.lightImpact();
                                  Navigator.of(context).pop();
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Material(
                            color: colors.surfaceContainerHighest.withValues(
                              alpha: .48,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: colors.outlineVariant.withValues(
                                  alpha: .7,
                                ),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: const ValueKey('playback-queue-search'),
                              onTap: () {
                                AppHaptics.lightImpact();
                                Navigator.of(context).pop(true);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.search_rounded),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        '搜索全曲库',
                                        style: theme.textTheme.bodyLarge,
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right_rounded),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Divider(height: 1, color: colors.outlineVariant),
                        Expanded(
                          child: queue.isEmpty
                              ? Center(
                                  child: Text('播放队列为空', style: artistStyle),
                                )
                              : Scrollbar(
                                  controller: _scrollController,
                                  thumbVisibility: true,
                                  child: ListView.builder(
                                    controller: _scrollController,
                                    padding: const EdgeInsets.all(
                                      AppSpacing.md,
                                    ),
                                    itemExtent: _rowExtent,
                                    itemCount: queue.length,
                                    itemBuilder: (context, index) {
                                      final song = queue[index];
                                      final active = activeIndex == index;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: AppSpacing.xs,
                                        ),
                                        child: Semantics(
                                          selected: active,
                                          child: Material(
                                            color: active
                                                ? colors.primaryContainer
                                                      .withValues(alpha: .98)
                                                : Colors.transparent,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadius.lg,
                                                  ),
                                              side: active
                                                  ? BorderSide(
                                                      color: colors.primary
                                                          .withValues(
                                                            alpha: .72,
                                                          ),
                                                      width: 1.5,
                                                    )
                                                  : BorderSide.none,
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: InkWell(
                                              onTap: () {
                                                AppHaptics.selectionClick();
                                                Navigator.of(context).pop();
                                                unawaited(
                                                  player.playSong(
                                                    song,
                                                    queue: queue,
                                                    preservePersonalFmSession:
                                                        player
                                                            .isPersonalFmActive,
                                                  ),
                                                );
                                              },
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: AppSpacing.md,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    SongArtwork(
                                                      song: song,
                                                      size: 48,
                                                      borderRadius:
                                                          AppRadius.md,
                                                    ),
                                                    const SizedBox(
                                                      width: AppSpacing.md,
                                                    ),
                                                    Expanded(
                                                      child: Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            song.title,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: titleStyle
                                                                ?.copyWith(
                                                                  color: colors
                                                                      .onSurface,
                                                                ),
                                                          ),
                                                          const SizedBox(
                                                            height:
                                                                AppSpacing.xs,
                                                          ),
                                                          Text(
                                                            song.artist,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: artistStyle,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    if (active) ...[
                                                      const SizedBox(
                                                        width: AppSpacing.sm,
                                                      ),
                                                      Icon(
                                                        player.isPlaying
                                                            ? Icons
                                                                  .equalizer_rounded
                                                            : Icons
                                                                  .pause_rounded,
                                                        color: colors.primary,
                                                        semanticLabel: '当前播放',
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        '正在播放',
                                                        style: theme
                                                            .textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                              color: colors
                                                                  .primary,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
