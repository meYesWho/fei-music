import 'dart:async';
import 'package:flutter/material.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../services/audiobook_service.dart';
import 'audiobook_page.dart';
import 'audiobook_widgets.dart';

class AudiobookLibraryPage extends StatefulWidget {
  const AudiobookLibraryPage({
    super.key,
    required this.service,
    required this.player,
    required this.auth,
  });
  final AudiobookService service;
  final PlayerController player;
  final AuthController auth;
  @override
  State<AudiobookLibraryPage> createState() => _AudiobookLibraryPageState();
}

class _AudiobookLibraryPageState extends State<AudiobookLibraryPage> {
  final _scroll = ScrollController();
  final _books = <Audiobook>[];
  List<AudiobookTag> _tags = [];
  int _tag = 906,
      _sort = 0,
      _gender = 0,
      _status = 0,
      _page = 0,
      _generation = 0;
  bool _loading = false, _hasMore = true, _tagsLoading = false;
  String? _error, _tagError;
  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(_loadTags());
    unawaited(_reload());
  }

  @override
  void dispose() {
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

  Future<void> _loadTags() async {
    setState(() {
      _tagsLoading = true;
      _tagError = null;
    });
    try {
      final tags = await widget.service.tags();
      if (mounted) setState(() => _tags = tags);
    } catch (_) {
      if (mounted) setState(() => _tagError = '分类加载失败');
    } finally {
      if (mounted) setState(() => _tagsLoading = false);
    }
  }

  Future<void> _reload() async {
    _generation++;
    setState(() {
      _books.clear();
      _page = 0;
      _loading = false;
      _hasMore = true;
      _error = null;
    });
    await _load();
  }

  Future<void> _load() async {
    if (_loading || !_hasMore) return;
    final generation = _generation;
    final page = _page + 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.service.freeLibrary(
        tagId: _tag,
        sort: _sort,
        gender: _gender,
        status: _status,
        page: page,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final ids = _books.map((b) => b.id).toSet();
        _books.addAll(result.books.where((b) => ids.add(b.id)));
        _page = page;
        _hasMore = result.hasMore;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _error = '免费听书库加载失败，请重试');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  /// 从底部弹出单选项，选中后重新加载列表。
  Future<void> _pickOption({
    required String title,
    required int current,
    required List<(int, String)> options,
    required ValueChanged<int> onPick,
  }) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * .72,
      ),
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text(
                  title,
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final option = options[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      selected: option.$1 == current,
                      title: Text(
                        option.$2,
                        style: const TextStyle(fontSize: 14),
                      ),
                      trailing: option.$1 == current
                          ? Icon(Icons.check_rounded, color: scheme.primary)
                          : null,
                      onTap: () => Navigator.of(sheetContext).pop(option.$1),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || picked == current || !mounted) return;
    setState(() => onPick(picked));
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final tagOptions = <(int, String)>[
      (906, '全部'),
      ...{
        for (final t in _tags)
          if (t.id != 906) t.id: t.name,
      }.entries.map((t) => (t.key, t.value)),
    ];
    const sortOptions = <(int, String)>[(0, '默认'), (1, '播放量'), (2, '更新时间')];
    const genderOptions = <(int, String)>[(0, '不限'), (1, '男频'), (2, '女频')];
    const statusOptions = <(int, String)>[(0, '全部'), (1, '连载'), (2, '完结')];

    String labelOf(List<(int, String)> options, int value) {
      for (final option in options) {
        if (option.$1 == value) return option.$2;
      }
      return options.first.$2;
    }

    return AudiobookScaffold(
      title: '免费听书库',
      player: widget.player,
      auth: widget.auth,
      child: RefreshIndicator(
        onRefresh: _reload,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    child: Row(
                      children: [
                        _FilterPill(
                          icon: Icons.grid_view_rounded,
                          label: labelOf(tagOptions, _tag),
                          active: _tag != 906,
                          onTap: () => _pickOption(
                            title: '选择分类',
                            current: _tag,
                            options: tagOptions,
                            onPick: (value) => _tag = value,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          icon: Icons.swap_vert_rounded,
                          label: labelOf(sortOptions, _sort),
                          active: _sort != 0,
                          onTap: () => _pickOption(
                            title: '排序方式',
                            current: _sort,
                            options: sortOptions,
                            onPick: (value) => _sort = value,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          icon: Icons.people_alt_outlined,
                          label: labelOf(genderOptions, _gender),
                          active: _gender != 0,
                          onTap: () => _pickOption(
                            title: '频道',
                            current: _gender,
                            options: genderOptions,
                            onPick: (value) => _gender = value,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          icon: Icons.bookmark_border_rounded,
                          label: labelOf(statusOptions, _status),
                          active: _status != 0,
                          onTap: () => _pickOption(
                            title: '连载状态',
                            current: _status,
                            options: statusOptions,
                            onPick: (value) => _status = value,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_tagsLoading)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 2, 16, 2),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  if (_tagError != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: TextButton(
                        onPressed: _loadTags,
                        child: Text('$_tagError · 重试'),
                      ),
                    ),
                  const SizedBox(height: 2),
                ],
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
                  onLoad: _load,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 顶部筛选胶囊：实心填充 + 描边，选中态用主色压重，默认态也保持清晰轮廓。
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = active ? scheme.onPrimary : scheme.onSurface;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: active
            ? const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        color: active ? scheme.primary : scheme.surfaceContainerHighest,
        shape: StadiumBorder(
          side: BorderSide(
            color: active
                ? scheme.primary
                : scheme.outline.withValues(alpha: .8),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: foreground),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.expand_more_rounded,
                  size: 17,
                  color: foreground.withValues(alpha: .75),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
