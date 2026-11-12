import 'package:flutter/material.dart';

import '../../services/mv_service.dart';
import '../widgets/artwork.dart';
import '../widgets/mv_playback.dart';

class MvPage extends StatefulWidget {
  const MvPage({
    super.key,
    required this.service,
    this.initialKeywords = '',
    this.onBeforePlay,
  });

  final MvService service;
  final String initialKeywords;
  final Future<void> Function()? onBeforePlay;

  @override
  State<MvPage> createState() => _MvPageState();
}

class _MvPageState extends State<MvPage> {
  late final TextEditingController _search;
  final _items = <MusicVideo>[];
  String _keywords = '';
  String? _error;
  String? _opening;
  bool _loading = false;
  bool _hasMore = false;
  int _page = 1;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: widget.initialKeywords);
    _load(
      keywords: widget.initialKeywords.trim().isEmpty
          ? '周杰伦'
          : widget.initialKeywords.trim(),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({String? keywords, bool more = false}) async {
    final request = ++_request;
    final query = keywords ?? _keywords;
    final page = more ? _page + 1 : 1;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _keywords = query;
        _items.clear();
        _hasMore = false;
      }
    });
    try {
      final result = await widget.service.search(query, page: page);
      if (!mounted || request != _request) return;
      setState(() {
        final keys = _items.map((item) => item.key).toSet();
        _items.addAll(result.items.where((item) => keys.add(item.key)));
        _hasMore = result.hasMore;
        _page = page;
      });
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _error = '暂时无法加载 MV，请重试');
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _submit(String value) {
    final keywords = value.trim();
    if (keywords.isEmpty) return;
    FocusScope.of(context).unfocus();
    _load(keywords: keywords);
  }

  Future<void> _play(MusicVideo video) async {
    if (_opening != null) return;
    setState(() => _opening = video.key);
    try {
      await playMusicVideo(
        context: context,
        service: widget.service,
        video: video,
        onBeforePlay: widget.onBeforePlay,
        isActive: () => mounted,
      );
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('MV')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: _submit,
                decoration: InputDecoration(
                  labelText: '搜索 MV',
                  hintText: '输入歌曲或歌手',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    tooltip: '搜索 MV',
                    onPressed: () => _submit(_search.text),
                    icon: const Icon(Icons.arrow_forward_rounded),
                  ),
                  // 边框/底色走全局 inputDecorationTheme，与其它页面一致。
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  for (final artist in ['周杰伦', '邓紫棋', '陈奕迅', '林俊杰'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _MvKeywordChip(
                        label: artist,
                        selected: _keywords == artist,
                        onTap: () {
                          _search.text = artist;
                          _submit(artist);
                        },
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '$_keywords · 在外部播放器或浏览器播放',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: _items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.video_library_outlined, size: 48),
                            const SizedBox(height: 16),
                            Text(
                              _error ??
                                  (_loading ? '正在查找 MV…' : '没有找到相关 MV，换个关键词试试'),
                            ),
                            if (_error != null)
                              TextButton(
                                onPressed: () => _load(),
                                child: const Text('重试'),
                              ),
                            if (!_loading && _error == null && _hasMore)
                              TextButton(
                                onPressed: () => _load(more: true),
                                child: const Text('继续查找'),
                              ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _items.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index == _items.length) {
                          return Center(
                            child: _error != null
                                ? TextButton(
                                    onPressed: _loading
                                        ? null
                                        : () => _load(more: true),
                                    child: Text('$_error · 重试'),
                                  )
                                : _hasMore
                                ? TextButton(
                                    onPressed: _loading
                                        ? null
                                        : () => _load(more: true),
                                    child: const Text('加载更多 MV'),
                                  )
                                : const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Text('已显示全部相关 MV'),
                                  ),
                          );
                        }
                        final video = _items[index];
                        final opening = _opening == video.key;
                        return DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: colors.outlineVariant.withValues(alpha: .5),
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _opening == null ? () => _play(video) : null,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  Artwork(
                                    url: video.coverUrl,
                                    size: 68,
                                    icon: Icons.video_library_rounded,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          video.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          video.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            if (opening)
                                              const SizedBox(
                                                width: 14,
                                                height: 14,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            else
                                              Icon(
                                                Icons.play_circle_rounded,
                                                size: 17,
                                                color: colors.primary,
                                              ),
                                            const SizedBox(width: 5),
                                            Text(
                                              opening ? '正在打开…' : '播放 MV',
                                              style: TextStyle(
                                                color: colors.primary,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// MV 关键词胶囊：选中态用主题色实底，与全局分段控件/分类标签风格一致。
class _MvKeywordChip extends StatelessWidget {
  const _MvKeywordChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? colors.primary : colors.surfaceContainerHigh,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? colors.primary
              : colors.outlineVariant.withValues(alpha: .6),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? colors.onPrimary : colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
