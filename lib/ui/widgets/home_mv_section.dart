import 'dart:async';
import 'package:flutter/material.dart';

import '../../services/mv_service.dart';
import 'retryable_network_image.dart';
import 'home_feature_card.dart';

class HomeMvSection extends StatefulWidget {
  const HomeMvSection({
    super.key,
    this.portrait = false,
    required this.service,
    required this.onMore,
    required this.onPlay,
  });
  final bool portrait;
  final MvService service;
  final VoidCallback onMore;
  final Future<void> Function(MusicVideo) onPlay;
  @override
  State<HomeMvSection> createState() => HomeMvSectionState();
}

class HomeMvSectionState extends State<HomeMvSection> {
  List<MusicVideo> _videos = const [];
  bool _loading = false;
  bool _failed = false;
  String? _opening;
  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  Future<void> refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final videos = await widget.service.featured();
      if (mounted) setState(() => _videos = videos);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _play(MusicVideo video) async {
    if (_opening != null) return;
    setState(() => _opening = video.key);
    try {
      await widget.onPlay(video);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Widget _buildPortrait(BuildContext context) => HomeFeatureCard(
    title: '精选 MV',
    subtitle: '发现好音乐',
    imageUrl: _videos.isEmpty ? null : _videos.first.coverUrl,
    artworkIcon: Icons.smart_display_rounded,
    actionIcon: Icons.chevron_right_rounded,
    onTap: widget.onMore,
  );

  @override
  Widget build(BuildContext context) {
    if (widget.portrait) return _buildPortrait(context);
    final theme = Theme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final railHeight =
        81 + textScaler.scale(12) * 2.6 + textScaler.scale(10) * 1.4 + 12;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '精选 MV',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onMore,
                  style: TextButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  child: const Text('更多'),
                ),
              ],
            ),
          ),
          if (_videos.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: _loading
                  ? const SizedBox(
                      height: 48,
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Text(
                            _failed ? '精选 MV 暂时无法加载' : '暂时没有找到精选 MV',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        TextButton(onPressed: refresh, child: const Text('重试')),
                      ],
                    ),
            )
          else ...[
            if (_failed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Expanded(child: Text('暂时无法更新 MV')),
                    TextButton(onPressed: refresh, child: const Text('重试')),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              height: railHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _videos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final video = _videos[index];
                  final opening = _opening == video.key;
                  return SizedBox(
                    width: 144,
                    child: Semantics(
                      button: true,
                      label: '播放 MV：${video.title}，${video.artist}',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: _opening == null ? () => _play(video) : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      ColoredBox(
                                        color: theme
                                            .colorScheme
                                            .surfaceContainerHighest,
                                      ),
                                      if (video.coverUrl != null)
                                        RetryableNetworkImage(
                                          url: video.coverUrl!,
                                          cacheWidth: 288,
                                        ),
                                      const DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Colors.transparent,
                                              Color(0x66000000),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Center(
                                        child: opening
                                            ? const SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.play_circle_fill_rounded,
                                                size: 28,
                                                color: Colors.white,
                                              ),
                                      ),
                                      const Positioned(
                                        right: 8,
                                        bottom: 6,
                                        child: Text(
                                          'MV',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                video.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 12,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                video.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 10,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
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
