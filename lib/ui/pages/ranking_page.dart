import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../models/music_models.dart';
import '../../models/music_rank.dart';
import '../../services/app_haptics.dart';
import '../../services/cache_service.dart';
import '../../services/music_api.dart';
import '../widgets/app_feedback.dart';
import '../widgets/artwork.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/mini_player.dart';
import '../widgets/toast.dart';

/// 首页排行榜的独立 sliver，不依赖推荐数据是否成功返回。
class RankingSection extends StatefulWidget {
  const RankingSection({
    super.key,
    required this.api,
    required this.auth,
    required this.player,
    required this.cache,
  });

  final MusicApi api;
  final AuthController auth;
  final PlayerController player;
  final CacheService cache;

  @override
  State<RankingSection> createState() => RankingSectionState();
}

class RankingSectionState extends State<RankingSection> {
  List<MusicRank> _ranks = const [];
  Future<void>? _loadFuture;
  String? _error;
  String? _playingRank;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  Future<void> refresh() =>
      _loadFuture ??= _load().whenComplete(() => _loadFuture = null);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    if (_ranks.isEmpty) {
      try {
        final cached = await widget.cache.read<Map<String, dynamic>>(
          'cache_music_ranks',
          decode: (json) => json,
        );
        if (!mounted) return;
        final ranks = asList(cached?.data['ranks'])
            .whereType<Map<String, dynamic>>()
            .map(MusicRank.fromJson)
            .where((rank) => rank.id.isNotEmpty)
            .toList();
        if (ranks.isNotEmpty) setState(() => _ranks = ranks);
      } catch (_) {
        /* 磁盘缓存不可用时继续请求榜单。 */
      }
    }
    try {
      final ranks = await widget.api.ranks();
      if (!mounted) return;
      setState(() => _ranks = ranks);
      try {
        await widget.cache.write('cache_music_ranks', {
          'ranks': ranks.map((rank) => rank.toJson()).toList(),
        });
      } catch (_) {
        /* 缓存失败不影响已经加载的榜单。 */
      }
    } catch (_) {
      if (mounted) setState(() => _error = '暂时无法更新排行榜，请稍后重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _play(MusicRank rank) async {
    if (_playingRank != null) return;
    AppHaptics.lightImpact();
    setState(() => _playingRank = rank.id);
    try {
      final songs = await widget.api.rankSongs(rank.id);
      if (!mounted) return;
      if (songs.isEmpty) {
        Toast.info('这个榜单暂时没有可播放歌曲');
        return;
      }
      await widget.player.playSong(songs.first, queue: List<Song>.of(songs));
    } catch (_) {
      if (mounted) Toast.error('榜单播放失败，请重试');
    } finally {
      if (mounted) setState(() => _playingRank = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ranks.isEmpty) {
      return SliverToBoxAdapter(
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              )
            : AppErrorView(
                title: '排行榜加载失败',
                message: _error ?? '暂时没有可用榜单',
                onRetry: refresh,
              ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: _ranks.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.leaderboard_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '排行榜',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: _error != null ? '更新失败，点击重试' : '刷新',
                    onPressed: _loading ? null : refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(42),
                      shape: const CircleBorder(),
                    ),
                  ),
                ],
              ),
            );
          }
          final rank = _ranks[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _RankCard(
              rank: rank,
              busy: _playingRank == rank.id,
              onPlay: _playingRank == null ? () => _play(rank) : null,
              onOpen: _playingRank != null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RankingDetailPage(
                          api: widget.api,
                          auth: widget.auth,
                          player: widget.player,
                          rank: rank,
                        ),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _RankCard extends StatelessWidget {
  const _RankCard({
    required this.rank,
    required this.busy,
    required this.onPlay,
    required this.onOpen,
  });

  final MusicRank rank;
  final bool busy;
  final VoidCallback? onPlay;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Color.alphaBlend(
        colors.primary.withValues(alpha: .06),
        colors.surfaceContainerHigh,
      ),
      elevation: 0,
      shadowColor: colors.shadow.withValues(alpha: .08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.primary.withValues(alpha: .24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final coverSize = math.min(112.0, constraints.maxWidth * .34);
              final cover = Stack(
                children: [
                  Artwork(
                    url: rank.displayCover,
                    size: coverSize,
                    borderRadius: 12,
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: IconButton.filledTonal(
                      tooltip: '播放${rank.name}',
                      onPressed: onPlay,
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                      ),
                      icon: busy
                          ? const SizedBox.square(
                              dimension: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.play_arrow_rounded, size: 28),
                    ),
                  ),
                ],
              );
              final tracks = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rank.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final item in rank.preview.indexed)
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: item.$1 == rank.preview.length - 1 ? 0 : 6,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 20,
                            child: Text(
                              '${item.$1 + 1}',
                              style: TextStyle(
                                color: colors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.$2.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  item.$2.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (rank.preview.isEmpty)
                    Text(
                      '查看完整榜单',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                ],
              );
              if (constraints.maxWidth < 240) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [cover, const SizedBox(height: 10), tracks],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  cover,
                  const SizedBox(width: 12),
                  Expanded(child: tracks),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class RankingDetailPage extends StatefulWidget {
  const RankingDetailPage({
    super.key,
    required this.api,
    required this.auth,
    required this.player,
    required this.rank,
  });

  final MusicApi api;
  final AuthController auth;
  final PlayerController player;
  final MusicRank rank;

  @override
  State<RankingDetailPage> createState() => _RankingDetailPageState();
}

class _RankingDetailPageState extends State<RankingDetailPage> {
  static const _pageSize = 50;
  final _scroll = ScrollController();
  final _songs = <Song>[];
  Future<void>? _pageFuture;
  Future<void>? _playFuture;
  var _nextPage = 1;
  var _rawCount = 0;
  int? _total;
  var _hasMore = true;
  var _loading = false;
  var _complete = false;
  var _loadingAll = false;
  var _preparingPlayback = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    unawaited(_loadPage());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (_scroll.hasClients &&
        _scroll.position.extentAfter < 500 &&
        _error == null) {
      unawaited(_loadPage());
    }
  }

  Future<void> _loadPage() {
    if (!_hasMore || _loadingAll) return Future.value();
    return _pageFuture ??= _fetchPage().whenComplete(() => _pageFuture = null);
  }

  Future<void> _fetchPage() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.rankSongPage(
        widget.rank.id,
        page: _nextPage,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      final hashes = _songs.map((song) => song.hash).toSet();
      final added = page.songs.where((song) => hashes.add(song.hash)).toList();
      if (page.rawItemCount > 0 && added.isEmpty) throw StateError('榜单分页重复');
      setState(() {
        _songs.addAll(added);
        _rawCount += page.rawItemCount;
        _total = page.totalCount;
        _nextPage++;
        _hasMore =
            page.rawItemCount == _pageSize &&
            (_total == null || _rawCount < _total!);
        _complete = !_hasMore;
      });
    } catch (_) {
      if (mounted) setState(() => _error = '榜单曲目加载失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _play([Song? selected]) => _playFuture ??= _prepareAndPlay(
    selected,
  ).whenComplete(() => _playFuture = null);

  Future<void> _prepareAndPlay(Song? selected) async {
    AppHaptics.lightImpact();
    setState(() {
      _preparingPlayback = true;
      _loadingAll = selected == null;
    });
    try {
      // 单曲直接使用已显示的队列；播放全部时等待分页并补齐榜单。
      if (selected == null) await _pageFuture;
      if (!mounted) return;
      if (selected == null && !_complete) {
        final songs = await widget.api.rankSongs(widget.rank.id);
        if (!mounted) return;
        if (songs.isEmpty) throw StateError('榜单暂无曲目');
        setState(() {
          _songs
            ..clear()
            ..addAll(songs);
          _hasMore = false;
          _complete = true;
          _error = null;
        });
      }
      if (_songs.isEmpty) {
        Toast.info('这个榜单暂时没有可播放歌曲');
        return;
      }
      final song = selected == null
          ? _songs.first
          : _songs.where((song) => song.hash == selected.hash).firstOrNull;
      if (song == null) {
        Toast.info('这首歌已不在当前榜单，请重新选择');
        return;
      }
      await widget.player.playSong(song, queue: List<Song>.of(_songs));
    } catch (_) {
      if (mounted) Toast.error('榜单播放失败，请重试');
    } finally {
      if (mounted) {
        setState(() {
          _loadingAll = false;
          _preparingPlayback = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(widget.rank.name),
          backgroundColor: Colors.transparent,
        ),
        body: Stack(
          children: [
            CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: Row(
                      children: [
                        Artwork(
                          url: widget.rank.displayCover,
                          size: 88,
                          borderRadius: 20,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.rank.name,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _total == null
                                    ? '按榜单排名播放'
                                    : '共 $_total 首 · 按排名播放',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: FilledButton.icon(
                      onPressed: _songs.isEmpty || _preparingPlayback
                          ? null
                          : () => _play(),
                      icon: _preparingPlayback
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.play_arrow_rounded),
                      label: Text(_preparingPlayback ? '加载中…' : '播放全部'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: _songs.length,
                  itemBuilder: (context, index) {
                    final song = _songs[index];
                    return ListTile(
                      enabled: !_preparingPlayback,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 32,
                            child: Text(
                              '${index + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: index < 3
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Artwork(
                            url: song.coverUrl,
                            size: 44,
                            borderRadius: 10,
                          ),
                        ],
                      ),
                      title: Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _play(song),
                    );
                  },
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: _loading
                          ? const CircularProgressIndicator()
                          : _error != null
                          ? TextButton.icon(
                              onPressed: _loadingAll ? null : _loadPage,
                              icon: const Icon(Icons.refresh_rounded),
                              label: Text(_error!),
                            )
                          : _songs.isEmpty
                          ? const Text('这个榜单暂无歌曲')
                          : _hasMore
                          ? TextButton(
                              onPressed: _loadingAll ? null : _loadPage,
                              child: const Text('加载更多'),
                            )
                          : const Text('已加载全部'),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 140)),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: MiniPlayer(player: widget.player, auth: widget.auth),
            ),
          ],
        ),
      ),
    );
  }
}
