import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

import '../../core/lyric_visual_effects.dart';
import '../../controllers/player_controller.dart';
import '../../models/music_models.dart' as models;
import '../../services/lyric_converter.dart';
import 'blurred_lyric_view.dart';
import 'freeform_lyric_stage.dart';
import 'lumiere_stage_scene.dart';

/// Uses the same timed lyric renderer as the full player, sized for a sidebar.
class CarPanelLyrics extends StatefulWidget {
  const CarPanelLyrics({super.key, required this.player});

  final PlayerController player;

  @override
  State<CarPanelLyrics> createState() => _CarPanelLyricsState();
}

class _CarPanelLyricsState extends State<CarPanelLyrics> {
  final _controller = LyricController();
  late final Ticker _ticker;
  LumiereStageClock? _stageClock;
  List<models.LyricLine> _lyrics = const [];
  bool _preparing = false;
  late bool _lastDrawLightLyricsEnabled;

  @override
  void initState() {
    super.initState();
    _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
    _ticker = Ticker((_) => _updateProgress());
    _listen(widget.player);
    _syncPlayer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stageClock = LumiereStageScope.maybeOf(context);
    _syncPlayer();
  }

  void _listen(PlayerController player) {
    player.addListener(_syncPlayer);
    player.positionNotifier.addListener(_updateProgress);
  }

  void _unlisten(PlayerController player) {
    player.removeListener(_syncPlayer);
    player.positionNotifier.removeListener(_updateProgress);
  }

  @override
  void didUpdateWidget(covariant CarPanelLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      _unlisten(oldWidget.player);
      _listen(widget.player);
      _syncPlayer();
    }
  }

  void _syncPlayer() {
    final player = widget.player;
    final lyricsChanged = !listEquals(_lyrics, player.lyrics);
    final changed =
        lyricsChanged ||
        _preparing != player.isPreparing ||
        _lastDrawLightLyricsEnabled != player.drawLightLyricsEnabled;
    if (changed) {
      _lyrics = List.of(player.lyrics);
      _preparing = player.isPreparing;
      _lastDrawLightLyricsEnabled = player.drawLightLyricsEnabled;
      if (lyricsChanged) {
        _controller.loadLyricModel(convertToFlutterLyricModel(_lyrics));
      }
      setState(() {});
    }
    final shouldTick =
        !(player.drawLightLyricsEnabled && _stageClock != null) &&
        player.isPlaying &&
        _lyrics.isNotEmpty &&
        !player.isScrubbing;
    if (shouldTick && !_ticker.isActive) {
      _ticker.start();
    } else if (!shouldTick && _ticker.isActive) {
      _ticker.stop();
    }
    _updateProgress();
  }

  void _updateProgress() {
    if (!(widget.player.drawLightLyricsEnabled && _stageClock != null) &&
        _lyrics.isNotEmpty &&
        !widget.player.isScrubbing) {
      _controller.setProgress(widget.player.smoothPosition);
    }
  }

  @override
  void dispose() {
    _unlisten(widget.player);
    _ticker.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (_lyrics.isEmpty) {
      return Center(
        child: Text(
          _preparing ? '歌词加载中…' : '暂无歌词',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }
    if (widget.player.drawLightLyricsEnabled) {
      return FreeformLyricStage(
        controller: _controller,
        onSeek: widget.player.seek,
        compact: true,
        isPlaying: widget.player.isPlaying && !widget.player.isScrubbing,
      );
    }
    final scale = MediaQuery.textScalerOf(context);
    return ExcludeSemantics(
      child: BlurredLyricView(
        controller: _controller,
        maxBlurSigma: 0,
        style: lyricStyleWithoutLineTransitions(
          LyricStyles.default1.copyWith(
            textStyle: theme.textTheme.titleMedium!.copyWith(
              fontSize: scale.scale(17),
              height: 1.3,
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
            activeStyle: theme.textTheme.titleLarge!.copyWith(
              fontSize: scale.scale(21),
              height: 1.3,
              color: colors.onSurface,
              fontWeight: FontWeight.w800,
            ),
            translationStyle: theme.textTheme.bodyMedium!.copyWith(
              fontSize: scale.scale(13),
              height: 1.3,
              color: colors.onSurfaceVariant,
            ),
            activeHighlightColor: colors.primary,
            lineGap: 12,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 12,
            ),
            fadeRange: FadeRange(top: 16, bottom: 16),
            textAlign: TextAlign.left,
            contentAlignment: CrossAxisAlignment.start,
          ),
          reduceMotion: MediaQuery.disableAnimationsOf(context),
        ),
      ),
    );
  }
}
