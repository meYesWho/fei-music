import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';
import '../../models/music_models.dart';
import '../../services/app_haptics.dart';
import '../adaptive_layout.dart';
import '../design_tokens.dart';
import 'song_artwork.dart';
import 'liquid_glass_ui.dart';
import 'toast.dart';

/// 窄屏从底部打开，宽屏从右侧打开，两个入口共用列表及编辑操作。
Future<void> showPlaybackQueuePanel({
  required BuildContext context,
  required PlayerController player,
}) async {
  final size = MediaQuery.sizeOf(context);
  final compact = AdaptiveLayout.isWatchSize(size) && size.longestSide < 600;
  final wide = !compact && (size.width >= 600 || size.width > size.height);
  if (!wide) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FractionallySizedBox(
        heightFactor: compact ? .98 : .79,
        child: _PlaybackQueueSurface(
          child: SafeArea(
            top: false,
            child: _PlaybackQueue(player: player, bottomSheet: true),
          ),
        ),
      ),
    );
    return;
  }
  final theme = Theme.of(context);
  final themes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: true).context,
  );
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: theme.colorScheme.scrim.withValues(alpha: .48),
    transitionDuration: reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 190),
    pageBuilder: (context, animation, secondaryAnimation) => themes.wrap(
      SafeArea(
        minimum: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: math.min(
                constraints.maxWidth,
                (constraints.maxWidth * .43).clamp(380.0, 540.0),
              ),
              height: constraints.maxHeight,
              child: _PlaybackQueueSurface(
                child: _PlaybackQueue(player: player),
              ),
            ),
          ),
        ),
      ),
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
}

class _PlaybackQueueSurface extends StatelessWidget {
  const _PlaybackQueueSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final enabled = !MediaQuery.highContrastOf(context);
    final borderRadius = AppRadius.xxl;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        enabled: enabled,
        filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: LiquidGlassCard(
          borderRadius: borderRadius,
          padding: EdgeInsets.zero,
          enableTouchFlex: false,
          backgroundColor: enabled
              ? colors.surface.withValues(alpha: isDark ? .90 : .94)
              : colors.surface,
          borderColor: enabled
              ? Colors.white.withValues(alpha: isDark ? .16 : .48)
              : colors.outlineVariant.withValues(alpha: .45),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(borderRadius),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      ),
    );
  }
}

enum _ListAction { select, selectOthers, deleteSelected, clear }

class _PlaybackQueue extends StatefulWidget {
  const _PlaybackQueue({required this.player, this.bottomSheet = false});

  final PlayerController player;
  final bool bottomSheet;

  @override
  State<_PlaybackQueue> createState() => _PlaybackQueueState();
}

class _PlaybackQueueState extends State<_PlaybackQueue> {
  final _scrollController = ScrollController();
  final _selected = <int>{};
  List<Song>? _selectionQueue;
  List<Song>? _dragQueue;
  bool _busy = false;
  double _rowHeight = 72;

