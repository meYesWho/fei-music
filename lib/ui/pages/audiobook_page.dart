import 'dart:async';
import 'package:flutter/material.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../models/music_models.dart';
import '../../services/audiobook_service.dart';
import '../widgets/artwork.dart';
import '../widgets/toast.dart';
import 'audiobook_library_page.dart';
import 'audiobook_search_page.dart';
import 'audiobook_widgets.dart';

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
  Widget build(BuildContext context) => AudiobookScaffold(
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

/// Shares the home page's scroll and refresh surface.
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
  static const _sections = {
    'rank': '排行榜推荐',
    'daily': '每日推荐',
    'week': '每周推荐',
    'vip': 'VIP 推荐',
  };
  final _books = <String, List<Audiobook>>{};
  final _errors = <String, String>{};
  final _loading = <String>{};
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    await Future.wait(_sections.keys.map((key) => _load(key, generation)));
  }

  Future<void> _load(String key, int generation) async {
    setState(() {
      _loading.add(key);
      _errors.remove(key);
    });
    try {
      final books = await widget.service.homeSection(key);
      if (mounted && generation == _generation) {
        setState(() => _books[key] = books);
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _errors[key] = '推荐加载失败，请重试');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading.remove(key));
      }
    }
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  @override
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
      sliver: SliverList.list(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              // 极浅主色 tint 打底，渐变半透明，让入口卡更醒目。
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: .06),
                scheme.surface,
              ),
              gradient: LinearGradient(
                colors: [
                  scheme.primary.withValues(alpha: .14),
                  scheme.primaryContainer.withValues(alpha: .35),
                ],
              ),
              border: Border.all(
                color: scheme.primary.withValues(alpha: .55),
                width: 1.4,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _open(
                        AudiobookLibraryPage(
                          service: widget.service,
                          player: widget.player,
                          auth: widget.auth,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.local_library_outlined,
                                color: scheme.onPrimary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '免费听书库',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '分类 · 排序 · 男/女频 · 连载状态',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 40,
                    color: scheme.outlineVariant.withValues(alpha: .45),
                  ),
                  InkWell(
                    onTap: () => _open(
                      AudiobookSearchPage(
                        service: widget.service,
                        player: widget.player,
                        auth: widget.auth,
                      ),
                    ),
                    child: SizedBox(
                      width: 58,
                      height: 64,
                      child: Icon(
                        Icons.search_rounded,
                        size: 22,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final section in _sections.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 6),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 14,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [scheme.primary, scheme.primaryContainer],
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    section.value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            if ((_books[section.key] ?? []).isEmpty ||
                _errors.containsKey(section.key))
              AudiobookLoadState(
                loading: _loading.contains(section.key),
                error: _errors[section.key],
                hasMore: false,
                empty: true,
                onLoad: () => _load(section.key, _generation),
              )
            else
              SizedBox(
                height:
                    192 + (MediaQuery.textScalerOf(context).scale(14) - 14) * 4,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _books[section.key]!.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final book = _books[section.key]![index];
                    return SizedBox(
                      width: 120,
                      child: AudiobookTile(
                        book: book,
                        compact: true,
                        onTap: () => _open(
                          AudiobookChaptersPage(
                            book: book,
                            service: widget.service,
                            player: widget.player,
                            auth: widget.auth,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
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
  late final AudiobookPlaybackSession _session;
  late Audiobook _book;
  final _scroll = ScrollController();
  final _query = TextEditingController();
  bool _expanded = false;
  int _sort = 0;
  String? _preparing, _detailError;
  bool _detailLoading = true;
  bool _locating = false;
  final _chapterKeys = <String, GlobalKey>{};
  final _headerKey = GlobalKey();
  @override
  void initState() {
    super.initState();
    _book = widget.book;
    final active = widget.player.audiobookSession;
    _session = active?.book.id == widget.book.id
        ? active!
        : AudiobookPlaybackSession(widget.service, widget.book);
    _session.addListener(_refresh);
    widget.player.addListener(_refresh);
    _scroll.addListener(_onScroll);
    unawaited(_detail());
    if (_session.songs.isEmpty) unawaited(_load());
  }

  Future<void> _detail() async {
    setState(() {
      _detailLoading = true;
      _detailError = null;
    });
    try {
      final book = await widget.service.detail(widget.book);
      if (mounted) setState(() => _book = book);
    } catch (_) {
      if (mounted) setState(() => _detailError = '书籍详情加载失败');
    } finally {
      if (mounted) setState(() => _detailLoading = false);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 450 &&
        !_session.loading &&
        _session.hasMore &&
        _session.error == null) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      await _session.loadMore();
    } catch (_) {
      /* Session retains retry state. */
    }
  }

  @override
  void dispose() {
    _session.removeListener(_refresh);
    widget.player.removeListener(_refresh);
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  List<Song> get _visible {
    final query = _query.text.trim().toLowerCase();
    final songs = _session.songs
        .where((s) => s.title.toLowerCase().contains(query))
        .toList();
    if (_sort == 1) return songs.reversed.toList();
    if (_sort == 2) songs.sort((a, b) => a.title.compareTo(b.title));
    if (_sort == 3) {
      songs.sort(
        (a, b) => (a.duration ?? Duration.zero).compareTo(
          b.duration ?? Duration.zero,
        ),
      );
    }
    return songs;
  }

  Future<void> _play(Song song, {List<Song>? orderedSongs}) async {
    if (_preparing != null) return;
    setState(() => _preparing = song.hash);
    try {
      await widget.player.playAudiobookChapter(
        song,
        _session,
        orderedSongs:
            orderedSongs ??
            (_sort != 0 || _query.text.trim().isNotEmpty ? _visible : null),
      );
      if (mounted && widget.player.errorMessage != null) {
        Toast.error(widget.player.errorMessage!);
      }
    } catch (_) {
      if (mounted) Toast.error('章节暂时无法播放，请稍后重试');
    } finally {
      if (mounted) setState(() => _preparing = null);
    }
  }

  double get _chapterExtent =>
      76 +
      (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(
            0,
            double.infinity,
          ) *
          3;

  Future<void> _locate() async {
    final current = widget.player.currentSong;
    final hash = current?.hash;
    if (current?.albumId != null && current!.albumId != widget.book.id) {
      Toast.error('当前播放的章节不在本书中');
      return;
    }
    if (hash == null || _locating) return;
    setState(() {
      _locating = true;
      _query.clear();
      _sort = 0;
    });
    try {
      while (mounted &&
          !_session.songs.any((s) => s.hash == hash) &&
          _session.hasMore &&
          _session.error == null) {
        await _load();
      }
      if (!mounted) return;
      final index = _session.songs.indexWhere((s) => s.hash == hash);
      if (index < 0) {
        Toast.error('当前播放的章节不在本书中');
        return;
      }
      // Fixed chapter extents make locating reliable even before a lazy row is built.
      _scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) return;
      final header =
          _headerKey.currentContext?.findRenderObject() as RenderBox?;
      final offset = (header?.size.height ?? 540) + 20 + index * _chapterExtent;
      await _scroll.animateTo(
        offset.clamp(0, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      if (!mounted) return;
      final row = _chapterKeys[hash]?.currentContext;
      if (row != null && row.mounted) {
        await Scrollable.ensureVisible(
          row,
          alignment: .35,
          duration: const Duration(milliseconds: 200),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final songs = _visible;
    return AudiobookScaffold(
      title: _book.title,
      player: widget.player,
      auth: widget.auth,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            sliver: SliverToBoxAdapter(
              child: Column(
                key: _headerKey,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Artwork(
                        url: _book.coverUrl,
                        size: 128,
                        icon: Icons.menu_book_rounded,
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _book.title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 10),
                            Text(_book.author ?? '有声书'),
                            if (_book.chapterCount != null)
                              Text('${_book.chapterCount} 集'),
                            if (_book.isPaid) const Text('含付费内容，播放以账号权限为准'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_detailLoading) const LinearProgressIndicator(),
                  if (_detailError != null)
                    TextButton(
                      onPressed: _detail,
                      child: Text('$_detailError · 重试'),
                    ),
                  if (_book.intro?.isNotEmpty == true) ...[
                    const SizedBox(height: 12),
                    Text(
                      _book.intro!,
                      maxLines: _expanded ? null : 3,
                      overflow: _expanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                    ),
                    TextButton(
                      onPressed: () => setState(() => _expanded = !_expanded),
                      child: Text(_expanded ? '收起简介' : '展开简介'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: songs.isEmpty || _preparing != null
                            ? null
                            : () => _play(songs.first),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('播放全部'),
                      ),
                      OutlinedButton.icon(
                        onPressed: songs.isEmpty || _preparing != null
                            ? null
                            : () {
                                final shuffled = List<Song>.of(songs)
                                  ..shuffle();
                                // Avoid an unchanged order masquerading as shuffle.
                                if (shuffled.length > 1 &&
                                    List.generate(
                                      shuffled.length,
                                      (i) => shuffled[i].hash == songs[i].hash,
                                    ).every((v) => v)) {
                                  shuffled.add(shuffled.removeAt(0));
                                }
                                _play(shuffled.first, orderedSongs: shuffled);
                              },
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('随机播放'),
                      ),
                      TextButton.icon(
                        onPressed:
                            widget.player.currentSong == null || _locating
                            ? null
                            : _locate,
                        icon: const Icon(Icons.my_location_rounded),
                        label: Text(_locating ? '正在定位' : '当前章节'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '章节 · 已加载 ${_session.songs.length}${_session.total == null ? '' : ' / ${_session.total}'} 集',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _query,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: '搜索已加载章节',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清空章节搜索',
                              onPressed: () => setState(_query.clear),
                              icon: const Icon(Icons.clear),
                            ),
                    ),
                  ),
                  DropdownButton<int>(
                    value: _sort,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('章节正序')),
                      DropdownMenuItem(value: 1, child: Text('章节倒序')),
                      DropdownMenuItem(value: 2, child: Text('按标题排序')),
                      DropdownMenuItem(value: 3, child: Text('按时长排序')),
                    ],
                    onChanged: (v) => setState(() => _sort = v!),
                  ),
                ],
              ),
            ),
          ),
          SliverFixedExtentList(
            itemExtent: _chapterExtent,
            delegate: SliverChildBuilderDelegate((context, index) {
              final song = songs[index];
              final current = widget.player.currentSong?.hash == song.hash;
              return ListTile(
                key: _chapterKeys.putIfAbsent(song.hash, GlobalKey.new),
                selected: current,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: SizedBox(
                  width: 32,
                  child: Center(
                    child: current
                        ? const Icon(Icons.equalizer_rounded)
                        : Text(
                            '${_session.songs.indexOf(song) + 1}',
                            style: const TextStyle(fontSize: 12),
                          ),
                  ),
                ),
                title: Text(
                  song.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: current
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                subtitle: Text(
                  song.duration == null
                      ? song.artist
                      : '${song.duration!.inMinutes} 分钟',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: current
                        ? Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: .72)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: _preparing == song.hash
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_circle_outline_rounded),
                onTap: _preparing == null ? () => _play(song) : null,
              );
            }, childCount: songs.length),
          ),
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 140),
            sliver: SliverToBoxAdapter(
              child: AudiobookLoadState(
                loading: _session.loading,
                error: _session.error,
                hasMore: _session.hasMore,
                empty: songs.isEmpty,
                emptyMessage: _query.text.isEmpty
                    ? '暂时没有可播放章节'
                    : '已加载章节中没有匹配结果，可继续加载',
                onLoad: _load,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
