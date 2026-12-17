import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../design_tokens.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/download_controller.dart';
import '../../services/app_haptics.dart';
import '../../controllers/player_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/music_models.dart';
import 'artwork.dart';
import 'song_artwork.dart';
import 'liquid_glass_ui.dart';
import 'toast.dart';
import '../../services/mv_service.dart';
import 'mv_playback.dart';

class SongSheetAction {
  const SongSheetAction({
    required this.icon,
    required this.title,
    this.subtitle,
    this.danger = false,
    this.isGrid = false,
    this.trailingBuilder,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool danger;
  final bool isGrid;

  /// An inline control keeps the sheet open when toggled.
  final WidgetBuilder? trailingBuilder;
  final FutureOr<void> Function() onTap;
}

Future<void> showSongActionSheet({
  required BuildContext context,
  required Song song,
  required List<SongSheetAction> actions,
  PlayerController? player,
  int gridColumns = 3,
  bool compactGrid = false,
  bool showSongHeader = true,
}) {
  final isLandscape =
      MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
  // 左侧滑入弹窗是车机专属交互，普通横屏用标准底部弹窗。
  final isCarMode = isLandscape && ThemeController.instance.carModeEnabled;

  // Keep other actions responsive while MV metadata is checked once.
  final video = player?.api.mv
      .forSong(song)
      .then<MusicVideo?>(
        (value) => value,
        onError: (Object _, StackTrace _) => null,
      );
  List<SongSheetAction> withVideo(MusicVideo? mv) => [
    ...actions,
    if (mv != null && player != null)
      SongSheetAction(
        icon: Icons.music_video_rounded,
        title: '播放 MV',
        isGrid: compactGrid,
        onTap: () => playMusicVideo(
          context: context,
          service: player.api.mv,
          video: mv,
          onBeforePlay: player.pause,
          isActive: () => context.mounted,
        ),
      ),
  ];

  if (isCarMode) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.5),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (context, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(left: 24, top: 24, bottom: 24),
            width: 320,
            child: LiquidGlassListSurface(
              borderRadius: AppRadius.lg,
              child: FutureBuilder<MusicVideo?>(
                future: video,
                builder: (context, snapshot) => _buildCarActionDialogContent(
                  context,
                  song,
                  withVideo(snapshot.data),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return SlideTransition(
          position:
              Tween<Offset>(
                begin: const Offset(-1.0, 0.0),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: child,
        );
      },
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => FutureBuilder<MusicVideo?>(
      future: video,
      builder: (sheetContext, snapshot) {
        final availableActions = withVideo(snapshot.data);
        final gridActions = availableActions.where((a) => a.isGrid).toList();
        final listActions = availableActions.where((a) => !a.isGrid).toList();
        final colorScheme = Theme.of(sheetContext).colorScheme;
        final isDark = colorScheme.brightness == Brightness.dark;
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: _SongActionSheetSurface(
            song: song,
            child: SafeArea(
              child: SingleChildScrollView(
                padding: compactGrid
                    ? const EdgeInsets.fromLTRB(12, 4, 12, 14)
                    : const EdgeInsets.fromLTRB(20, 4, 20, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 28,
                      child: Center(
                        child: Container(
                          width: 34,
                          height: 4,
                          decoration: BoxDecoration(
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: .34,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                    if (showSongHeader)
                      Row(
                        children: [
                          SongArtwork(song: song, size: 56, borderRadius: 12),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  song.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(sheetContext)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  song.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(sheetContext)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    if (gridActions.isNotEmpty || listActions.isNotEmpty) ...[
                      SizedBox(height: showSongHeader ? 18 : 4),
                      if (gridActions.isNotEmpty) ...[
                        _ActionSectionLabel(title: '快捷操作'),
                        SizedBox(height: compactGrid ? 10 : 6),
                        _ActionGroupSurface(
                          plain: compactGrid,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (
                                var row = 0;
                                row * gridColumns < gridActions.length;
                                row++
                              ) ...[
                                if (row > 0 && !compactGrid)
                                  Divider(
                                    height: 1,
                                    indent: 12,
                                    endIndent: 12,
                                    color: colorScheme.outlineVariant
                                        .withValues(alpha: isDark ? .35 : .5),
                                  ),
                                Row(
                                  children: [
                                    for (var col = 0; col < gridColumns; col++)
                                      Expanded(
                                        child:
                                            row * gridColumns + col <
                                                gridActions.length
                                            ? _GridItem(
                                                action:
                                                    gridActions[row *
                                                            gridColumns +
                                                        col],
                                                compact: compactGrid,
                                              )
                                            : SizedBox(
                                                height: compactGrid ? 94 : 80,
                                              ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (listActions.isNotEmpty) ...[
                        if (gridActions.isNotEmpty) const SizedBox(height: 16),
                        _ActionSectionLabel(title: '更多操作'),
                        const SizedBox(height: 6),
                        _ActionGroupSurface(
                          child: Column(
                            children: [
                              for (
                                var index = 0;
                                index < listActions.length;
                                index++
                              ) ...[
                                if (index > 0)
                                  Divider(
                                    height: 1,
                                    indent: 52,
                                    color: colorScheme.outlineVariant
                                        .withValues(alpha: isDark ? .35 : .5),
                                  ),
                                _SongActionTile(action: listActions[index]),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _SongActionSheetSurface extends StatelessWidget {
  const _SongActionSheetSurface({required this.song, required this.child});

  final Song song;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: colors.brightness == Brightness.dark ? .28 : .12,
            ),
            blurRadius: 28,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                child: Opacity(
                  opacity: .56,
                  child: SongArtwork(
                    song: song,
                    size: double.infinity,
                    borderRadius: 0,
                  ),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: .56),
                border: Border.all(
                  color: Colors.white.withValues(
                    alpha: colors.brightness == Brightness.dark ? .16 : .72,
                  ),
                  width: 1,
                ),
              ),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

class _GridItem extends StatelessWidget {
  const _GridItem({required this.action, this.compact = false});

  final SongSheetAction action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = action.danger ? colorScheme.error : colorScheme.onSurface;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        if (action.trailingBuilder != null) {
          action.onTap();
          return;
        }
        Navigator.of(context).pop();
        Future<void>.delayed(
          const Duration(milliseconds: 120),
          () => action.onTap(),
        );
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 94 : 82),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 3 : 4,
            vertical: 8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: compact ? 52 : 44,
                height: compact ? 52 : 44,
                decoration: BoxDecoration(
                  color: action.danger
                      ? colorScheme.errorContainer.withValues(alpha: .62)
                      : colorScheme.surfaceContainerHighest.withValues(
                          alpha: .84,
                        ),
                  borderRadius: BorderRadius.circular(compact ? 17 : 14),
                  border: compact
                      ? null
                      : Border.all(
                          color: action.danger
                              ? colorScheme.error.withValues(alpha: .2)
                              : colorScheme.outlineVariant.withValues(
                                  alpha: .58,
                                ),
                        ),
                ),
                child: Icon(action.icon, color: color, size: compact ? 27 : 21),
              ),
              SizedBox(height: compact ? 7 : 5),
              Text(
                action.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: compact ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              if (action.subtitle != null)
                Text(
                  action.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: compact ? 10 : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionSectionLabel extends StatelessWidget {
  const _ActionSectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _ActionGroupSurface extends StatelessWidget {
  const _ActionGroupSurface({required this.child, this.plain = false});

  final Widget child;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (plain) {
      return Material(color: Colors.transparent, child: child);
    }
    return Material(
      color: colors.surfaceContainerLow.withValues(alpha: .76),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: .42),
          ),
        ),
        child: child,
      ),
    );
  }
}

class _SongActionTile extends StatelessWidget {
  const _SongActionTile({required this.action});

  final SongSheetAction action;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = action.danger ? colorScheme.error : colorScheme.onSurface;
    return ListTile(
      dense: true,
      minVerticalPadding: 8,
      visualDensity: const VisualDensity(vertical: -1),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: Icon(action.icon, color: color),
      title: Text(action.title, style: TextStyle(color: color)),
      subtitle: action.subtitle == null ? null : Text(action.subtitle!),
      trailing:
          action.trailingBuilder?.call(context) ??
          Icon(
            Icons.chevron_right_rounded,
            color: colorScheme.onSurfaceVariant.withValues(alpha: .7),
          ),
      onTap: () {
        if (action.trailingBuilder != null) {
          action.onTap();
          return;
        }
        Navigator.of(context).pop();
        Future<void>.delayed(
          const Duration(milliseconds: 120),
          () => action.onTap(),
        );
      },
    );
  }
}

final Map<AuthController, Set<String>> _pendingLikes = {};

Future<void> toggleSongLikeWithFeedback({
  required AuthController auth,
  required Song song,
}) async {
  if (song.source != SongSource.kugou) {
    Toast.info('当前音源暂不支持收藏');
    return;
  }
  if (!auth.isLoggedIn) {
    Toast.info('请先登录后收藏歌曲');
    return;
  }
  if (auth.likedPlaylist == null) {
    Toast.info('收藏歌单尚未准备好，请稍后重试');
    return;
  }
  final pending = _pendingLikes.putIfAbsent(auth, () => <String>{});
  if (!pending.add(song.hash)) return;
  AppHaptics.lightImpact();
  final wasLiked = auth.isLiked(song);
  try {
    await auth.toggleLike(song);
    if (auth.isLiked(song) == wasLiked) {
      Toast.error('收藏状态未更新，请重试');
      return;
    }
    Toast.success(wasLiked ? '已取消收藏' : '已收藏');
  } catch (_) {
    Toast.error(wasLiked ? '取消收藏失败，请重试' : '收藏失败，请重试');
  } finally {
    pending.remove(song.hash);
    if (pending.isEmpty) _pendingLikes.remove(auth);
  }
}

Future<void> downloadSongWithFeedback({
  required DownloadController? downloads,
  required Song song,
  required AudioQuality quality,
}) async {
  AppHaptics.lightImpact();
  if (song.source == SongSource.local ||
      downloads?.isDownloaded(song) == true) {
    Toast.info('歌曲已保存在本地');
    return;
  }
  if (downloads == null) {
    Toast.info('下载服务正在准备，请稍后重试');
    return;
  }
  if (downloads.entryFor(song)?.status == DownloadStatus.downloading) {
    Toast.info('歌曲正在下载中');
    return;
  }
  if (song.source != SongSource.kugou) {
    Toast.info('当前音源暂不支持下载');
    return;
  }
  var canceled = false;
  void trackCancellation() {
    if (downloads.entryFor(song) == null) canceled = true;
  }

  downloads.addListener(trackCancellation);
  try {
    // download registers the entry synchronously before resolving the URL.
    final operation = downloads.download(song, quality);
    if (downloads.entryFor(song)?.status == DownloadStatus.downloading) {
      Toast.info('已加入下载队列');
    }
    await operation;
    if (canceled) return;
    final result = downloads.entryFor(song);
    if (result?.status == DownloadStatus.downloaded) {
      Toast.success('下载完成：${song.title}');
    } else if (result?.status == DownloadStatus.failed) {
      Toast.error('下载失败，请重试：${song.title}');
    }
  } catch (_) {
    if (!canceled) Toast.error('下载失败，请重试：${song.title}');
  } finally {
    downloads.removeListener(trackCancellation);
  }
}

Future<void> showAddToPlaylistSheet({
  required BuildContext context,
  required AuthController auth,
  required Song song,
}) async {
  if (!context.mounted) return;
  AppHaptics.lightImpact();
  if (!auth.isLoggedIn) {
    Toast.info('请先登录后添加到歌单');
    return;
  }
  if (song.source != SongSource.kugou) {
    Toast.info('当前音源暂不支持添加到歌单');
    return;
  }
  final playlists = auth.createdPlaylists
      .where((playlist) => playlist.listId?.isNotEmpty == true)
      .toList();
  final picked = await showModalBottomSheet<PlaylistSummary>(
    context: context,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final colorScheme = Theme.of(sheetContext).colorScheme;
      return LiquidGlassListSurface(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(
                  height: 32,
                  child: Center(child: Icon(Icons.drag_handle_rounded)),
                ),
                Text(
                  '添加到歌单',
                  style: Theme.of(
                    sheetContext,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                if (playlists.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      '还没有可添加的歌单',
                      style: Theme.of(sheetContext).textTheme.bodyMedium
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  )
                else
                  Flexible(
                    child: Material(
                      color: Colors.transparent,
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: playlists.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 4),
                        itemBuilder: (context, index) {
                          final playlist = playlists[index];
                          return ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                            leading: Artwork(
                              url: playlist.coverUrl,
                              size: 46,
                              borderRadius: 9,
                            ),
                            title: Text(
                              playlist.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text('${playlist.songCount ?? 0} 首歌'),
                            onTap: () {
                              AppHaptics.lightImpact();
                              Navigator.of(context).pop(playlist);
                            },
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  if (picked == null || !context.mounted) return;

  try {
    await auth.addSongToPlaylist(picked, song);
    if (auth.errorMessage != null) {
      throw Exception(auth.errorMessage);
    }
    Toast.success('已添加到 ${picked.title}');
  } catch (error) {
    Toast.error('添加失败，请重试');
  }
}

Future<void> addSongToQueueWithFeedback({
  required BuildContext context,
  required PlayerController player,
  required Song song,
}) async {
  try {
    final added = await player.addToQueue(song);
    Toast.show(added ? '已设为下一首播放' : '当前歌曲已在播放中');
  } catch (error) {
    Toast.error('添加失败，请重试');
  }
}

Widget _buildCarActionDialogContent(
  BuildContext context,
  Song song,
  List<SongSheetAction> actions,
) {
  final colorScheme = Theme.of(context).colorScheme;
  return Material(
    color: Colors.transparent,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Flexible(
            child: GridView.builder(
              shrinkWrap: true,
              itemCount: actions.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.35,
              ),
              itemBuilder: (context, index) {
                final action = actions[index];
                return _CarGridActionItem(action: action);
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _CarGridActionItem extends StatelessWidget {
  const _CarGridActionItem({required this.action});

  final SongSheetAction action;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = action.danger ? colorScheme.error : colorScheme.onSurface;

    return Material(
      color: colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (action.trailingBuilder != null) {
            action.onTap();
            return;
          }
          Navigator.of(context).pop();
          Future<void>.delayed(
            const Duration(milliseconds: 120),
            () => action.onTap(),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (action.trailingBuilder != null)
                SizedBox(height: 28, child: action.trailingBuilder!(context))
              else
                Icon(action.icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(
                action.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              if (action.subtitle != null)
                Text(
                  action.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 9,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
