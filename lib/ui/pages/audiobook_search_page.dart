import 'dart:async';
import 'package:flutter/material.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../services/audiobook_service.dart';
import 'audiobook_page.dart';
import 'audiobook_widgets.dart';

class AudiobookSearchPage extends StatefulWidget {
  const AudiobookSearchPage({
    super.key,
    required this.service,
    required this.player,
    required this.auth,
  });
  final AudiobookService service;
  final PlayerController player;
  final AuthController auth;
  @override
  State<AudiobookSearchPage> createState() => _AudiobookSearchPageState();
}

class _AudiobookSearchPageState extends State<AudiobookSearchPage> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _books = <Audiobook>[];
  Timer? _debounce;
  int _generation = 0, _page = 0;
  String _keyword = '';
  String? _error;
  bool _loading = false, _hasMore = false;
  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 400 &&
        !_loading &&
        _hasMore &&
        _error == null) {
      unawaited(_load());
    }
  }

  void _changed(String value) {
    _debounce?.cancel();
    // Invalidate immediately: an old response must never appear while typing.
    _generation++;
    setState(() {
      _loading = false;
      _error = null;
      _books.clear();
      _hasMore = false;
      _keyword = value.trim();
      _page = 0;
    });
    if (_keyword.isNotEmpty) {
      _debounce = Timer(const Duration(milliseconds: 350), _submit);
    }
  }

  void _submit() {
    _debounce?.cancel();
    _generation++;
    setState(() {
      _keyword = _query.text.trim();
      _page = 0;
      _books.clear();
      _error = null;
      _loading = false;
      _hasMore = _keyword.isNotEmpty;
    });
    if (_keyword.isNotEmpty) unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading || !_hasMore) return;
    final generation = _generation, page = _page + 1;
    final keyword = _keyword;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.service.search(keyword, page: page);
      if (!mounted || generation != _generation) return;
      setState(() {
        final ids = _books.map((b) => b.id).toSet();
        _books.addAll(result.books.where((b) => ids.add(b.id)));
        _page = page;
        _hasMore = result.hasMore;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _error = '搜索失败，请重试');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AudiobookScaffold(
    title: '搜索有声书',
    player: widget.player,
    auth: widget.auth,
    child: CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(
            child: TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _changed,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: '搜索书名、作者',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空搜索',
                        onPressed: () {
                          _query.clear();
                          _changed('');
                        },
                        icon: const Icon(Icons.clear_rounded),
                      ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: _books.length,
            itemBuilder: (context, i) => AudiobookTile(
              book: _books[i],
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AudiobookChaptersPage(
                    book: _books[i],
                    service: widget.service,
                    player: widget.player,
                    auth: widget.auth,
                  ),
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 140),
          sliver: SliverToBoxAdapter(
            child: AudiobookLoadState(
              loading: _loading,
              error: _error,
              hasMore: _hasMore,
              empty: _books.isEmpty,
              emptyMessage: _keyword.isEmpty ? '输入书名或作者，发现想听的故事' : '没有找到相关有声书',
              onLoad: _load,
            ),
          ),
        ),
      ],
    ),
  );
}
