import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../models/music_models.dart';
import '../../services/audiobook_service.dart';
import '../widgets/artwork.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/mini_player.dart';
import '../widgets/toast.dart';

class AudiobookPage extends StatefulWidget {
  const AudiobookPage({
    super.key,
    required this.service,
    required this.player,
    required this.auth,
  });

  final AudiobookService service;
  final PlayerController player;
  final AuthController auth;

  @override
  State<AudiobookPage> createState() => _AudiobookPageState();
}

class _AudiobookPageState extends State<AudiobookPage> {
  final _sectionKey = GlobalKey<AudiobookSectionState>();

  @override
  Widget build(BuildContext context) => _BookScaffold(
    title: '听书',
    player: widget.player,
    auth: widget.auth,
    child: RefreshIndicator(
      onRefresh: () =>
          _sectionKey.currentState?.refresh() ?? Future<void>.value(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          AudiobookSection(
            key: _sectionKey,
            service: widget.service,
            player: widget.player,
            auth: widget.auth,
          ),
        ],
      ),
    ),
  );
}

/// A sliver that shares its parent's scrolling and pull-to-refresh surface.
class AudiobookSection extends StatefulWidget {
  const AudiobookSection({
    super.key,
    required this.service,
    required this.player,
    required this.auth,
  });

  final AudiobookService service;
  final PlayerController player;
  final AuthController auth;

  @override
  AudiobookSectionState createState() => AudiobookSectionState();
}

