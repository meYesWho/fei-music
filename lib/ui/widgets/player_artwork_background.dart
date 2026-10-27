import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../controllers/theme_controller.dart';
import '../../models/music_models.dart';
import '../../services/cover_service.dart';
import 'retryable_network_image.dart';

/// Shared song-cover backdrop for the full player and the car lyric panel.
class PlayerArtworkBackground extends StatefulWidget {
  const PlayerArtworkBackground({super.key, required this.song});

  final Song? song;

  @override
  State<PlayerArtworkBackground> createState() =>
      _PlayerArtworkBackgroundState();
}

class _PlayerArtworkBackgroundState extends State<PlayerArtworkBackground> {
  /// 背景封面：自带封面按 360px 取图；缺封面时由 CoverService 补取后刷新。
  String? _coverUrl;

  @override
  void initState() {
    super.initState();
    _coverUrl = widget.song?.coverUrl;
    unawaited(_resolveCover());
  }

  Future<void> _resolveCover() async {
    if (_coverUrl != null && _coverUrl!.isNotEmpty) return;
    final song = widget.song;
    if (song == null) return;
    final url = await CoverService.instance.resolve(song);
    if (!mounted || url == null || url.isEmpty) return;
    if (widget.song?.hash != song.hash || widget.song?.id != song.id) return;
    setState(() => _coverUrl = url);
  }

  @override
  void didUpdateWidget(covariant PlayerArtworkBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song?.hash != widget.song?.hash ||
        oldWidget.song?.id != widget.song?.id ||
        oldWidget.song?.coverUrl != widget.song?.coverUrl) {
      _coverUrl = widget.song?.coverUrl;
      unawaited(_resolveCover());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => _buildBackground(context),
    );
  }

  Widget _buildBackground(BuildContext context) {
    final coverUrl = _coverUrl;
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 始终显示渐变兜底背景，避免封面加载期间出现纯黑背景
            const _PlayerFallbackBackground(),
            if (coverUrl != null)
              ClipRect(
                child: ThemeController.instance.liquidGlassEnabled
                    ? ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: RetryableNetworkImage(
                          url: coverUrl,
                          cacheWidth: 720,
                          cacheHeight: 720,
                        ),
                      )
                    : RetryableNetworkImage(
                        url: coverUrl,
                        cacheWidth: 720,
                        cacheHeight: 720,
                      ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: .32),
                    Colors.black.withValues(alpha: .56),
                    Colors.black.withValues(alpha: .82),
                  ],
                ),
              ),
            ),
            ColoredBox(color: Colors.black.withValues(alpha: .12)),
          ],
        ),
      ),
    );
  }
}

class _PlayerFallbackBackground extends StatelessWidget {
  const _PlayerFallbackBackground();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF153D35), Color(0xFF061219), Color(0xFF2C1320)],
        ),
      ),
    );
  }
}
