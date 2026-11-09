import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/liquid_glass_ui.dart';
import '../design_tokens.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/music_models.dart';
import '../../services/music_api.dart';
import '../../services/app_haptics.dart';
import '../../services/search_history_service.dart';
import '../widgets/artwork.dart';
import '../widgets/song_artwork.dart';
import '../widgets/mini_player.dart';
import '../widgets/now_playing_badge.dart';
import '../widgets/song_action_sheets.dart';
import '../widgets/toast.dart';
import '../widgets/marquee_text.dart';
import '../widgets/scroll_to_top_button.dart';
import '../adaptive_layout.dart';
import 'artist_detail_page.dart';
import 'playlist_detail_page.dart';
import 'song_detail_page.dart';
import 'dart:math' as math;

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.api,
    required this.auth,
    required this.player,
  });

  final MusicApi api;
  final AuthController auth;
  final PlayerController player;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

/// 搜索平台。
enum _SearchPlatform { kugou, netease }

/// 搜索类型。
enum _SearchType { song, album, artist }

class _SearchBucket {
  final scrollController = ScrollController();
  List<Song> songs = const [];
  List<ArtistAlbum> albums = const [];
  List<ArtistRef> artists = const [];
  bool loading = false;
  bool loaded = false;
  bool hasMore = true;
  String? error;
  int page = 0;
  int revision = 0;

  void reset() {
    revision++;
    songs = const [];
    albums = const [];
    artists = const [];
    loading = false;
    loaded = false;
    hasMore = true;
    error = null;
    page = 0;
    if (scrollController.hasClients) scrollController.jumpTo(0);
  }
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  static const _pageSize = 30;
  final _buckets = {
    for (final platform in _SearchPlatform.values)
      platform: {for (final type in _SearchType.values) type: _SearchBucket()},
  };
  final _selectedTypes = {
    for (final platform in _SearchPlatform.values) platform: _SearchType.song,
  };
  final _pageControllers = {
    for (final platform in _SearchPlatform.values)
      platform: PageController(keepPage: false),
  };
  String _query = '';
  _SearchType get _type => _selectedTypes[_platform]!;
  _SearchBucket get _currentBucket => _buckets[_platform]![_type]!;
  ScrollController get _resultsScrollController =>
      _currentBucket.scrollController;
  Timer? _debounce;

  List<SearchHotCategory> _hotCategories = const [];
  var _hotLoading = true;
  bool _searched = false;
  _SearchPlatform _platform = _SearchPlatform.kugou;