class AudiobookSectionState extends State<AudiobookSection> {
  final _books = <Audiobook>[];
  int _selectedTab = 0;
  List<Audiobook> _novels = const [];
  bool _loadingNovels = false;
  String? _novelError;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  int _page = 0;
  ScrollPosition? _scrollPosition;
  double _lastScrollPixels = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadNovels());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _scrollPosition)) return;
    _scrollPosition?.removeListener(_onScroll);
    _scrollPosition = position;
    _lastScrollPixels = position?.pixels ?? 0;
    position?.addListener(_onScroll);
  }

  void _onScroll() {
    final position = _scrollPosition!;
    final movingDown = position.pixels > _lastScrollPixels;
    _lastScrollPixels = position.pixels;
    if (movingDown &&
        position.extentAfter < 600 &&
        _selectedTab == 0 &&
        !_loading &&
        _hasMore &&
        _error == null) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_onScroll);
    super.dispose();
  }

  Future<void> refresh() async {
    await Future.wait([_load(refresh: true), _loadNovels()]);
  }

  Future<void> _loadNovels() async {
    if (_loadingNovels) return;
    setState(() {
      _loadingNovels = true;
      _novelError = null;
    });
    try {
      final books = await widget.service.freeNovels();
      if (mounted) setState(() => _novels = books);
    } catch (_) {
      if (mounted) setState(() => _novelError = '免费小说加载失败，请重试');
    } finally {
      if (mounted) setState(() => _loadingNovels = false);
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    var page = refresh ? 1 : _page + 1;
    var replace = refresh;
    var added = 0;
    try {
      // Repeated/paid pages do not count toward the target of 50 new books.
      // Cap scanning at 10 pages and retain progress if a later request fails.
      for (var batch = 0; batch < 10 && added < 50; batch++) {
        final result = await widget.service.recommendations(page: page);
        if (!mounted) return;
        setState(() {
          if (replace) _books.clear();
          final ids = _books.map((book) => book.id).toSet();
          final newBooks = result.books
              .where((book) => ids.add(book.id))
              .toList();
          _books.addAll(newBooks);
          added += newBooks.length;
          _page = page;
          _hasMore = result.hasMore;
        });
        replace = false;
        if (!result.hasMore) break;
        page++;
      }
    } catch (_) {
      if (mounted) setState(() => _error = '听书推荐加载失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final novels = _selectedTab == 1;
    final books = novels ? _novels : _books;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tab in ['免费推荐', '免费小说'].indexed)
                    ChoiceChip(
                      label: Text(tab.$2),
                      selected: _selectedTab == tab.$1,
                      onSelected: (_) => setState(() => _selectedTab = tab.$1),
                    ),
                ],
              ),
            );
          }
          if (index <= books.length) {
            return _bookCard(context, books[index - 1]);
          }
          if (novels &&
              !_loadingNovels &&
              _novelError == null &&
              books.isNotEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                '当前接口提供的免费小说推荐已展示完',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            );
          }
          return _LoadMore(
            loading: novels ? _loadingNovels : _loading,
            error: novels ? _novelError : _error,
            hasMore: novels ? false : _hasMore,
            empty: books.isEmpty,
            emptyMessage: novels ? '暂时没有免费小说' : '暂时没有可展示的免费内容',
            onLoad: novels ? _loadNovels : _load,
          );
        }, childCount: books.length + 2),
      ),
    );
  }

  Widget _bookCard(BuildContext context, Audiobook book) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AudiobookChaptersPage(
                book: book,
                service: widget.service,
                player: widget.player,
                auth: widget.auth,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Artwork(
                  url: book.coverUrl,
                  size: 84,
                  icon: Icons.menu_book_rounded,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (book.chapterCount != null)
                            '${book.chapterCount} 集',
                          if (book.isPaid) '付费内容',
                        ].join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (book.intro?.isNotEmpty == true) ...[
                        const SizedBox(height: 4),
                        Text(
                          book.intro!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AudiobookChaptersPage extends StatefulWidget {
  const AudiobookChaptersPage({
    super.key,
    required this.book,
    required this.service,
    required this.player,
    required this.auth,
  });
  final Audiobook book;
  final AudiobookService service;
  final PlayerController player;
  final AuthController auth;

  @override
  State<AudiobookChaptersPage> createState() => _AudiobookChaptersPageState();
}

class _AudiobookChaptersPageState extends State<AudiobookChaptersPage> {
  final _songs = <Song>[];
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  String? _preparing;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.service.chapters(
        widget.book,
        page: _page + 1,
      );
      if (!mounted) return;
      setState(() {
        final ids = _songs.map((song) => song.hash).toSet();
        _songs.addAll(result.songs.where((song) => ids.add(song.hash)));
        _page++;
        _hasMore = result.hasMore;
      });
    } catch (_) {
      if (mounted) setState(() => _error = '章节加载失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _play(Song song) async {
    if (_preparing != null) return;
    setState(() => _preparing = song.hash);
    try {
      await widget.player.playSong(song, queue: List<Song>.of(_songs));
      if (mounted && widget.player.errorMessage != null) {
        Toast.error(widget.player.errorMessage!);
      }
    } catch (_) {
      if (mounted) Toast.error('章节暂时无法播放，请稍后重试');
    } finally {
      if (mounted) setState(() => _preparing = null);
    }
  }

  @override
  Widget build(BuildContext context) => _BookScaffold(
    title: widget.book.title,
    player: widget.player,
    auth: widget.auth,
    child: ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 140),
      itemCount: _songs.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.book.intro?.isNotEmpty == true)
                  Text(
                    widget.book.intro!,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (widget.book.isPaid) ...[
                  const SizedBox(height: 8),
                  const Text('含付费内容，播放以当前账号权限为准'),
                ],
                const SizedBox(height: 12),
                Text(
                  '章节 · 已加载 ${_songs.length} 集',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '按章节顺序播放已加载内容，可在下方继续加载',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }
        if (index == _songs.length + 1) {
          return _LoadMore(
            loading: _loading,
            error: _error,
            hasMore: _hasMore,
            empty: _songs.isEmpty,
            onLoad: _load,
          );
        }
        final song = _songs[index - 1];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: SizedBox(width: 32, child: Center(child: Text('$index'))),
          title: Text(song.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(song.artist),
          trailing: _preparing == song.hash
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.play_circle_outline_rounded),
          enabled: _preparing == null,
          onTap: () => _play(song),
        );
      },
    ),
  );
}

class _BookScaffold extends StatelessWidget {
  const _BookScaffold({
    required this.title,
    required this.player,
    required this.auth,
    required this.child,
  });
  final String title;
  final PlayerController player;
  final AuthController auth;
  final Widget child;

  @override
  Widget build(BuildContext context) => LiquidGlassBackground(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: child,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: MiniPlayer(player: player, auth: auth),
            ),
          ),
        ],
      ),
    ),
  );
}

class _LoadMore extends StatelessWidget {
  const _LoadMore({
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.empty,
    required this.onLoad,
    this.emptyMessage = '暂时没有内容',
  });
  final String emptyMessage;
  final bool loading;
  final String? error;
  final bool hasMore;
  final bool empty;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Center(
      child: loading
          ? const CircularProgressIndicator()
          : error != null
          ? Column(
              children: [
                Text(error!),
                TextButton(onPressed: onLoad, child: const Text('重试')),
              ],
            )
          : empty
          ? Column(
              children: [
                Text(emptyMessage),
                if (hasMore)
                  TextButton(onPressed: onLoad, child: const Text('继续加载')),
              ],
            )
          : hasMore
          ? TextButton(onPressed: onLoad, child: const Text('加载更多'))
          : const Text('已加载全部内容'),
    ),
  );
}
