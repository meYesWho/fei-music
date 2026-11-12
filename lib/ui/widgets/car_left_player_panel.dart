import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../models/music_models.dart';
import '../pages/search_page.dart';
import 'car_panel_lyrics.dart';
import 'mv_playback.dart';
import 'song_action_sheets.dart';
import 'marquee_text.dart';
import 'playback_queue_sheet.dart';
import 'player_artwork_background.dart';
import 'lumiere_stage_scene.dart';
import 'toast.dart';

/// A compact lyric player; the shell owns the panel width and placement.
class CarLeftPlayerPanel extends StatelessWidget {
  const CarLeftPlayerPanel({
    super.key,
    required this.player,
    required this.auth,
    required this.onOpenPlayer,
    this.width,
  });

  final PlayerController player;
  final AuthController auth;
  final VoidCallback onOpenPlayer;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final colors = ColorScheme.dark(
      primary: Colors.white,
      onPrimary: Colors.black,
      surface: const Color(0xFF101215),
      onSurface: Colors.white,
      onSurfaceVariant: Colors.white.withValues(alpha: .72),
      surfaceContainerHighest: Colors.white.withValues(alpha: .14),
    );
    return Theme(
      data: base.copyWith(
        brightness: Brightness.dark,
        colorScheme: colors,
        textTheme: base.textTheme.apply(
          bodyColor: colors.onSurface,
          displayColor: colors.onSurface,
        ),
        iconTheme: base.iconTheme.copyWith(color: colors.onSurface),
      ),
      child: Builder(builder: _buildPanel),
    );
  }

  Widget _buildPanel(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return SizedBox(
      width: width ?? (MediaQuery.sizeOf(context).width < 960 ? 320 : 380),
      child: Material(
        color: colorScheme.surface,
        clipBehavior: Clip.hardEdge,
        child: LumiereStageScope(
          player: player,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ListenableBuilder(
                listenable: player,
                builder: (context, _) => PlayerArtworkBackground(
                  song: player.currentSong,
                  drawLightEnabled: player.drawLightLyricsEnabled,
                  isPlaying: player.isPlaying && !player.isScrubbing,
                ),
              ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isSmallScreen = constraints.maxWidth < 340;
                    final panelPadding = isSmallScreen ? 12.0 : 20.0;
                    final controlsPadding = isSmallScreen ? 8.0 : 12.0;
                    final stackControls =
                        constraints.maxWidth -
                            panelPadding * 2 -
                            controlsPadding * 2 <
                        248;
                    final controlsHeight = stackControls ? 116.0 : 68.0;
                    final buttonMinWidth = 48.0;
                    final playBtnSize = 56.0;
                    final playIconSize = 34.0;
                    final textScaler = MediaQuery.textScalerOf(context);
                    final titleStyle = theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    );
                    final artistStyle = theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    );
                    final metadataHeight = math.max(
                      56.0,
                      _lineHeight(context, titleStyle) +
                          4 +
                          _lineHeight(context, artistStyle),
                    );
                    // Reserve only the actual dock height so landscape windows keep
                    // playback controls at the bottom; lyrics take all spare space.
                    final minimumHeight =
                        metadataHeight +
                        48 +
                        2 +
                        textScaler.scale(11) * 1.5 +
                        controlsHeight +
                        48 +
                        28;
                    final contentHeight = math.max(
                      constraints.maxHeight,
                      minimumHeight,
                    );
                    return AnimatedBuilder(
                      animation: Listenable.merge([player, auth]),
                      builder: (context, _) {
                        final song = player.currentSong;
                        if (song == null) {
                          return const Center(child: Text('暂无播放歌曲'));
                        }
                        final liked = auth.isLiked(song);
                        final isKugou = song.source == SongSource.kugou;
                        final content = SizedBox(
                          height: contentHeight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              GestureDetector(
                                key: const ValueKey('car-player-information'),
                                behavior: HitTestBehavior.opaque,
                                onTap: onOpenPlayer,
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    panelPadding,
                                    8,
                                    panelPadding,
                                    4,
                                  ),
                                  child: SizedBox(
                                    height: metadataHeight,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              MarqueeText(
                                                text: song.title,
                                                style: titleStyle,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                song.artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: artistStyle,
                                              ),
                                            ],
                                          ),
                                        ),
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {},
                                          child: IconButton(
                                            key: const ValueKey(
                                              'car-player-favorite',
                                            ),
                                            tooltip: liked ? '取消收藏' : '收藏',
                                            onPressed:
                                                song.source == SongSource.kugou
                                                ? () =>
                                                      toggleSongLikeWithFeedback(
                                                        auth: auth,
                                                        song: song,
                                                      )
                                                : null,
                                            icon: Icon(
                                              liked
                                                  ? Icons.favorite_rounded
                                                  : Icons
                                                        .favorite_border_rounded,
                                              color: liked
                                                  ? Colors.redAccent
                                                  : colorScheme
                                                        .onSurfaceVariant,
                                              size: 26,
                                            ),
                                          ),
                                        ),
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {},
                                          child: _CarMvButton(
                                            player: player,
                                            enabled: isKugou,
                                          ),
                                        ),
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {},
                                          child: _CarKaraokeButton(
                                            player: player,
                                            enabled: isKugou,
                                          ),
                                        ),
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {},
                                          child: IconButton(
                                            key: const ValueKey(
                                              'car-player-search',
                                            ),
                                            tooltip: '搜索歌曲',
                                            onPressed: () =>
                                                _openSearch(context),
                                            icon: Icon(
                                              Icons.search_rounded,
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              size: 26,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  key: const ValueKey('car-player-lyrics'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: onOpenPlayer,
                                  child: IgnorePointer(
                                    child: RepaintBoundary(
                                      child: CarPanelLyrics(
                                        key: ValueKey(song.hash),
                                        player: player,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: panelPadding,
                                ),
                                child: ListenableBuilder(
                                  listenable: Listenable.merge([
                                    player,
                                    player.positionNotifier,
                                  ]),
                                  builder: (context, _) {
                                    final position =
                                        player.positionNotifier.value;
                                    final duration = player.duration;
                                    final max = duration.inMilliseconds <= 0
                                        ? 1.0
                                        : duration.inMilliseconds.toDouble();
                                    final value = position.inMilliseconds
                                        .clamp(0, max.toInt())
                                        .toDouble();

                                    return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SliderTheme(
                                          data: SliderTheme.of(context).copyWith(
                                            trackHeight: 3,
                                            thumbShape:
                                                const RoundSliderThumbShape(
                                                  enabledThumbRadius: 5,
                                                ),
                                            overlayShape:
                                                const RoundSliderOverlayShape(
                                                  overlayRadius: 10,
                                                ),
                                            activeTrackColor:
                                                colorScheme.primary,
                                            inactiveTrackColor: isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.16,
                                                  )
                                                : Colors.black.withValues(
                                                    alpha: 0.08,
                                                  ),
                                            thumbColor: colorScheme.primary,
                                          ),
                                          child: SizedBox(
                                            height: 48,
                                            child: Slider(
                                              value: value,
                                              max: max,
                                              onChanged: (val) =>
                                                  player.previewSeek(
                                                    Duration(
                                                      milliseconds: val.round(),
                                                    ),
                                                  ),
                                              onChangeEnd: (val) => player.seek(
                                                Duration(
                                                  milliseconds: val.round(),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              _formatDuration(position),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            Text(
                                              _formatDuration(duration),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 8),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: panelPadding,
                                ),
                                child: Container(
                                  key: const ValueKey('car-player-controls'),
                                  height: controlsHeight,
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(40),
                                  ),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: controlsPadding,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          if (!stackControls)
                                            // Loop mode
                                            IconButton(
                                              padding: EdgeInsets.zero,
                                              constraints: BoxConstraints(
                                                minWidth: buttonMinWidth,
                                                minHeight: buttonMinWidth,
                                              ),
                                              icon: Icon(
                                                _getPlaybackModeIcon(
                                                  player.playbackMode,
                                                ),
                                                size: isSmallScreen ? 24 : 28,
                                                color: colorScheme.onSurface,
                                              ),
                                              tooltip: '播放模式',
                                              onPressed:
                                                  player.cyclePlaybackMode,
                                            ),
                                          // Prev
                                          IconButton(
                                            padding: EdgeInsets.zero,
                                            constraints: BoxConstraints(
                                              minWidth: buttonMinWidth,
                                              minHeight: buttonMinWidth,
                                            ),
                                            tooltip: '上一首',
                                            icon: Icon(
                                              Icons.skip_previous_rounded,
                                              size: isSmallScreen ? 30 : 36,
                                              color: colorScheme.onSurface,
                                            ),
                                            onPressed: player.isPreparing
                                                ? null
                                                : player.previous,
                                          ),
                                          // Play/Pause (large circle/white or themed)
                                          Container(
                                            width: playBtnSize,
                                            height: playBtnSize,
                                            decoration: BoxDecoration(
                                              color: colorScheme.primary,
                                              shape: BoxShape.circle,
                                            ),
                                            child: IconButton(
                                              padding: EdgeInsets.zero,
                                              tooltip: player.isPlaying
                                                  ? '暂停'
                                                  : '播放',
                                              icon: Icon(
                                                player.isPlaying
                                                    ? Icons.pause_rounded
                                                    : Icons.play_arrow_rounded,
                                                color: colorScheme.onPrimary,
                                                size: playIconSize,
                                              ),
                                              onPressed: player.isPreparing
                                                  ? null
                                                  : player.togglePlay,
                                            ),
                                          ),
                                          // Next
                                          IconButton(
                                            padding: EdgeInsets.zero,
                                            constraints: BoxConstraints(
                                              minWidth: buttonMinWidth,
                                              minHeight: buttonMinWidth,
                                            ),
                                            tooltip: '下一首',
                                            icon: Icon(
                                              Icons.skip_next_rounded,
                                              size: isSmallScreen ? 30 : 36,
                                              color: colorScheme.onSurface,
                                            ),
                                            onPressed: player.isPreparing
                                                ? null
                                                : player.next,
                                          ),
                                          if (!stackControls)
                                            // Queue
                                            IconButton(
                                              padding: EdgeInsets.zero,
                                              constraints: BoxConstraints(
                                                minWidth: buttonMinWidth,
                                                minHeight: buttonMinWidth,
                                              ),
                                              tooltip: '播放队列',
                                              icon: Icon(
                                                Icons.queue_music_rounded,
                                                size: isSmallScreen ? 24 : 28,
                                                color: colorScheme.onSurface,
                                              ),
                                              onPressed: () =>
                                                  _showQueue(context),
                                            ),
                                        ],
                                      ),
                                      if (stackControls)
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceEvenly,
                                          children: [
                                            // Loop mode
                                            IconButton(
                                              padding: EdgeInsets.zero,
                                              constraints: BoxConstraints(
                                                minWidth: buttonMinWidth,
                                                minHeight: buttonMinWidth,
                                              ),
                                              icon: Icon(
                                                _getPlaybackModeIcon(
                                                  player.playbackMode,
                                                ),
                                                size: isSmallScreen ? 24 : 28,
                                                color: colorScheme.onSurface,
                                              ),
                                              tooltip: '播放模式',
                                              onPressed:
                                                  player.cyclePlaybackMode,
                                            ),
                                            // Queue
                                            IconButton(
                                              padding: EdgeInsets.zero,
                                              constraints: BoxConstraints(
                                                minWidth: buttonMinWidth,
                                                minHeight: buttonMinWidth,
                                              ),
                                              tooltip: '播放队列',
                                              icon: Icon(
                                                Icons.queue_music_rounded,
                                                size: isSmallScreen ? 24 : 28,
                                                color: colorScheme.onSurface,
                                              ),
                                              onPressed: () =>
                                                  _showQueue(context),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        );
                        return constraints.maxHeight < minimumHeight
                            ? SingleChildScrollView(
                                reverse: true,
                                child: content,
                              )
                            : content;
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _lineHeight(BuildContext context, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(
        text: 'Ag歌曲',
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return height;
  }

  IconData _getPlaybackModeIcon(PlaybackMode mode) {
    return switch (mode) {
      PlaybackMode.playlistLoop => Icons.repeat_rounded,
      PlaybackMode.shuffle => Icons.shuffle_rounded,
      PlaybackMode.singleLoop => Icons.repeat_one_rounded,
    };
  }

  void _openSearch(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchPage(api: player.api, auth: auth, player: player),
      ),
    );
  }

  void _showQueue(BuildContext context) {
    showPlaybackQueuePanel(
      context: context,
      player: player,
      showClearAction: true,
    );
  }

  String _formatDuration(Duration d) {
    if (d == Duration.zero) return '00:00';
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

/// 车机面板顶部的 MV 入口，徽标样式与播放页进度条上的 MV 按钮保持一致。
/// 拉取 MV 期间有本地 loading 态，故为 StatefulWidget。
class _CarMvButton extends StatefulWidget {
  const _CarMvButton({required this.player, required this.enabled});

  final PlayerController player;
  final bool enabled;

  @override
  State<_CarMvButton> createState() => _CarMvButtonState();
}

class _CarMvButtonState extends State<_CarMvButton> {
  bool _loading = false;

  Future<void> _open() async {
    final player = widget.player;
    final song = player.currentSong;
    if (song == null || song.source != SongSource.kugou) {
      Toast.show('当前歌曲暂无 MV');
      return;
    }
    setState(() => _loading = true);
    try {
      final video = await player.api.mv.forSong(song);
      if (!mounted) return;
      if (video == null) {
        Toast.show('当前歌曲暂无 MV');
        return;
      }
      await playMusicVideo(
        context: context,
        service: player.api.mv,
        video: video,
        onBeforePlay: player.pause,
        isActive: () => context.mounted,
      );
    } catch (_) {
      Toast.show('MV 打开失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: 30,
      height: 19,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: Colors.white.withValues(alpha: .58),
          width: 1.1,
        ),
      ),
      child: Text(
        'MV',
        style: TextStyle(
          fontSize: 10,
          height: 1,
          fontWeight: FontWeight.w800,
          letterSpacing: .5,
          color: Colors.white.withValues(alpha: .90),
        ),
      ),
    );
    return IconButton(
      key: const ValueKey('car-player-mv'),
      tooltip: '播放 MV',
      constraints: const BoxConstraints.tightFor(width: 40, height: 44),
      padding: EdgeInsets.zero,
      onPressed: !widget.enabled || _loading ? null : _open,
      icon: _loading
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Opacity(
              opacity: widget.enabled ? 1 : .45,
              child: badge,
            ),
    );
  }
}

/// 车机面板顶部的 K歌（伴奏）入口，胶囊样式与播放页海报操作区一致。
/// 伴奏匹配中的 loading 直接来自 player（外层 AnimatedBuilder 已监听），
/// 因此无需本地状态。
class _CarKaraokeButton extends StatelessWidget {
  const _CarKaraokeButton({required this.player, required this.enabled});

  final PlayerController player;
  final bool enabled;

  Future<void> _toggle(BuildContext context) async {
    final song = player.currentSong;
    if (song == null || song.source != SongSource.kugou) {
      Toast.show('当前歌曲暂不支持 K歌');
      return;
    }
    final switched = await player.toggleAccompaniment();
    if (!context.mounted || !identical(player.currentSong, song)) return;
    if (switched) {
      Toast.show(player.isAccompaniment ? '已开启K歌' : '已关闭K歌');
    } else {
      final error = player.errorMessage;
      if (error != null) {
        Toast.error(error);
      } else {
        Toast.show('当前歌曲暂无可用伴奏');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final active = player.isAccompaniment;
    final matching = player.isMatchingAccompaniment;
    final capsule = Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active
            ? colorScheme.primary
            : Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: active
              ? colorScheme.primary
              : Colors.white.withValues(alpha: .58),
          width: 1.1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.mic_rounded,
            size: 14,
            color: Colors.white.withValues(alpha: .92),
          ),
          const SizedBox(width: 3),
          Text(
            'K',
            style: TextStyle(
              fontSize: 11,
              height: 1,
              fontWeight: FontWeight.w800,
              letterSpacing: .3,
              color: Colors.white.withValues(alpha: .95),
            ),
          ),
        ],
      ),
    );
    return IconButton(
      key: const ValueKey('car-player-karaoke'),
      tooltip: active ? '切回原唱' : '播放伴奏',
      constraints: const BoxConstraints.tightFor(width: 40, height: 44),
      padding: EdgeInsets.zero,
      onPressed: !enabled || matching ? null : () => unawaited(_toggle(context)),
      icon: matching
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Opacity(
              opacity: enabled ? 1 : .45,
              child: FittedBox(fit: BoxFit.scaleDown, child: capsule),
            ),
    );
  }
}