  PlayerController get _player => widget.player;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final index = _player.currentIndex;
      if (index <= 0) return;
      _scrollController.jumpTo(
        (index * _rowHeight).clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        ),
      );
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _edit(List<Song> queue, List<Song> updatedQueue) async {
    if (_busy || !identical(queue, _player.queue)) return;
    setState(() => _busy = true);
    List<Song>? appliedQueue;
    try {
      final pending = _player.updateQueue(updatedQueue);
      appliedQueue = _player.queue;
      await pending;
    } catch (_) {
      if (mounted) {
        Toast.show(
          identical(appliedQueue, queue) || appliedQueue == null
              ? '播放列表更新失败'
              : '播放列表已更新，系统媒体信息同步失败',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          if (appliedQueue != null && !identical(appliedQueue, queue)) {
            _selectionQueue = null;
            _selected.clear();
          }
          _busy = false;
        });
      }
    }
  }

  void _move(List<Song> queue, int from, int to) {
    if (from == to || to < 0 || to >= queue.length) return;
    final reordered = List<Song>.of(queue);
    reordered.insert(to, reordered.removeAt(from));
    unawaited(_edit(queue, reordered));
  }

  void _remove(List<Song> queue, Set<int> indices) {
    final current = _player.currentIndex;
    final next = [
      for (var i = 0; i < queue.length; i++)
        if (i == current || !indices.contains(i)) queue[i],
    ];
    if (next.length == queue.length) return;
    unawaited(_edit(queue, next));
  }

  void _listAction(List<Song> queue, _ListAction action) {
    if (_busy || !identical(queue, _player.queue)) return;
    switch (action) {
      case _ListAction.select:
      case _ListAction.selectOthers:
        final current = _player.currentIndex;
        setState(() {
          _selectionQueue = queue;
          _selected.clear();
          if (action == _ListAction.selectOthers) {
            for (var i = 0; i < queue.length; i++) {
              if (i != current) _selected.add(i);
            }
          }
        });
      case _ListAction.deleteSelected:
        if (identical(_selectionQueue, queue)) _remove(queue, _selected);
      case _ListAction.clear:
        final current = _player.currentSong;
        unawaited(_edit(queue, [?current]));
    }
  }

  Widget _header(
    BuildContext context,
    List<Song> queue,
    int current,
    bool selecting,
    int selectionCount,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final removable = queue.length - (current >= 0 ? 1 : 0);
    final compact = MediaQuery.sizeOf(context).width < 300;

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 12 : 20, 4, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '播放列表',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  selecting
                      ? '已选 $selectionCount 首'
                      : '${queue.length} 首歌曲${_player.isPersonalFmActive ? ' · 私人 FM' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<_ListAction>(
            tooltip: '列表操作',
            enabled: !_busy && removable > 0,
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (action) => _listAction(queue, action),
            itemBuilder: (context) => [
              if (!selecting)
                PopupMenuItem(
                  value: _ListAction.select,
                  enabled: removable > 0,
                  child: const Text('多选歌曲'),
                ),
              if (selecting) ...[
                const PopupMenuItem(
                  value: _ListAction.selectOthers,
                  child: Text('选择其余歌曲'),
                ),
                PopupMenuItem(
                  value: _ListAction.deleteSelected,
                  enabled: selectionCount > 0,
                  child: Text('删除选中歌曲', style: TextStyle(color: colors.error)),
                ),
              ] else
                PopupMenuItem(
                  value: _ListAction.clear,
                  child: Text(
                    _player.currentSong == null ? '清空列表' : '清空其他歌曲',
                    style: TextStyle(color: colors.error),
                  ),
                ),
            ],
          ),
          IconButton(
            tooltip: selecting ? '结束多选' : '关闭播放列表',
            icon: Icon(selecting ? Icons.check_rounded : Icons.close_rounded),
            onPressed: () {
              if (selecting) {
                setState(() {
                  _selectionQueue = null;
                  _selected.clear();
                });
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    List<Song> queue,
    int index,
    bool active,
    bool selecting,
  ) {
    final song = queue[index];
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 300;
    final selected = selecting && !active && _selected.contains(index);
    final status = _player.isPlaying ? '正在播放' : '已暂停';

    void toggleSelected() {
      if (active || _busy || !identical(queue, _player.queue)) return;
      setState(() {
        if (!_selected.remove(index)) _selected.add(index);
      });
    }

    return Padding(
      key: ValueKey((queue, index)),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Semantics(
        selected: active || selected,
        child: Material(
          color: active
              ? colors.primary.withValues(alpha: .08)
              : selected
              ? colors.secondary.withValues(alpha: .08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (selecting)
                Checkbox(
                  value: selected,
                  onChanged: active || _busy ? null : (_) => toggleSelected(),
                ),
              Expanded(
                child: InkWell(
                  onTap: _busy
                      ? null
                      : selecting
                      ? (active ? null : toggleSelected)
                      : () {
                          if (!identical(queue, _player.queue)) return;
                          AppHaptics.selectionClick();
                          Navigator.of(context).pop();
                          unawaited(
                            _player.playSong(
                              song,
                              queue: queue,
                              preservePersonalFmSession:
                                  _player.isPersonalFmActive,
                            ),
                          );
                        },
                  child: Padding(
                    padding: EdgeInsets.only(left: selecting ? 2 : 8, right: 2),
                    child: Row(
                      children: [
                        if (!selecting) ...[
                          AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 140),
                            width: 3,
                            height: active ? 28 : 0,
                            decoration: BoxDecoration(
                              color: active
                                  ? colors.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (!compact || !selecting) ...[
                          SongArtwork(
                            song: song,
                            size: compact ? 34 : 46,
                            borderRadius: 10,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: active ? colors.onSurface : null,
                                ),
                              ),
                              Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (active)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              _player.isPlaying
                                  ? Icons.equalizer_rounded
                                  : Icons.pause_rounded,
                              semanticLabel: status,
                              color: colors.primary,
                              size: 16,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!selecting && queue.length > 1) ...[
                ReorderableDelayedDragStartListener(
                  index: index,
                  enabled: !_busy,
                  child: Semantics(
                    label: '长按拖动调整顺序',
                    child: SizedBox(
                      width: 44,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: colors.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
                if (active)
                  const SizedBox(width: 44)
                else
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        padding: EdgeInsets.zero,
                        tooltip: '移出列表：${song.title}',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                        ),
                        color: colors.error,
                        onPressed: _busy ? null : () => _remove(queue, {index}),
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

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    _rowHeight = math.max(
      72,
      scaler.scale(14) * 1.4 + scaler.scale(12) * 1.4 + 24,
    );
    return AnimatedBuilder(
      animation: _player,
      builder: (context, _) {
        final queue = _player.queue;
        final current = _player.currentIndex;
        final selecting = identical(queue, _selectionQueue);
        final selectedCount =
            _selected.length - (_selected.contains(current) ? 1 : 0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.bottomSheet)
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  margin: const EdgeInsets.only(top: 8, bottom: 4),
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            _header(context, queue, current, selecting, selectedCount),
            Divider(height: 1, color: colors.outlineVariant),
            Expanded(
              child: queue.isEmpty
                  ? Center(
                      child: Text(
                        '播放列表为空',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    )
                  : ReorderableListView.builder(
                      scrollController: _scrollController,
                      buildDefaultDragHandles: false,
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                      itemCount: queue.length,
                      itemExtent: _rowHeight,
                      onReorderStart: (_) => _dragQueue = queue,
                      onReorderItem: (from, to) {
                        if (identical(_dragQueue, queue)) {
                          _move(queue, from, to);
                        }
                        _dragQueue = null;
                      },
                      itemBuilder: (context, index) => _row(
                        context,
                        queue,
                        index,
                        index == current,
                        selecting,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