  // 搜索历史
  final _historyService = SearchHistoryService();
  List<String> _searchHistory = const [];

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus();
    _focusNode.addListener(_onFocusChanged);
    _loadHotKeywords();
    _loadSearchHistory();
    _controller.addListener(_onTextChanged);
    for (final platform in _SearchPlatform.values) {
      for (final type in _SearchType.values) {
        _buckets[platform]![type]!.scrollController.addListener(() {
          final bucket = _buckets[platform]![type]!;
          if (_platform != platform ||
              _type != type ||
              !_searched ||
              bucket.error != null ||
              !bucket.scrollController.hasClients) {
            return;
          }
          if (bucket.scrollController.position.extentAfter < 240) {
            _loadResults(platform, type, loadMore: true);
          }
        });
      }
    }
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_onFocusChanged);
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    for (final controller in _pageControllers.values) {
      controller.dispose();
    }
    for (final buckets in _buckets.values) {
      for (final bucket in buckets.values) {
        bucket.scrollController.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _loadHotKeywords() async {
    try {
      final categories = await widget.api.searchHotKeywords();
      if (mounted) {
        setState(() {
          _hotCategories = categories;
          _hotLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _hotLoading = false);
      }
    }
  }

  /// 加载本地搜索历史。
  Future<void> _loadSearchHistory() async {
    final history = await _historyService.getHistory();
    if (mounted) setState(() => _searchHistory = history);
  }

  void _onTextChanged() {
    final text = _controller.text.trim();
    // Cursor/selection changes also notify the controller. Keep the active
    // request and debounce when the actual search term has not changed.
    if (text == _query) {
      setState(() {});
      return;
    }
    _debounce?.cancel();
    setState(() {
      _query = text;
      _searched = false;
      // Invalidate responses immediately, including edits back to the same
      // keyword and clearing while a request is still in flight.
      for (final buckets in _buckets.values) {
        for (final bucket in buckets.values) {
          bucket.reset();
        }
      }
    });
    if (text.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_search(text, unfocus: false));
    });
  }

  Future<void> _search(String keywords, {bool unfocus = true}) async {
    keywords = keywords.trim();
    if (keywords.isEmpty) return;
    if (unfocus) _focusNode.unfocus();
    _debounce?.cancel();
    setState(() {
      if (_query != keywords) {
        _query = keywords;
        for (final buckets in _buckets.values) {
          for (final bucket in buckets.values) {
            bucket.reset();
          }
        }
      }
      _searched = true;
    });
    unawaited(_loadResults(_platform, _type));
    await _historyService.add(keywords);
    if (mounted) await _loadSearchHistory();
  }

  Future<void> _loadResults(
    _SearchPlatform platform,
    _SearchType type, {
    bool loadMore = false,
  }) async {
    final bucket = _buckets[platform]![type]!;
    if (!_searched ||
        _query.isEmpty ||
        bucket.loading ||
        (!loadMore && bucket.loaded) ||
        (loadMore && (!bucket.loaded || !bucket.hasMore))) {
      return;
    }
    final keywords = _query;
    final revision = bucket.revision;
    final page = bucket.page + 1;
    setState(() {
      bucket.loading = true;
      bucket.error = null;
    });
    try {
      if (type == _SearchType.artist) {
        final artists = platform == _SearchPlatform.netease
            ? await widget.api.searchNetEaseArtists(
                keywords,
                limit: _pageSize,
                offset: (page - 1) * _pageSize,
              )
            : await widget.api.searchArtists(keywords, page: page);
        if (!mounted || revision != bucket.revision) return;
        final knownIds = bucket.artists.map((artist) => artist.id).toSet();
        final added = artists
            .where((artist) => knownIds.add(artist.id))
            .toList();
        bucket.artists = [...bucket.artists, ...added];
        bucket.hasMore = artists.length >= _pageSize && added.isNotEmpty;
      } else if (type == _SearchType.album) {
        final albums = platform == _SearchPlatform.netease
            ? await widget.api.searchNetEaseAlbums(
                keywords,
                limit: _pageSize,
                offset: (page - 1) * _pageSize,
              )
            : await widget.api.searchAlbums(
                keywords,
                page: page,
                pageSize: _pageSize,
              );
        if (!mounted || revision != bucket.revision) return;
        final knownIds = bucket.albums.map((album) => album.id).toSet();
        bucket.albums = [
          ...bucket.albums,
          ...albums.where((album) => knownIds.add(album.id)),
        ];
        bucket.hasMore = albums.length >= _pageSize;
      } else {
        final songs = platform == _SearchPlatform.netease
            ? await widget.api.searchNetEaseSongs(
                keywords,
                limit: _pageSize,
                offset: (page - 1) * _pageSize,
              )
            : await widget.api.searchSongs(
                keywords,
                page: page,
                pageSize: _pageSize,
              );
        if (!mounted || revision != bucket.revision) return;
        final knownIds = bucket.songs.map((song) => song.hash).toSet();
        bucket.songs = [
          ...bucket.songs,
          ...songs.where((song) => knownIds.add(song.hash)),
        ];
        bucket.hasMore = songs.length >= _pageSize;
      }
      bucket.page = page;
      bucket.loaded = true;
    } catch (_) {
      if (mounted && revision == bucket.revision) {
        bucket.error = loadMore ? '加载失败，点击重试' : '搜索暂时失败，请重试';
      }
    } finally {
      if (mounted && revision == bucket.revision) {
        setState(() => bucket.loading = false);
      }
    }
  }

  void _onSubmit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) _search(text);
  }

  void _onKeywordTap(String keyword) {
    _controller.text = keyword;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: keyword.length),
    );
    _search(keyword);
  }

  void _switchPlatform(_SearchPlatform platform) {
    if (_platform == platform) return;
    setState(() => _platform = platform);
    if (_searched) _loadResults(platform, _type);
  }

  void _switchType(_SearchType type) {
    if (_type == type) return;
    final controller = _pageControllers[_platform]!;
    _selectType(_platform, type);
    if (controller.hasClients) {
      if (MediaQuery.disableAnimationsOf(context)) {
        controller.jumpToPage(type.index);
      } else {
        controller.animateToPage(
          type.index,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    } else {
      controller.dispose();
      _pageControllers[_platform] = PageController(
        initialPage: type.index,
        keepPage: false,
      );
    }
  }

  void _selectType(_SearchPlatform platform, _SearchType type) {
    if (_selectedTypes[platform] != type) {
      setState(() => _selectedTypes[platform] = type);
    }
    if (_searched) _loadResults(platform, type);
  }

  /// 打开专辑：复用歌单详情页展示专辑曲目。
  void _openAlbum(ArtistAlbum album, _SearchPlatform platform) {
    if (platform == _SearchPlatform.netease) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _NetEaseAlbumPage(
            api: widget.api,
            auth: widget.auth,
            player: widget.player,
            album: album,
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlaylistDetailPage(
          api: widget.api,
          auth: widget.auth,
          player: widget.player,
          playlist: PlaylistSummary(
            id: album.id,
            title: album.name,
            subtitle: album.authorName ?? '',
            coverUrl: album.coverUrl,
          ),
        ),
      ),
    );
  }

  void _openArtist(Song song) {
    if (song.source != SongSource.kugou) {
      Toast.info('其他平台歌曲暂不支持查看歌手');
      return;
    }
    final artist = song.artists.firstWhere(
      (a) => a.name.isNotEmpty,
      orElse: () => const ArtistRef(id: '', name: ''),
    );
    if (artist.name.isEmpty) return;
    _openSearchArtist(artist, _SearchPlatform.kugou);
  }

  void _openSearchArtist(ArtistRef artist, _SearchPlatform platform) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => platform == _SearchPlatform.netease
            ? _NetEaseArtistPage(
                api: widget.api,
                auth: widget.auth,
                artist: artist,
                player: widget.player,
              )
            : ArtistDetailPage(
                api: widget.api,
                auth: widget.auth,
                artist: artist,
                player: widget.player,
              ),
      ),
    );
  }

  Widget _buildCarSearchHeader(BuildContext context, ColorScheme colorScheme) {
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: .54),
              borderRadius: BorderRadius.circular(AppRadius.xxl),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _onSubmit(),
                  textAlignVertical: TextAlignVertical.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: (!_focusNode.hasFocus && _controller.text.isNotEmpty)
                        ? Colors.transparent
                        : colorScheme.onSurface,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 46,
                      minHeight: 46,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 46,
                      minHeight: 46,
                    ),
                    suffixIcon: _controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded),
                            padding: EdgeInsets.zero,
                            onPressed: () {
                              _controller.clear();
                              _focusNode.requestFocus();
                            },
                          )
                        : null,
                    hintText: '搜索歌曲、歌手、专辑',
                    hintStyle: TextStyle(color: colorScheme.onSurfaceVariant),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                ),
                if (!_focusNode.hasFocus && _controller.text.isNotEmpty)
                  Positioned.fill(
                    left: 46,
                    right: 46,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => _focusNode.requestFocus(),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: IgnorePointer(
                          child: MarqueeText(
                            text: _controller.text,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        ElevatedButton(
          onPressed: _onSubmit,
          style: ElevatedButton.styleFrom(
            backgroundColor: colorScheme.primary,
            foregroundColor: colorScheme.onPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xxl),
            ),
          ),
          child: const Text(
            '搜索',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;
    final colorScheme = Theme.of(context).colorScheme;
    // 车机式搜索栏仅在车机模式开启时使用，普通横屏用标准布局。
    final isCarMode = isLandscape && ThemeController.instance.carModeEnabled;

    if (isCarMode) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Column(
              children: [
                _buildCarSearchHeader(context, colorScheme),
                const SizedBox(height: 16),
                Expanded(
                  child: AnimatedBuilder(
                    animation: widget.auth,
                    builder: (context, _) => _buildBody(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          toolbarHeight: 64,
          titleSpacing: 4,
          title: LiquidGlassCapsule(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(
              height: 38,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _onSubmit(),
                    textAlignVertical: TextAlignVertical.center,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color:
                          (!_focusNode.hasFocus && _controller.text.isNotEmpty)
                          ? Colors.transparent
                          : colorScheme.onSurface,
                    ),
                    cursorColor: colorScheme.primary,
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 38,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: colorScheme.onSurfaceVariant,
                        size: 20,
                      ),
                      suffixIconConstraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 38,
                      ),
                      suffixIcon: _controller.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              padding: EdgeInsets.zero,
                              splashRadius: 16,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 38,
                              ),
                              onPressed: () {
                                _controller.clear();
                                _focusNode.requestFocus();
                              },
                            )
                          : null,
                      hintText: '搜索歌曲、歌手、专辑',
                      hintStyle: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 14,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 0,
                      ),
                    ),
                  ),
                  if (!_focusNode.hasFocus && _controller.text.isNotEmpty)
                    Positioned.fill(
                      left: 36,
                      right: 36,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => _focusNode.requestFocus(),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: IgnorePointer(
                            child: MarqueeText(
                              text: _controller.text,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                '取消',
                style: TextStyle(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: AdaptiveContentPadding(
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: widget.auth,
                  builder: (context, _) => _buildBody(context),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.paddingOf(context).bottom + 10,
                child: MiniPlayer(player: widget.player, auth: widget.auth),
              ),
              Positioned(
                right: 20,
                bottom: MediaQuery.paddingOf(context).bottom + 18,
                child: ScrollToTopButton(
                  key: ValueKey((_platform, _type)),
                  controller: _resultsScrollController,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final text = _controller.text.trim();

    return Column(
      children: [
        _PlatformSelector(platform: _platform, onChanged: _switchPlatform),
        _TypeSelector(type: _type, onChanged: _switchType),
        Expanded(child: _buildContent(context, text)),
      ],
    );
  }

  Widget _buildContent(BuildContext context, String text) {
    if (_searched && text.isNotEmpty) {
      final platform = _platform;
      final controller = _pageControllers[platform]!;
      if (!controller.hasClients && controller.initialPage != _type.index) {
        controller.dispose();
        _pageControllers[platform] = PageController(
          initialPage: _type.index,
          keepPage: false,
        );
      }
      return PageView(
        key: PageStorageKey('search-types-${platform.name}'),
        controller: _pageControllers[platform],
        onPageChanged: (index) =>
            _selectType(platform, _SearchType.values[index]),
        children: [
          for (final type in _SearchType.values)
            _KeepAliveSearchPane(
              key: PageStorageKey('${platform.name}-${type.name}-$_query'),
              child: _buildResults(platform, type),
            ),
        ],
      );
    }

    if (text.isEmpty) {
      if (_hotLoading) {
        return const _HotSearchSkeleton();
      }

      final size = MediaQuery.sizeOf(context);
      final isLandscape = size.width > size.height;
      // 三列热搜布局是车机专属，普通横屏走下面的标准布局。
      final isCarMode = isLandscape && ThemeController.instance.carModeEnabled;

      if (isCarMode) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
          children: [
            if (_searchHistory.isNotEmpty) ...[
              Row(
                children: [
                  Text(
                    '搜索历史',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () async {
                      await _historyService.clear();
                      _loadSearchHistory();
                      if (mounted) {
                        Toast.show('已清空搜索历史', type: ToastType.info);
                      }
                    },
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _searchHistory.map((keyword) {
                  return _HistoryChip(
                    keyword: keyword,
                    onTap: () => _onKeywordTap(keyword),
                    onDelete: () async {
                      await _historyService.remove(keyword);
                      _loadSearchHistory();
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
            ],
            if (_hotCategories.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (
                    var i = 0;
                    i < math.min(3, _hotCategories.length);
                    i++
                  ) ...[
                    Expanded(
                      child: _CarHotSearchColumn(
                        category: _hotCategories[i],
                        onTap: _onKeywordTap,
                      ),
                    ),
                    if (i < math.min(3, _hotCategories.length) - 1)
                      const SizedBox(width: 24),
                  ],
                ],
              ),
            ],
          ],
        );
      }

      // 历史记录 + 热搜面板共存于一个可滚动列表
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 160),
        children: [
          if (_searchHistory.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '搜索历史',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    await _historyService.clear();
                    _loadSearchHistory();
                    if (mounted) {
                      Toast.show('已清空搜索历史', type: ToastType.info);
                    }
                  },
                  child: Icon(
                    Icons.delete_outline_rounded,
                    size: 22,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _searchHistory.map((keyword) {
                return _HistoryChip(
                  keyword: keyword,
                  onTap: () => _onKeywordTap(keyword),
                  onDelete: () async {
                    await _historyService.remove(keyword);
                    _loadSearchHistory();
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
          ],
          if (_hotCategories.isEmpty)
            const SizedBox.shrink()
          else
            // 热搜面板内部使用 Column + Expanded 结构，
            // 这里用固定高度 SizedBox 提供布局边界。
            SizedBox(
              height: 550,
              child: _HotSearchPanel(
                categories: _hotCategories,
                onTap: _onKeywordTap,
              ),
            ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildResults(_SearchPlatform platform, _SearchType type) {
    final bucket = _buckets[platform]![type]!;
    final isEmpty = switch (type) {
      _SearchType.song => bucket.songs.isEmpty,
      _SearchType.album => bucket.albums.isEmpty,
      _SearchType.artist => bucket.artists.isEmpty,
    };
    if (isEmpty) {
      if (bucket.loading || (!bucket.loaded && bucket.error == null)) {
        return const Center(child: CircularProgressIndicator());
      }
      if (bucket.error != null) {
        return _SearchMessage(
          icon: Icons.wifi_off_rounded,
          title: bucket.error!,
          message: '检查网络后再试一次',
          onRetry: () => _loadResults(platform, type),
        );
      }
      return _EmptyResults(keyword: _query, type: type);
    }
    final footer = Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: bucket.loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : bucket.hasMore
            ? TextButton(
                onPressed: () => _loadResults(platform, type, loadMore: true),
                child: Text(bucket.error ?? '加载更多'),
              )
            : Text(
                '已经到底了',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
      ),
    );
    if (type == _SearchType.artist) {
      return _ArtistResults(
        artists: bucket.artists,
        onTap: (artist) => _openSearchArtist(artist, platform),
        controller: bucket.scrollController,
        footer: footer,
      );
    }
    if (type == _SearchType.album) {
      return _AlbumResults(
        albums: bucket.albums,
        onTap: (album) => _openAlbum(album, platform),
        controller: bucket.scrollController,
        footer: footer,
      );
    }
    return _SearchResults(
      songs: bucket.songs,
      onPlay: (song) => widget.player.playSong(song, queue: bucket.songs),
      isLiked: (song) => widget.auth.isLiked(song),
      onLikeTap: (song) =>
          toggleSongLikeWithFeedback(auth: widget.auth, song: song),
      auth: widget.auth,
      player: widget.player,
      onViewArtist: _openArtist,
      controller: bucket.scrollController,
      footer: footer,
    );
  }
}

/// 平台和搜索内容使用独立分组，输入前也可以先选择范围。
class _PlatformSelector extends StatelessWidget {
  const _PlatformSelector({required this.platform, required this.onChanged});

  final _SearchPlatform platform;
  final ValueChanged<_SearchPlatform> onChanged;

  @override
  Widget build(BuildContext context) => _SearchSegments(
    labels: const ['酷狗', '网易云'],
    selectedIndex: platform.index,
    primary: true,
    onChanged: (index) => onChanged(_SearchPlatform.values[index]),
  );
}

class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.type, required this.onChanged});

  final _SearchType type;
  final ValueChanged<_SearchType> onChanged;

  @override
  Widget build(BuildContext context) => _SearchSegments(
    labels: const ['单曲', '专辑', '歌手'],
    icons: const [
      Icons.music_note_rounded,
      Icons.album_outlined,
      Icons.person_outline_rounded,
    ],
    selectedIndex: type.index,
    onChanged: (index) => onChanged(_SearchType.values[index]),
  );
}

class _SearchSegments extends StatelessWidget {
  const _SearchSegments({
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.primary = false,
    this.icons,
  });

  final List<String> labels;
  final List<IconData>? icons;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Padding(
      padding: EdgeInsets.fromLTRB(18, primary ? 8 : 4, 18, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow.withValues(alpha: .72),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant.withValues(alpha: .55)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final textSize = MediaQuery.textScalerOf(context).scale(14);
              final stacked =
                  icons != null &&
                  (constraints.maxWidth - (labels.length - 1) * 8) /
                          labels.length <
                      textSize * 3 + 40;
              return Row(
                children: [
                  for (var index = 0; index < labels.length; index++) ...[
                    if (index > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        selected: selectedIndex == index,
                        button: true,
                        child: AnimatedContainer(
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            color: selectedIndex == index
                                ? (primary
                                      ? colors.primaryContainer
                                      : colors.primary)
                                : colors.surface.withValues(alpha: .80),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selectedIndex == index
                                  ? colors.primary.withValues(alpha: .32)
                                  : colors.outlineVariant.withValues(
                                      alpha: .70,
                                    ),
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                AppHaptics.selectionClick();
                                onChanged(index);
                              },
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 10,
                                  ),
                                  child: AnimatedDefaultTextStyle(
                                    duration: duration,
                                    style:
                                        (Theme.of(
                                                  context,
                                                ).textTheme.titleSmall ??
                                                const TextStyle())
                                            .copyWith(
                                              fontSize: 14,
                                              fontWeight: selectedIndex == index
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: selectedIndex == index
                                                  ? (primary
                                                        ? colors
                                                              .onPrimaryContainer
                                                        : colors.onPrimary)
                                                  : colors.onSurfaceVariant,
                                            ),
                                    child: Flex(
                                      direction: stacked
                                          ? Axis.vertical
                                          : Axis.horizontal,
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        if (icons != null) ...[
                                          ExcludeSemantics(
                                            child: Icon(
                                              icons![index],
                                              size: 18,
                                              color: selectedIndex == index
                                                  ? (primary
                                                        ? colors
                                                              .onPrimaryContainer
                                                        : colors.onPrimary)
                                                  : colors.onSurfaceVariant,
                                            ),
                                          ),
                                          SizedBox(
                                            width: stacked ? 0 : 6,
                                            height: stacked ? 4 : 0,
                                          ),
                                        ],
                                        if (stacked)
                                          Text(
                                            labels[index],
                                            textAlign: TextAlign.center,
                                          )
                                        else
                                          Flexible(
                                            child: Text(
                                              labels[index],
                                              textAlign: TextAlign.center,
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
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeepAliveSearchPane extends StatefulWidget {
  const _KeepAliveSearchPane({super.key, required this.child});
  final Widget child;

  @override
  State<_KeepAliveSearchPane> createState() => _KeepAliveSearchPaneState();
}

class _KeepAliveSearchPaneState extends State<_KeepAliveSearchPane>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _SearchMessage extends StatelessWidget {
  const _SearchMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
  });
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 160),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ],
      ),
    ),
  );
}

/// 网易云专辑使用独立详情加载，避免将网易云 ID 传入酷狗接口。
class _NetEaseAlbumPage extends StatefulWidget {
  const _NetEaseAlbumPage({
    required this.api,
    required this.auth,
    required this.player,
    required this.album,
  });
  final MusicApi api;
  final AuthController auth;
  final PlayerController player;
  final ArtistAlbum album;

  @override
  State<_NetEaseAlbumPage> createState() => _NetEaseAlbumPageState();
}

class _NetEaseAlbumPageState extends State<_NetEaseAlbumPage> {
  late Future<List<Song>> _songs;

  @override
  void initState() {
    super.initState();
    _songs = widget.api.netEaseAlbumSongs(widget.album.id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.album.name)),
    body: AdaptiveContentPadding(
      child: Stack(
        children: [
          Positioned.fill(
            child: FutureBuilder<List<Song>>(
              future: _songs,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _SearchMessage(
                    icon: Icons.wifi_off_rounded,
                    title: '专辑暂时无法加载',
                    message: '请检查网络后重试',
                    onRetry: () => setState(() {
                      _songs = widget.api.netEaseAlbumSongs(widget.album.id);
                    }),
                  );
                }
                final songs = snapshot.data ?? const <Song>[];
                if (songs.isEmpty) {
                  return const _SearchMessage(
                    icon: Icons.album_outlined,
                    title: '专辑暂无可用歌曲',
                    message: '可以返回搜索其他专辑',
                  );
                }
                return Column(
                  children: [
                    ListTile(
                      leading: Artwork(
                        url: widget.album.coverUrl,
                        size: 48,
                        borderRadius: 10,
                      ),
                      title: Text(widget.album.authorName ?? '网易云专辑'),
                      subtitle: Text('${songs.length} 首歌曲 · 网易云'),
                    ),
                    Expanded(
                      child: _SearchResults(
                        songs: songs,
                        onPlay: (song) =>
                            widget.player.playSong(song, queue: songs),
                        isLiked: (song) => false,
                        onLikeTap: (_) {},
                        auth: widget.auth,
                        player: widget.player,
                        onViewArtist: (_) {},
                        footer: const SizedBox.shrink(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 10,
            child: MiniPlayer(player: widget.player, auth: widget.auth),
          ),
        ],
      ),
    ),
  );
}

/// 网易云歌手 ID 只交给网易云接口，避免误打开同 ID 的酷狗歌手。
class _NetEaseArtistPage extends StatefulWidget {
  const _NetEaseArtistPage({
    required this.api,
    required this.auth,
    required this.player,
    required this.artist,
  });

  final MusicApi api;
  final AuthController auth;
  final PlayerController player;
  final ArtistRef artist;

  @override
  State<_NetEaseArtistPage> createState() => _NetEaseArtistPageState();
}

class _NetEaseArtistPageState extends State<_NetEaseArtistPage> {
  static const _pageSize = 30;
  final _controller = ScrollController();
  final _songs = <Song>[];
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  int _nextPage = 1;
  int? _total;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    unawaited(_loadMore());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_controller.hasClients &&
        _controller.position.extentAfter < 240 &&
        _error == null) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.netEaseArtistSongPage(
        widget.artist.id,
        page: _nextPage,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      final known = _songs.map((song) => song.hash).toSet();
      final added = result.songs.where((song) => known.add(song.hash)).toList();
      _songs.addAll(added);
      _total = result.totalCount;
      _hasMore =
          added.isNotEmpty &&
          result.rawItemCount >= _pageSize &&
          (_total == null || _nextPage * _pageSize < _total!);
      _nextPage++;
    } catch (_) {
      if (mounted) _error = '歌手歌曲加载失败，请重试';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final footer = Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: _loading
            ? const CircularProgressIndicator()
            : _hasMore
            ? TextButton(onPressed: _loadMore, child: Text(_error ?? '加载更多'))
            : const Text('已经到底了'),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.artist.name)),
      body: AdaptiveContentPadding(
        child: Stack(
          children: [
            Positioned.fill(
              child: Column(
                children: [
                  ListTile(
                    leading: Artwork(
                      url: widget.artist.avatarUrl,
                      size: 52,
                      borderRadius: 26,
                      icon: Icons.person_rounded,
                    ),
                    title: Text(widget.artist.name),
                    subtitle: Text(
                      '网易云歌手${_total == null ? '' : ' · $_total 首歌曲'}',
                    ),
                  ),
                  Expanded(
                    child: _songs.isEmpty
                        ? _loading
                              ? const Center(child: CircularProgressIndicator())
                              : _SearchMessage(
                                  icon: _error == null
                                      ? Icons.music_note_rounded
                                      : Icons.wifi_off_rounded,
                                  title: _error ?? '歌手暂无可用歌曲',
                                  message: _error == null
                                      ? '可以返回搜索其他歌手'
                                      : '检查网络后再试一次',
                                  onRetry: _error == null ? null : _loadMore,
                                )
                        : _SearchResults(
                            songs: _songs,
                            onPlay: (song) => widget.player.playSong(
                              song,
                              queue: List<Song>.of(_songs),
                            ),
                            isLiked: (_) => false,
                            onLikeTap: (_) {},
                            auth: widget.auth,
                            player: widget.player,
                            onViewArtist: (_) {},
                            controller: _controller,
                            footer: footer,
                          ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 10,
              child: MiniPlayer(player: widget.player, auth: widget.auth),
            ),
          ],
        ),
      ),
    );
  }
}

class _HotSearchSkeleton extends StatelessWidget {
  const _HotSearchSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 160),
      children: [
        _SkeletonBlock(height: 22, width: 80),
        const SizedBox(height: 14),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, _) =>
                const _SkeletonBlock(height: 32, width: 72, radius: 16),
          ),
        ),
        const SizedBox(height: 22),
        for (var i = 0; i < 10; i++) ...[
          Padding(
            padding: EdgeInsets.only(bottom: i < 9 ? 10 : 0),
            child: Row(
              children: [
                const _SkeletonBlock(height: 16, width: 22),
                const SizedBox(width: 14),
                const Expanded(child: _SkeletonBlock(height: 16)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SkeletonBlock extends StatefulWidget {
  const _SkeletonBlock({this.height = 16, this.width, this.radius = 4});

  final double height;
  final double? width;
  final double radius;

  @override
  State<_SkeletonBlock> createState() => _SkeletonBlockState();
}

class _SkeletonBlockState extends State<_SkeletonBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _animation = Tween(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final alpha = isDark
            ? .06 + _animation.value * .08
            : .08 + _animation.value * .10;
        return Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}

class _HotSearchPanel extends StatefulWidget {
  const _HotSearchPanel({required this.categories, required this.onTap});

  final List<SearchHotCategory> categories;
  final ValueChanged<String> onTap;

  @override
  State<_HotSearchPanel> createState() => _HotSearchPanelState();
}

class _HotSearchPanelState extends State<_HotSearchPanel> {
  late final PageController _pageController;
  var _page = 0;
  var _pageScrolling = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.categories;
    if (categories.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '热搜',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.zero,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final active = index == _page;
              return _CategoryTab(
                label: categories[index].name,
                active: active,
                onTap: () {
                  _pageScrolling = true;
                  _pageController.animateToPage(
                    index,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollStartNotification) {
                _pageScrolling = true;
              } else if (notification is ScrollEndNotification) {
                final page = (_pageController.page ?? _page.toDouble())
                    .round()
                    .clamp(0, categories.length - 1);
                setState(() {
                  _page = page;
                  _pageScrolling = false;
                });
              }
              return false;
            },
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: (page) {
                if (!_pageScrolling) setState(() => _page = page);
              },
              itemCount: categories.length,
              itemBuilder: (context, index) {
                return _CategoryKeywordList(
                  keywords: categories[index].keywords,
                  onTap: widget.onTap,
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LiquidGlassCapsule(
      isActive: active,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: active
              ? (isDark ? Colors.white : colorScheme.primary)
              : colorScheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CategoryKeywordList extends StatelessWidget {
  const _CategoryKeywordList({required this.keywords, required this.onTap});

  final List<SearchHotKeyword> keywords;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LiquidGlassCard(
      borderRadius: AppRadius.lg,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      enableTouchFlex: false,
      child: ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: keywords.length,
        itemBuilder: (context, index) {
          final item = keywords[index];
          final rank = index + 1;
          return InkWell(
            onTap: () => onTap(item.keyword),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '$rank',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: _rankWeight(rank),
                        color: _rankColor(rank, colorScheme),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.keyword,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (rank <= 3 &&
                      item.reason != null &&
                      item.reason!.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _rankColor(
                          rank,
                          colorScheme,
                        ).withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Text(
                        '热',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: _rankColor(rank, colorScheme),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  FontWeight _rankWeight(int rank) {
    return rank <= 3 ? FontWeight.w900 : FontWeight.w600;
  }

  Color _rankColor(int rank, ColorScheme colorScheme) {
    return switch (rank) {
      1 => const Color(0xFFFF2D55),
      2 => const Color(0xFFFF6B35),
      3 => const Color(0xFFFFB020),
      _ => colorScheme.onSurfaceVariant,
    };
  }
}

class _ArtistResults extends StatelessWidget {
  const _ArtistResults({
    required this.artists,
    required this.onTap,
    required this.controller,
    required this.footer,
  });

  final List<ArtistRef> artists;
  final ValueChanged<ArtistRef> onTap;
  final ScrollController controller;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView.separated(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 160),
      itemCount: artists.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        if (index == artists.length) return footer;
        final artist = artists[index];
        return Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 8,
            ),
            onTap: () => onTap(artist),
            leading: Artwork(
              url: artist.avatarUrl,
              size: 56,
              borderRadius: 28,
              icon: Icons.person_rounded,
            ),
            title: Text(
              artist.name,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('歌手 · 点击查看作品'),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: colors.onSurfaceVariant,
            ),
          ),
        );
      },
    );
  }
}

/// 专辑搜索结果列表。
class _AlbumResults extends StatelessWidget {
  const _AlbumResults({
    required this.albums,
    required this.onTap,
    this.controller,
    required this.footer,
  });

  final Widget footer;
  final List<ArtistAlbum> albums;
  final ValueChanged<ArtistAlbum> onTap;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListView.separated(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 160),
      itemCount: albums.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        if (index == albums.length) return footer;
        final album = albums[index];
        final subtitle = [
          if (album.authorName != null && album.authorName!.isNotEmpty)
            album.authorName!,
          if (album.publishDate != null && album.publishDate!.isNotEmpty)
            album.publishDate!,
        ].join(' · ');
        return InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => onTap(album),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
            child: Row(
              children: [
                Artwork(url: album.coverUrl, size: 58, borderRadius: 8),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MarqueeText(
                        text: album.name,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                                fontSize: 13,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(Icons.chevron_right_rounded, color: colorScheme.outline),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({
    required this.songs,
    required this.onPlay,
    required this.isLiked,
    required this.onLikeTap,
    required this.auth,
    required this.player,
    required this.onViewArtist,
    this.controller,
    required this.footer,
  });

  final Widget footer;
  final List<Song> songs;
  final void Function(Song song) onPlay;
  final bool Function(Song song) isLiked;
  final void Function(Song song) onLikeTap;
  final AuthController auth;
  final PlayerController player;
  final void Function(Song song) onViewArtist;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: auth,
      builder: (context, _) {
        return ListView.separated(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 160),
          itemCount: songs.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 2),
          itemBuilder: (context, index) {
            if (index == songs.length) return footer;
            final song = songs[index];
            final liked = isLiked(song);
            // 其他平台歌曲（如网易云）仅支持播放，不支持收藏等操作
            final isExternal = song.source != SongSource.kugou;
            return AnimatedBuilder(
              animation: player,
              builder: (context, _) {
                final active = player.currentSong?.hash == song.hash;
                final activeColor = colorScheme.primary;
                return InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  onTap: () => onPlay(song),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? activeColor.withValues(alpha: .08)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Row(
                      children: [
                        Stack(
                          children: [
                            SongArtwork(song: song, size: 58, borderRadius: 8),
                            if (active)
                              Positioned(
                                right: 5,
                                bottom: 5,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.surface
                                        .withValues(alpha: .88),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.sm,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: NowPlayingBadge(
                                      active: active,
                                      playing: player.isPlaying,
                                      color: activeColor,
                                      size: 14,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              MarqueeText(
                                text: song.title,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: active ? activeColor : null,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: active
                                          ? activeColor.withValues(alpha: .72)
                                          : colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w500,
                                      fontSize: 13,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (!isExternal)
                          IconButton(
                            onPressed: () => onLikeTap(song),
                            icon: Icon(
                              liked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: liked
                                  ? Colors.redAccent
                                  : colorScheme.outline,
                              size: 27,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (!isExternal)
                          IconButton(
                            tooltip: '更多',
                            onPressed: () {
                              showSongActionSheet(
                                context: context,
                                song: song,
                                actions: [
                                  SongSheetAction(
                                    icon: Icons.queue_music_rounded,
                                    title: '下一首播放',
                                    onTap: () => addSongToQueueWithFeedback(
                                      context: context,
                                      player: player,
                                      song: song,
                                    ),
                                  ),
                                  SongSheetAction(
                                    icon: Icons.playlist_add_rounded,
                                    title: '添加到歌单',
                                    onTap: () => showAddToPlaylistSheet(
                                      context: context,
                                      auth: auth,
                                      song: song,
                                    ),
                                  ),
                                  SongSheetAction(
                                    icon: Icons.person_rounded,
                                    title: '查看歌手',
                                    onTap: () => onViewArtist(song),
                                  ),
                                  SongSheetAction(
                                    icon: Icons.info_outline_rounded,
                                    title: '详细信息',
                                    subtitle: '专辑、发行日期、时长、音源',
                                    onTap: () =>
                                        openSongDetailPage(context, song),
                                  ),
                                  if (player.downloadController != null)
                                    SongSheetAction(
                                      icon:
                                          player.downloadController!
                                              .isDownloaded(song)
                                          ? Icons.download_done_rounded
                                          : Icons.download_rounded,
                                      title:
                                          player.downloadController!
                                              .isDownloaded(song)
                                          ? '已下载'
                                          : '下载',
                                      onTap: () => downloadSongWithFeedback(
                                        downloads: player.downloadController,
                                        song: song,
                                        quality: player.audioQuality,
                                      ),
                                    ),
                                ],
                              );
                            },
                            icon: const Icon(Icons.more_horiz_rounded),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (isExternal)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.outlineVariant.withValues(
                                  alpha: .5,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.xs,
                                ),
                              ),
                              child: Text(
                                song.source == SongSource.netease
                                    ? '网易云'
                                    : '外部',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults({required this.keyword, required this.type});
  final String keyword;
  final _SearchType type;

  @override
  Widget build(BuildContext context) => _SearchMessage(
    icon: Icons.search_off_rounded,
    title:
        '没有找到「$keyword」相关${switch (type) {
          _SearchType.song => '歌曲',
          _SearchType.album => '专辑',
          _SearchType.artist => '歌手',
        }}',
    message: '换个关键词试试',
  );
}

/// 搜索历史标签 Chip。
///
/// 左侧为关键词，右侧带一个删除小图标；整体可点击触发搜索。
class _HistoryChip extends StatelessWidget {
  const _HistoryChip({
    required this.keyword,
    required this.onTap,
    required this.onDelete,
  });

  final String keyword;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LiquidGlassCapsule(
      onTap: onTap,
      padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6, right: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            keyword,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDelete,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CarHotSearchColumn extends StatelessWidget {
  const _CarHotSearchColumn({required this.category, required this.onTap});

  final SearchHotCategory category;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          category.name,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: math.min(6, category.keywords.length),
          itemBuilder: (context, index) {
            final item = category.keywords[index];
            final rank = index + 1;
            return InkWell(
              onTap: () => onTap(item.keyword),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '$rank',
                        style: TextStyle(
                          fontWeight: rank <= 3
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: rank <= 3
                              ? Colors.redAccent
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        item.keyword,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
