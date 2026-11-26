import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../adaptive_layout.dart';
import '../design_tokens.dart';
import '../widgets/song_artwork.dart';
import '../widgets/comment_bubble_icon.dart';
import '../widgets/lyric_line_gap_control.dart';
import '../widgets/lyric_layout_control.dart';
import '../widgets/lyric_scale_control.dart';
import '../widgets/track_swipe_region.dart';
import '../widgets/status_bar_overlay.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/download_controller.dart';
import '../../controllers/player_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../core/lyric_visual_effects.dart';
import '../../core/lyric_timing.dart';
import '../../models/music_models.dart';
import '../../services/lyric_converter.dart';
import '../../services/mv_service.dart';
import '../widgets/mv_playback.dart';
import '../../services/comment_models.dart';
import '../../services/kugou_comment_service.dart';
import '../../services/netease_comment_service.dart';
import '../../services/app_haptics.dart';
import '../widgets/audio_effects_sheet.dart';
import '../widgets/audio_quality_sheet.dart';
import '../widgets/blurred_lyric_view.dart';
import '../widgets/freeform_lyric_stage.dart';
import '../widgets/lumiere_stage_scene.dart';
import '../widgets/lyric_style_sheet.dart';
import '../widgets/player_artwork_background.dart';
import '../widgets/playback_speed_sheet.dart';
import '../widgets/playback_queue_sheet.dart';
import '../widgets/playback_queue_manager.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/sleep_timer_sheet.dart';
import '../widgets/song_action_sheets.dart';
import '../widgets/toast.dart';
import '../widgets/marquee_text.dart';
import '../widgets/clickable_artist_text.dart';
import 'comment_page.dart';
import 'search_page.dart';
import 'song_detail_page.dart';
import 'desktop_lyrics_settings_page.dart';

VoidCallback? _playerHapticAction(VoidCallback? action) {
  if (action == null) return null;
  return () {
    AppHaptics.lightImpact();
    action();
  };
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.player,
    required this.auth,
    this.initialPage = 0,
    this.onClose, // 新增：由宿主（AppShell）提供关闭回调
  });

  final PlayerController player;
  final AuthController auth;
  final int initialPage;
  final VoidCallback? onClose; // 新增

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  static const _screenChannel = MethodChannel('kgka_music_hl/screen');
  Song? _currentSong;
  String? _lastPlaybackError;
  bool _isScreenOn = false;

  @override
  void initState() {
    super.initState();
    _currentSong = widget.player.currentSong;
    _lastPlaybackError = widget.player.errorMessage;
    widget.player.addListener(_onPlayerStateChanged);
    if (widget.player.keepScreenOnEnabled) {
      unawaited(_setKeepScreenOn(true));
      _isScreenOn = true;
    }
    // 不在此处调用 setPreferredOrientations：方向策略由 ThemeController 全局管理。
    // 如果这里解锁方向，即使用户在设置里没开横屏模式，旋转手机时播放页也会
    // 跟着旋转，影响竖屏体验。
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayerStateChanged);
    if (_isScreenOn) {
      unawaited(_setKeepScreenOn(false));
      _isScreenOn = false;
    }
    super.dispose();
  }

  void _onPlayerStateChanged() {
    final newSong = widget.player.currentSong;
    final error = widget.player.errorMessage;
    if (error != _lastPlaybackError) {
      _lastPlaybackError = error;
      if (error != null && error.isNotEmpty) {
        Toast.error(error);
      }
    }
    final keepScreenOn = widget.player.keepScreenOnEnabled;
    if (_isScreenOn != keepScreenOn) {
      _isScreenOn = keepScreenOn;
      unawaited(_setKeepScreenOn(keepScreenOn));
    }
    if (_currentSong?.hash != newSong?.hash ||
        _currentSong?.id != newSong?.id ||
        (_currentSong == null) != (newSong == null)) {
      setState(() {
        _currentSong = newSong;
      });
    }
  }

  Future<void> _setKeepScreenOn(bool enabled) async {
    try {
      await _screenChannel.invokeMethod<void>('setKeepScreenOn', enabled);
    } on MissingPluginException {
      // Non-Android targets can ignore this page-level screen setting.
    } on PlatformException {
      // Keeping playback usable is more important than failing the page open.
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = _currentSong;
    if (song == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    return _PlayerBody(
      player: widget.player,
      auth: widget.auth,
      song: song,
      initialPage: widget.initialPage,
      onClose: widget.onClose ?? () => Navigator.of(context).pop(),
      onQueue: () => _showQueue(context),
      onSearch: _openSearch,
    );
  }

  void _openSearch() {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchPage(
          api: widget.player.api,
          auth: widget.auth,
          player: widget.player,
        ),
      ),
    );
  }

  Future<void> _showQueue(BuildContext context) async {
    final size = MediaQuery.sizeOf(context);
    final isWatch = AdaptiveLayout.isWatchSize(size) && size.longestSide < 600;
    final isWideLayout =
        AdaptiveLayout.isTablet(context) ||
        (size.width > size.height && !isWatch);
    if (isWideLayout) {
      await showPlaybackQueuePanel(context: context, player: widget.player);
      return;
    }
    final scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) return;
      scrollController.jumpTo(
        (widget.player.currentIndex * 72.0).clamp(
          0.0,
          scrollController.position.maxScrollExtent,
        ),
      );
    });
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => LiquidGlassListSurface(
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 32,
                child: Center(
                  child: Container(
                    width: 34,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurfaceVariant.withValues(alpha: .36),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      showPlaybackQueueManager(sheetContext, widget.player),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('管理队列'),
                ),
              ),
              Expanded(
                child: AnimatedBuilder(
                  animation: widget.player,
                  builder: (context, _) {
                    final queue = widget.player.queue;
                    final activeIndex = widget.player.currentIndex;
                    return ListView.builder(
                      controller: scrollController,
                      itemCount: queue.length,
                      itemBuilder: (context, index) {
                        final song = queue[index];
                        final active = activeIndex == index;
                        final colors = Theme.of(context).colorScheme;
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Material(
                            color: active
                                ? colors.primaryContainer.withValues(alpha: .98)
                                : Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: active
                                  ? BorderSide(
                                      color: colors.primary.withValues(
                                        alpha: .72,
                                      ),
                                      width: 1.5,
                                    )
                                  : BorderSide.none,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              selected: active,
                              leading: SongArtwork(song: song, size: 44),
                              title: active
                                  ? MarqueeText(
                                      text: song.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    )
                                  : Text(
                                      song.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              subtitle: Text(
                                active ? '${song.artist} · 正在播放' : song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: active
                                    ? TextStyle(
                                        color: colors.primary,
                                        fontWeight: FontWeight.w600,
                                      )
                                    : null,
                              ),
                              onTap: () {
                                AppHaptics.selectionClick();
                                Navigator.of(context).pop();
                                widget.player.playSong(
                                  song,
                                  queue: queue,
                                  preservePersonalFmSession:
                                      widget.player.isPersonalFmActive,
                                );
                              },
                            ),
                          ),
                        );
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
    scrollController.dispose();
  }
}

class _PlayerBody extends StatefulWidget {
  const _PlayerBody({
    required this.player,
    required this.auth,
    required this.song,
    required this.initialPage,
    required this.onClose,
    required this.onQueue,
    required this.onSearch,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final int initialPage;
  final VoidCallback onClose;
  final VoidCallback onQueue;
  final VoidCallback onSearch;

  @override
  State<_PlayerBody> createState() => _PlayerBodyState();
}

Future<void> _showAudioQualityPicker(
  BuildContext context,
  PlayerController player,
) async {
  final quality = await showAudioQualitySheet(
    context: context,
    selected: player.audioQuality,
    title: '切换音质',
    subtitle: '会重新加载当前歌曲并尽量保持播放进度',
  );
  if (quality == null) {
    return;
  }

  await player.setAudioQuality(quality, reloadCurrent: true);
  Toast.success('已切换到 ${quality.label}');
}

class _PlayerBodyState extends State<_PlayerBody> {
  late final PageController _pageController;
  final _lyricPageKey = GlobalKey<_LyricPlayerPageState>();
  final _wideLyricKey = GlobalKey<_LandscapeLyricPanelState>();
  late int _page;
  var _pageScrolling = false;
  bool? _lastSystemUiLandscape;

  bool get _lyricPageVisible => _page == 1 || _pageScrolling;

  @override
  void initState() {
    super.initState();
    _page = widget.initialPage.clamp(0, 1);
    _pageController = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.height < 150 || size.width < 150) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.shrink(),
      );
    }
    final landscape = size.width > size.height;
    _syncSystemUi(landscape);
    // 极矮的横屏手机仍可分栏，只有整体尺寸很小的手表保留翻页布局。
    final isWatch = AdaptiveLayout.isWatchSize(size) && size.longestSide < 600;
    final isWideLayout =
        AdaptiveLayout.isTablet(context) || (landscape && !isWatch);

    return StatusBarOverlay(
      brightness: Brightness.dark,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LumiereStageScope(
          player: widget.player,
          child: Stack(
            children: [
              Positioned.fill(
                child: ListenableBuilder(
                  listenable: widget.player,
                  builder: (context, _) => widget.player.drawLightLyricsEnabled
                      ? FreeformLyricStageBackground(
                          isPlaying:
                              widget.player.isPlaying &&
                              !widget.player.isScrubbing,
                        )
                      : PlayerArtworkBackground(song: widget.song),
                ),
              ),
              SafeArea(
                // 横屏时同样需要处理顶部状态栏和底部系统导航栏（如车机空调控制栏）的遮挡。
                // 竖屏已由外层 Scaffold 处理，这里对所有方向统一保留 SafeArea。
                child: Column(
                  children: [
                    if (!isWideLayout)
                      _TopBar(
                        player: widget.player,
                        auth: widget.auth,
                        song: widget.song,
                        onClose: widget.onClose,
                        onSearch: widget.onSearch,
                        onArtistTap: _openArtist,
                        onLyricSettings: () =>
                            _lyricPageKey.currentState?._showLyricSettings(),
                        compact: isWatch,
                      ),
                    Expanded(
                      child: isWideLayout
                          ? _LandscapePlayerContent(
                              player: widget.player,
                              auth: widget.auth,
                              song: widget.song,
                              onClose: widget.onClose,
                              onQueue: widget.onQueue,
                              onSearch: widget.onSearch,
                              onArtistTap: _openArtist,
                              lyricKey: _wideLyricKey,
                            )
                          : NotificationListener<ScrollNotification>(
                              onNotification: _handlePageScrollNotification,
                              child: PageView(
                                controller: _pageController,
                                allowImplicitScrolling: true,
                                onPageChanged: (value) =>
                                    _setPageState(page: value),
                                children: [
                                  _PosterPlayerPage(
                                    key: const PageStorageKey(
                                      'poster-player-page',
                                    ),
                                    player: widget.player,
                                    auth: widget.auth,
                                    song: widget.song,
                                    onQueue: widget.onQueue,
                                    onOpenLyrics: _openLyrics,
                                    isPageVisible: _page == 0 || _pageScrolling,
                                    isWatch: isWatch,
                                  ),
                                  _LyricPlayerPage(
                                    key: _lyricPageKey,
                                    player: widget.player,
                                    auth: widget.auth,
                                    song: widget.song,
                                    onQueue: widget.onQueue,
                                    isPageVisible: _lyricPageVisible,
                                    isWatch: isWatch,
                                  ),
                                ],
                              ),
                            ),
                    ),
                    if (!isWideLayout) _PageDots(page: _page, compact: isWatch),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _syncSystemUi(bool landscape) {
    if (_lastSystemUiLandscape == landscape) {
      return;
    }
    _lastSystemUiLandscape = landscape;
    // 仅在 Android 上保持沉浸式全屏；iOS 上重置 SystemUiMode 会污染状态栏前景色，
    // 由本页的 StatusBarOverlay（及全局 _SystemUiOverlay）负责状态栏样式。
    if (Platform.isAndroid) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      });
    }
  }

  bool _handlePageScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.horizontal) {
      return false;
    }

    if (notification is ScrollStartNotification) {
      _setPageState(scrolling: true);
    } else if (notification is ScrollEndNotification) {
      final page = (_pageController.page ?? _page.toDouble()).round().clamp(
        0,
        1,
      );
      _setPageState(page: page, scrolling: false);
    }
    return false;
  }

  void _setPageState({int? page, bool? scrolling}) {
    final nextPage = page ?? _page;
    final nextScrolling = scrolling ?? _pageScrolling;

    if (nextPage == _page && nextScrolling == _pageScrolling) {
      return;
    }

    setState(() {
      _page = nextPage;
      _pageScrolling = nextScrolling;
    });
  }

  Future<void> _openLyrics() async {
    if (!_pageController.hasClients || _page == 1) {
      return;
    }
    await _pageController.animateToPage(
      1,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _openArtist(Song song) async {
    await openArtistDetail(
      context: context,
      api: widget.player.api,
      auth: widget.auth,
      player: widget.player,
      song: song,
    );
  }
}

enum _LyricDisplayMode {
  lyricsWithTranslation,
  lyricsOnly,
  lyricsWithRomanization,
}

List<_LyricDisplayMode> _availableLyricDisplayModes(List<LyricLine> lyrics) {
  if (lyrics.isEmpty) {
    return const [];
  }

  final modes = <_LyricDisplayMode>[];
  final hasTranslation = lyrics.any(
    (line) => line.translation != null && line.translation!.isNotEmpty,
  );
  final hasRomanization = lyrics.any(
    (line) => line.romanization != null && line.romanization!.isNotEmpty,
  );

  if (hasTranslation) {
    modes.add(_LyricDisplayMode.lyricsWithTranslation);
  }
  modes.add(_LyricDisplayMode.lyricsOnly);
  if (hasRomanization) {
    modes.add(_LyricDisplayMode.lyricsWithRomanization);
  }
  return modes;
}

String _lyricDisplayModeLabel(_LyricDisplayMode mode) {
  return switch (mode) {
    _LyricDisplayMode.lyricsWithTranslation => '歌词 + 翻译',
    _LyricDisplayMode.lyricsWithRomanization => '歌词 + 音译',
    _LyricDisplayMode.lyricsOnly => '仅歌词',
  };
}

class _LandscapePlayerContent extends StatelessWidget {
  const _LandscapePlayerContent({
    required this.player,
    required this.auth,
    required this.song,
    required this.onClose,
    required this.onQueue,
    required this.onSearch,
    required this.onArtistTap,
    required this.lyricKey,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final VoidCallback onClose;
  final VoidCallback onQueue;
  final VoidCallback onSearch;
  final ValueChanged<Song> onArtistTap;
  final GlobalKey<_LandscapeLyricPanelState> lyricKey;

  @override
  Widget build(BuildContext context) {
    final tabletActions =
        AdaptiveLayout.isTablet(context) &&
        !ThemeController.instance.carModeEnabled;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 350;
        final padding = EdgeInsets.fromLTRB(
          compact ? 14 : 24,
          compact ? 0 : 10,
          compact ? 16 : 30,
          0,
        );
        final columnGap = compact ? 26.0 : 48.0;
        final columnSpace = math.max(
          0.0,
          constraints.maxWidth - padding.horizontal - columnGap,
        );
        final defaultLeftWidth = columnSpace * 10 / 23;
        // Leave room for all seven actions even on narrow portrait tablets.
        final leftWidth = tabletActions
            ? math.max(defaultLeftWidth, math.min(7 * 44.0, columnSpace * .65))
            : defaultLeftWidth;
        return Padding(
          padding: padding,
          child: Row(
            children: [
              // Keep navigation within the left column so the lyric viewport
              // can extend to the top without being covered by header buttons.
              SizedBox(
                width: leftWidth,
                child: Padding(
                  padding: EdgeInsets.only(bottom: compact ? 4 : 8),
                  child: Column(
                    children: [
                      _LandscapeHeader(
                        player: player,
                        auth: auth,
                        song: song,
                        onClose: onClose,
                        compact: compact,
                        onArtistTap: onArtistTap,
                      ),
                      SizedBox(height: compact ? 2 : 4),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, leftConstraints) {
                            final contentWidth = math.min(
                              leftConstraints.maxWidth,
                              560.0,
                            );
                            final controlsWidth = math.min(contentWidth, 560.0);
                            final controlsHeight = math.max(
                              48.0,
                              78 *
                                  _largePosterControlsLayout(
                                    controlsWidth,
                                  ).scale,
                            );
                            final textScale = MediaQuery.textScalerOf(context);
                            final dockHeight =
                                controlsHeight +
                                48 +
                                textScale.scale(12) * 1.5 +
                                12;
                            final minimumHeight = dockHeight + 112;
                            final contentHeight = math.max(
                              leftConstraints.maxHeight,
                              minimumHeight,
                            );
                            final content = SizedBox(
                              width: contentWidth,
                              height: contentHeight,
                              child: Column(
                                children: [
                                  Expanded(
                                    child: LayoutBuilder(
                                      builder: (context, artworkConstraints) {
                                        final height =
                                            artworkConstraints.maxHeight;
                                        // Keep the cover square and bounded so lyrics retain
                                        // visual priority; short displays place actions beside it.
                                        final sideActions =
                                            !tabletActions && height < 240;
                                        final artworkSize = math.min(
                                          contentWidth * .70,
                                          math.min(height * .72, 360.0),
                                        );
                                        final artwork = SizedBox.square(
                                          dimension: artworkSize,
                                          child: _LandscapeArtworkShowcase(
                                            player: player,
                                            song: song,
                                            compact: compact,
                                          ),
                                        );
                                        Widget buildActions(
                                          MusicVideo? video,
                                        ) => _PosterActions(
                                          player: player,
                                          auth: auth,
                                          song: song,
                                          onLyricSettings: () => lyricKey
                                              .currentState
                                              ?._showLyricSettings(),
                                          showComment: true,
                                          vertical: sideActions,
                                          singleRow: tabletActions,
                                          video: video,
                                        );
                                        final actions = tabletActions
                                            ? _TabletPosterActions(
                                                key: ObjectKey(song),
                                                player: player,
                                                song: song,
                                                builder: buildActions,
                                              )
                                            : buildActions(null);
                                        if (sideActions) {
                                          return Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Expanded(
                                                child: Center(child: artwork),
                                              ),
                                              const SizedBox(width: 12),
                                              SizedBox(
                                                width:
                                                    (5 /
                                                            math.max(
                                                              1,
                                                              ((height + 4) /
                                                                      52)
                                                                  .floor(),
                                                            ))
                                                        .ceil() *
                                                    56.0,
                                                child: actions,
                                              ),
                                            ],
                                          );
                                        }
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              child: Center(child: artwork),
                                            ),
                                            const SizedBox(height: 8),
                                            SizedBox(
                                              height: 56,
                                              child: actions,
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                  SizedBox(
                                    width: controlsWidth,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _Progress(
                                          player: player,
                                          bright: true,
                                          compact: true,
                                        ),
                                        const SizedBox(height: 4),
                                        _Controls(
                                          player: player,
                                          bright: true,
                                          lyricStyle: true,
                                          posterStyle: true,
                                          largePlaybackButtons: true,
                                          onQueue: onQueue,
                                        ),
                                        const SizedBox(height: 8),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                            return Align(
                              alignment: Alignment.bottomCenter,
                              child: leftConstraints.maxHeight < minimumHeight
                                  ? SingleChildScrollView(
                                      reverse: true,
                                      child: content,
                                    )
                                  : content,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: columnGap),
              Expanded(
                // SafeArea handles system bars; this extra inset keeps the last
                // lyric and its fade comfortably above the navigation edge.
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _LandscapeRightPanel(
                    lyricKey: lyricKey,
                    player: player,
                    auth: auth,
                    song: song,
                    onSearch: onSearch,
                    onMore: () => _TopBar(
                      player: player,
                      auth: auth,
                      song: song,
                      onClose: onClose,
                      onArtistTap: onArtistTap,
                      onSearch: onSearch,
                      onLyricSettings: () =>
                          lyricKey.currentState?._showLyricSettings(),
                    )._showMoreSheet(context),
                    compact: compact,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LandscapeHeader extends StatelessWidget {
  const _LandscapeHeader({
    required this.player,
    required this.auth,
    required this.song,
    required this.onClose,
    required this.compact,
    required this.onArtistTap,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final VoidCallback onClose;
  final bool compact;
  final ValueChanged<Song> onArtistTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: auth,
      builder: (context, _) {
        final textScaler = MediaQuery.textScalerOf(context);
        return SizedBox(
          height: math.max(
            compact ? 40.0 : 48.0,
            textScaler.scale(compact ? 14 : 16) * 1.5 +
                textScaler.scale(compact ? 11 : 12) * 1.5 +
                6,
          ),
          child: Row(
            children: [
              _LandscapeHeaderButton(
                tooltip: '返回',
                size: compact ? 38 : 44,
                iconSize: compact ? 30 : 34,
                onPressed: _playerHapticAction(onClose),
                icon: Icons.keyboard_arrow_left_rounded,
              ),
              SizedBox(width: compact ? 10 : 18),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarqueeText(
                      text: song.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white.withValues(alpha: .92),
                        fontSize: compact ? 14 : 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    ClickableArtistText(
                      song: song,
                      api: player.api,
                      auth: auth,
                      player: player,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: compact ? 11 : null,
                        color: Colors.white.withValues(alpha: .82),
                        decoration: TextDecoration.underline,
                        decorationColor: Colors.white.withValues(alpha: .38),
                        decorationThickness: .8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LandscapeHeaderButton extends StatelessWidget {
  const _LandscapeHeaderButton({
    required this.tooltip,
    required this.size,
    required this.iconSize,
    required this.onPressed,
    required this.icon,
    this.iconColor = Colors.white,
  });

  final String tooltip;
  final double size;
  final double iconSize;
  final VoidCallback? onPressed;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: .12),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: SizedBox.square(
          dimension: size,
          child: IconButton(
            color: iconColor,
            iconSize: iconSize,
            padding: EdgeInsets.zero,
            constraints: BoxConstraints.tightFor(width: size, height: size),
            onPressed: _playerHapticAction(onPressed),
            icon: Icon(icon),
          ),
        ),
      ),
    );
  }
}

class _PlayerCoverArtwork extends StatelessWidget {
  const _PlayerCoverArtwork({required this.song, required this.borderRadius});

  final Song song;
  final double borderRadius;

  @override
  Widget build(BuildContext context) => SongArtwork(
    song: song,
    size: double.infinity,
    borderRadius: borderRadius,
  );
}

class _LandscapeArtworkShowcase extends StatelessWidget {
  const _LandscapeArtworkShowcase({
    required this.player,
    required this.song,
    required this.compact,
  });

  final PlayerController player;
  final Song song;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return TrackSwipeRegion(
      onNext: player.next,
      onPrevious: player.previous,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0.0;
          if (velocity < -200) {
            player.next();
          } else if (velocity > 200) {
            player.previous();
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 专辑图片属于装饰；操作按钮保留完整语义与点击能力。
            return RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(compact ? 14 : 20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .14),
                      blurRadius: compact ? 18 : 24,
                      offset: Offset(0, compact ? 4 : 6),
                    ),
                  ],
                ),
                child: ExcludeSemantics(
                  child: _PlayerCoverArtwork(
                    song: song,
                    borderRadius: compact ? 14 : 20,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LandscapeRightPanel extends StatelessWidget {
  const _LandscapeRightPanel({
    required this.player,
    required this.auth,
    required this.song,
    required this.onSearch,
    required this.onMore,
    required this.compact,
    required this.lyricKey,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final VoidCallback onSearch;
  final VoidCallback onMore;
  final bool compact;
  final GlobalKey<_LandscapeLyricPanelState> lyricKey;

  @override
  Widget build(BuildContext context) {
    final buttonSize = compact ? 38.0 : 44.0;
    return Column(
      children: [
        SizedBox(
          height: compact ? 40 : 48,
          child: AnimatedBuilder(
            animation: auth,
            builder: (context, _) {
              final liked = auth.isLiked(song);
              return Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _LandscapeHeaderButton(
                    tooltip: liked ? '取消喜欢' : '喜欢',
                    iconColor: liked ? Colors.redAccent : Colors.white,
                    size: buttonSize,
                    iconSize: compact ? 22 : 24,
                    onPressed: song.source == SongSource.kugou
                        ? () =>
                              toggleSongLikeWithFeedback(auth: auth, song: song)
                        : null,
                    icon: liked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                  ),
                  const SizedBox(width: 8),
                  _LandscapeHeaderButton(
                    tooltip: '搜索歌曲',
                    size: buttonSize,
                    iconSize: compact ? 22 : 24,
                    onPressed: onSearch,
                    icon: Icons.search_rounded,
                  ),
                  const SizedBox(width: 8),
                  _LandscapeHeaderButton(
                    tooltip: '更多',
                    size: buttonSize,
                    iconSize: compact ? 22 : 24,
                    onPressed: onMore,
                    icon: Icons.more_horiz_rounded,
                  ),
                ],
              );
            },
          ),
        ),
        SizedBox(height: compact ? 8 : 16),
        Expanded(
          child: _LandscapeLyricPanel(
            key: lyricKey,
            player: player,
            songHash: song.hash,
            lyrics: player.lyrics,
            compact: compact,
          ),
        ),
      ],
    );
  }
}

class _LandscapeLyricPanel extends StatefulWidget {
  const _LandscapeLyricPanel({
    super.key,
    required this.player,
    required this.songHash,
    required this.lyrics,
    required this.compact,
  });

  final PlayerController player;
  final String songHash;
  final List<LyricLine> lyrics;
  final bool compact;

  @override
  State<_LandscapeLyricPanel> createState() => _LandscapeLyricPanelState();
}

class _LandscapeLyricPanelState extends State<_LandscapeLyricPanel> {
  static const _lyricScaleKey = 'settings.lyric_scale';

  late final LyricController _lyricController;
  late final Ticker _ticker;
  LumiereStageClock? _stageClock;
  bool _isUserSelecting = false;

  /// 已加载歌词的快照：用于区分"歌词为空但准备中"与"歌词为空且加载完成"。
  List<LyricLine> _loadedLyrics = const [];

  /// 上次的准备状态快照：isPreparing 变化时也要刷新（"正在准备音乐..."->"暂无歌词"）。
  bool _lastPreparing = false;
  bool _lastDrawLightLyricsEnabled = false;
  double _lyricScale = 1.0;

  /// 歌词正文对齐方式（靠左 / 居中 / 靠右）。
  LyricLayout _lyricLayout = LyricLayout.left;
  late _LyricDisplayMode _displayMode;

  @override
  void initState() {
    super.initState();
    _loadedLyrics = widget.lyrics;
    _lastPreparing = widget.player.isPreparing;
    _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
    _displayMode = _initialDisplayMode(_loadedLyrics);
    _loadLyricScale();
    _loadLyricLayout();
    _lyricController = LyricController();
    _lyricController.setOnTapLineCallback((position) {
      widget.player.seek(position);
    });
    _lyricController.isSelectingNotifier.addListener(_onSelectingChanged);
    // 车机全屏布局下，歌词并非由父级 rebuild 传入（_PlayerPage 仅在
    // currentSong 变化时 setState），切歌后 isPreparing/lyrics 的后续变化
    // 必须由本组件自己监听 player，否则歌词会一直卡在"正在准备音乐..."。
    widget.player.addListener(_onPlayerChanged);
    _syncLyrics();
    _ticker = Ticker(_onTick);
    _syncTicker();
  }

  Future<void> _loadLyricScale() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _lyricScale = prefs.getDouble(_lyricScaleKey) ?? 1.0);
    }
  }

  Future<void> _setLyricScale(double scale) async {
    final clamped = scale.clamp(0.7, 1.6);
    setState(() => _lyricScale = clamped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_lyricScaleKey, clamped);
  }

  Future<void> _loadLyricLayout() async {
    final layout = await loadLyricLayout();
    if (mounted) setState(() => _lyricLayout = layout);
  }

  Future<void> _setLyricLayout(LyricLayout layout) async {
    setState(() => _lyricLayout = layout);
    await saveLyricLayout(layout);
  }

  _LyricDisplayMode _initialDisplayMode(List<LyricLine> lyrics) {
    final modes = _availableLyricDisplayModes(lyrics);
    return modes.isNotEmpty ? modes.first : _LyricDisplayMode.lyricsOnly;
  }

  _LyricDisplayMode _normalizeDisplayMode(
    List<LyricLine> lyrics,
    _LyricDisplayMode currentMode,
  ) {
    final modes = _availableLyricDisplayModes(lyrics);
    if (modes.contains(currentMode)) return currentMode;
    return modes.isNotEmpty ? modes.first : _LyricDisplayMode.lyricsOnly;
  }

  void _showLyricSettings() {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: AnimatedBuilder(
            animation: widget.player,
            builder: (context, _) => StatefulBuilder(
              builder: (context, setSheetState) {
                final availableModes = _availableLyricDisplayModes(
                  widget.player.lyrics,
                );
                final displayMode = _normalizeDisplayMode(
                  widget.player.lyrics,
                  _displayMode,
                );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 弹层里的设置都是即时生效的，不再需要「完成」按钮。
                    const Text(
                      '歌词排版',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _LyricSettingsCard(
                      child: LyricLayoutSelector(
                        value: _lyricLayout,
                        onChanged: (layout) {
                          _setLyricLayout(layout);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LyricSettingsCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LyricScaleControl(
                            value: _lyricScale,
                            onChanged: (value) {
                              _setLyricScale(value);
                              setSheetState(() {});
                            },
                          ),
                          const SizedBox(height: 2),
                          const _LyricSheetDivider(),
                          const SizedBox(height: 2),
                          LyricLineGapControl(theme: ThemeController.instance),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LyricSettingsCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _LyricSheetGroupTitle('歌词样式'),
                          const SizedBox(height: 8),
                          LyricStyleSelector(player: widget.player),
                        ],
                      ),
                    ),
                    if (availableModes.length > 1) ...[
                      const SizedBox(height: 10),
                      _LyricSettingsCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _LyricSheetGroupTitle('歌词模式'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final mode in availableModes)
                                  ChoiceChip(
                                    label: Text(_lyricDisplayModeLabel(mode)),
                                    selected: displayMode == mode,
                                    onSelected: (_) {
                                      AppHaptics.selectionClick();
                                      setState(() {
                                        _displayMode = mode;
                                        _syncLyrics();
                                      });
                                      setSheetState(() {});
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stageClock = LumiereStageScope.maybeOf(context);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _LandscapeLyricPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_onPlayerChanged);
      widget.player.addListener(_onPlayerChanged);
    }
    if (oldWidget.songHash != widget.songHash ||
        oldWidget.lyrics != widget.lyrics) {
      _loadedLyrics = widget.lyrics;
      _displayMode = _normalizeDisplayMode(_loadedLyrics, _displayMode);
      _syncLyrics();
    }
    _syncTicker();
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayerChanged);
    _lyricController.isSelectingNotifier.removeListener(_onSelectingChanged);
    _ticker.dispose();
    _lyricController.dispose();
    super.dispose();
  }

  void _onSelectingChanged() {
    _isUserSelecting = _lyricController.isSelectingNotifier.value;
    _syncTicker();
  }

  /// player 状态变化（切歌/加载完成/歌词到达）时自动刷新，不依赖父级 rebuild。
  void _onPlayerChanged() {
    if (!mounted) return;
    final current = List.of(widget.player.lyrics);
    final lyricsChanged = !listEquals(current, _loadedLyrics);
    final preparingChanged = _lastPreparing != widget.player.isPreparing;
    final animationChanged =
        _lastDrawLightLyricsEnabled != widget.player.drawLightLyricsEnabled;
    final changed = lyricsChanged || preparingChanged || animationChanged;
    if (changed) {
      _loadedLyrics = current;
      _lastPreparing = widget.player.isPreparing;
      _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
      if (lyricsChanged || preparingChanged) {
        _displayMode = _normalizeDisplayMode(_loadedLyrics, _displayMode);
      }
      setState(() {
        if (lyricsChanged || preparingChanged) _syncLyrics();
        _syncTicker();
      });
      return;
    }
    _syncTicker();
  }

  void _syncLyrics() {
    final lyrics = _loadedLyrics;
    _lyricController.isSelectingNotifier.value = false;
    _lyricController.setProgress(widget.player.smoothPosition);
    if (lyrics.isNotEmpty) {
      final mode = _normalizeDisplayMode(lyrics, _displayMode);
      final model = convertToFlutterLyricModel(
        lyrics,
        showTranslation: mode == _LyricDisplayMode.lyricsWithTranslation,
        showRomanization: mode == _LyricDisplayMode.lyricsWithRomanization,
      );
      _lyricController.loadLyricModel(model);
    } else {
      _lyricController.loadLyricModel(convertToFlutterLyricModel(const []));
    }
  }

  void _syncTicker() {
    final shared = widget.player.drawLightLyricsEnabled && _stageClock != null;
    final shouldTick =
        !shared &&
        widget.player.isPlaying &&
        _loadedLyrics.isNotEmpty &&
        !widget.player.isScrubbing &&
        !_isUserSelecting;
    if (shouldTick && !_ticker.isActive) {
      _ticker.start();
    } else if (!shouldTick && _ticker.isActive) {
      _ticker.stop();
    }
    // Paused seeks and newly opened lyrics still need a current timing anchor.
    _onTick(Duration.zero);
  }

  void _onTick(Duration elapsed) {
    if (!mounted ||
        (widget.player.drawLightLyricsEnabled && _stageClock != null) ||
        widget.player.isScrubbing ||
        _isUserSelecting) {
      return;
    }
    _lyricController.setProgress(widget.player.smoothPosition);
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final lyrics = _loadedLyrics;
    if (lyrics.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          player.isPreparing ? '正在准备音乐...' : '暂无歌词',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: Colors.white.withValues(alpha: .82),
            fontWeight: FontWeight.w900,
          ),
        ),
      );
    }

    final fontSize = (widget.compact ? 28.0 : 36.0) * _lyricScale;
    final inactiveFontSize = (widget.compact ? 22.0 : 28.0) * _lyricScale;
    final translationFontSize = (widget.compact ? 14.0 : 18.0) * _lyricScale;

    return ListenableBuilder(
      listenable: Listenable.merge([widget.player, ThemeController.instance]),
      builder: (context, _) => Stack(
        children: [
          ExcludeSemantics(
            // 歌词视图高频更新会触发 Windows AXTree 竞态崩溃，排除语义树
            child: widget.player.drawLightLyricsEnabled
                ? FreeformLyricStage(
                    controller: _lyricController,
                    onSeek: widget.player.seek,
                    scale: _lyricScale,
                    compact: widget.compact,
                    isPlaying:
                        widget.player.isPlaying && !widget.player.isScrubbing,
                    lineGap: ThemeController.instance.lyricLineGap,
                  )
                : BlurredLyricView(
                    controller: _lyricController,
                    maxBlurSigma: 0,
                    style: lyricStyleWithoutLineTransitions(
                      LyricStyles.default1.copyWith(
                        textStyle: Theme.of(context).textTheme.titleLarge!
                            .copyWith(
                              color: Colors.white.withValues(alpha: .34),
                              fontSize: inactiveFontSize,
                              height: 1.18,
                              fontWeight: FontWeight.w800,
                            ),
                        activeStyle: Theme.of(context).textTheme.headlineMedium!
                            .copyWith(
                              color: Colors.white.withValues(alpha: .34),
                              fontSize: fontSize,
                              height: 1.18,
                              fontWeight: FontWeight.w900,
                            ),
                        translationStyle: Theme.of(context)
                            .textTheme
                            .bodyMedium!
                            .copyWith(
                              color: Colors.white.withValues(alpha: .42),
                              fontSize: translationFontSize,
                              height: 1.24,
                              fontWeight: FontWeight.w700,
                            ),
                        lineGap:
                            (widget.compact ? 18 : 26) +
                            ThemeController.instance.lyricLineGap,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 8 : 16,
                          vertical: widget.compact ? 20 : 40,
                        ),
                        fadeRange: FadeRange(top: 32, bottom: 32),
                        textAlign: _lyricLayout.textAlign,
                        contentAlignment: _lyricLayout.contentAlignment,
                        activeHighlightColor: Colors.white,
                      ),
                      reduceMotion: MediaQuery.disableAnimationsOf(context),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.player,
    required this.auth,
    required this.song,
    required this.onClose,
    required this.onArtistTap,
    required this.onSearch,
    this.onLyricSettings,
    this.compact = false,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final VoidCallback onClose;
  final ValueChanged<Song> onArtistTap;
  final VoidCallback onSearch;
  final VoidCallback? onLyricSettings;

  /// 手表等极小屏：压缩内边距与按钮尺寸，避免横向溢出。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: auth,
      builder: (context, _) {
        final liked = auth.isLiked(song);
        final buttonSize = compact ? 32.0 : 44.0;
        return Padding(
          padding: compact
              ? const EdgeInsets.fromLTRB(2, 2, 6, 2)
              : const EdgeInsets.fromLTRB(8, 8, 16, 6),
          child: Row(
            children: [
              if (compact)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _playerHapticAction(onClose),
                  child: const SizedBox.square(
                    dimension: 30,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                )
              else
                IconButton(
                  tooltip: '返回',
                  color: Colors.white,
                  onPressed: _playerHapticAction(onClose),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
              SizedBox(width: compact ? 2 : 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MarqueeText(
                      text: song.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: compact ? 13 : null,
                      ),
                    ),
                    ClickableArtistText(
                      song: song,
                      api: player.api,
                      auth: auth,
                      player: player,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: .82),
                        decoration: TextDecoration.underline,
                        decorationColor: Colors.white.withValues(alpha: .38),
                        decorationThickness: .8,
                        fontWeight: FontWeight.w600,
                        fontSize: compact ? 11 : null,
                      ),
                    ),
                  ],
                ),
              ),
              _GlassIconButton(
                tooltip: liked ? '取消喜欢' : '喜欢',
                iconColor: liked ? Colors.redAccent : Colors.white,
                size: buttonSize,
                visualSize: compact ? 30 : 34,
                onPressed: song.source == SongSource.kugou
                    ? () => toggleSongLikeWithFeedback(auth: auth, song: song)
                    : null,
                icon: liked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
              ),
              SizedBox(width: compact ? 2 : 4),
              _GlassIconButton(
                tooltip: '搜索歌曲',
                size: buttonSize,
                visualSize: compact ? 30 : 34,
                onPressed: onSearch,
                icon: Icons.search_rounded,
              ),
              SizedBox(width: compact ? 2 : 4),
              _GlassIconButton(
                tooltip: '更多',
                size: buttonSize,
                visualSize: compact ? 30 : 34,
                onPressed: _playerHapticAction(() => _showMoreSheet(context)),
                icon: Icons.more_horiz_rounded,
              ),
            ],
          ),
        );
      },
    );
  }

  void _showMoreSheet(BuildContext context) {
    showSongActionSheet(
      context: context,
      song: song,
      player: player,
      gridColumns: 4,
      compactGrid: true,
      showSongHeader: false,
      actions: [
        if (onLyricSettings != null)
          SongSheetAction(
            icon: Icons.text_fields_rounded,
            title: '歌词排版',
            isGrid: true,
            onTap: onLyricSettings!,
          ),
        // K歌入口：只有酷狗源才有伴奏，其余音源点了给出明确提示。
        SongSheetAction(
          icon: player.isAccompaniment
              ? Icons.record_voice_over_rounded
              : Icons.mic_rounded,
          title: player.isAccompaniment ? '原唱' : 'K歌',
          isGrid: true,
          onTap: () async {
            if (song.source != SongSource.kugou) {
              Toast.show('当前音源暂不支持 K歌');
              return;
            }
            if (player.isMatchingAccompaniment) return;
            final requestedSong = player.currentSong;
            final enabled = await player.toggleAccompaniment();
            if (!identical(player.currentSong, requestedSong)) return;
            if (enabled) {
              Toast.show(player.isAccompaniment ? '已开启K歌' : '已关闭K歌');
              return;
            }
            final error = player.errorMessage;
            if (error != null) {
              Toast.error(error);
            } else {
              Toast.show('当前歌曲暂无可用伴奏');
            }
          },
        ),
        SongSheetAction(
          icon: Icons.speed_rounded,
          title: '倍速',
          isGrid: true,
          onTap: () => showPlaybackSpeedSheet(context: context, player: player),
        ),
        SongSheetAction(
          icon: Icons.high_quality_rounded,
          title: '音质',
          isGrid: true,
          onTap: () => _showAudioQualityPicker(context, player),
        ),
        SongSheetAction(
          icon: Icons.graphic_eq_rounded,
          title: '音效',
          isGrid: true,
          onTap: () => showAudioEffectsSheet(context: context, player: player),
        ),
        SongSheetAction(
          icon: Icons.auto_awesome_rounded,
          title: '高潮',
          isGrid: true,
          onTap: () async {
            if (!player.isClimaxSupported) {
              Toast.error(
                player.currentSong?.source == SongSource.netease
                    ? '网易云歌曲暂不支持高潮片段'
                    : '这首歌暂不支持高潮片段',
              );
              return;
            }
            final ok = await player.playClimaxPreview();
            if (!ok) Toast.error('暂无高潮片段');
          },
        ),
        SongSheetAction(
          icon: Icons.bedtime_rounded,
          title: '定时',
          isGrid: true,
          onTap: () => showSleepTimerSheet(context: context, player: player),
        ),

        if (player.isDesktopLyricsSupported) ...[
          SongSheetAction(
            icon: player.desktopLyricsEnabled
                ? Icons.lyrics_rounded
                : Icons.lyrics_outlined,
            title: '桌面歌词',
            isGrid: true,
            onTap: () async {
              Navigator.of(context).pop();
              await player.setDesktopLyricsEnabled(
                !player.desktopLyricsEnabled,
              );
            },
          ),
          if (player.desktopLyricsEnabled)
            SongSheetAction(
              icon: Icons.tune_rounded,
              title: '歌词设置',
              isGrid: true,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DesktopLyricsSettingsPage(player: player),
                ),
              ),
            ),
        ],
        // List actions
        SongSheetAction(
          icon: Icons.info_outline_rounded,
          title: '详细信息',
          subtitle: '专辑、发行年份、时长、音源',
          onTap: () => openSongDetailPage(context, song),
        ),
        if (supportsComments(song))
          SongSheetAction(
            icon: Icons.comment_outlined,
            title: '查看评论',
            subtitle: '热门 / 最新、楼层回复',
            onTap: () => openCommentPage(context, song, auth: auth),
          ),
        if (song.source == SongSource.kugou)
          SongSheetAction(
            icon: Icons.playlist_add_rounded,
            title: '添加到歌单',
            onTap: () => showAddToPlaylistSheet(
              context: context,
              auth: auth,
              song: song,
            ),
          ),
      ],
    );
  }
}

class _PosterPlayerPage extends StatefulWidget {
  const _PosterPlayerPage({
    super.key,
    required this.player,
    required this.auth,
    required this.song,
    required this.onQueue,
    required this.onOpenLyrics,
    this.isPageVisible = true,
    this.isWatch = false,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final VoidCallback onQueue;
  final VoidCallback onOpenLyrics;
  final bool isPageVisible;

  /// 手表等极小屏：整页改为纵向滚动，控件尺寸同时压缩。
  final bool isWatch;

  @override
  State<_PosterPlayerPage> createState() => _PosterPlayerPageState();
}

class _PosterPlayerPageState extends State<_PosterPlayerPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (widget.isWatch || constraints.maxHeight < 240) {
          return _buildWatchScrollable(constraints);
        }

        final compact = constraints.maxHeight < 620;
        // 极矮横屏（某些分辨率）下：唱片区弹性缩放，控制按钮永不被挤出屏幕
        final tiny = constraints.maxHeight < 460;
        final horizontalPadding = constraints.maxWidth < 340 ? 12.0 : 20.0;
        final bottomPadding = compact ? 12.0 : 24.0;
        final contentWidth = constraints.maxWidth - horizontalPadding * 2;
        final lyricCompact = constraints.maxHeight < 540;
        final controlsWidth = constraints.maxWidth - 12;
        final controlsLayout = _largePosterControlsLayout(controlsWidth);
        final controlsGap = compact ? 10.0 : 16.0;
        // 先完整预算动作行、进度（含时间）和大按钮，再分配封面与歌词空间。
        final controlsHeight =
            48 +
            4 +
            48 +
            math.max(18.0, MediaQuery.textScalerOf(context).scale(12) * 1.4) +
            controlsGap +
            78 * controlsLayout.scale;
        if (constraints.maxHeight < 12 + bottomPadding + controlsHeight + 64) {
          return _buildWatchScrollable(constraints);
        }
        final artworkHeight =
            constraints.maxHeight -
            12 -
            bottomPadding -
            controlsHeight -
            _posterLyricLayout(context, compact: lyricCompact).height -
            24;
        final artworkSize = math.min(
          math.min(contentWidth, 360.0),
          math.max(0.0, artworkHeight),
        );

        return Padding(
          padding: EdgeInsets.fromLTRB(0, 12, 0, bottomPadding),
          child: Column(
            children: [
              if (tiny) ...[
                // 高度不足时封面自动缩放，优先保证控制按钮完整可见
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox.square(
                        dimension: math.min(contentWidth, 250.0),
                        child: TrackSwipeRegion(
                          onNext: widget.player.next,
                          onPrevious: widget.player.previous,
                          child: _buildArtwork(borderRadius: 8),
                        ),
                      ),
                    ),
                  ),
                ),
              ] else ...[
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        SizedBox.square(
                          dimension: artworkSize,
                          child: TrackSwipeRegion(
                            onNext: widget.player.next,
                            onPrevious: widget.player.previous,
                            child: _buildArtwork(borderRadius: 8),
                          ),
                        ),
                        _PosterLyricPreview(
                          player: widget.player,
                          onTap: widget.onOpenLyrics,
                          isPageVisible: widget.isPageVisible,
                          compact: lyricCompact,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              _PosterActions(
                player: widget.player,
                auth: widget.auth,
                song: widget.song,
              ),
              const SizedBox(height: 4),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                child: _Progress(
                  player: widget.player,
                  bright: true,
                  compact: true,
                  trailing: _ProgressCommentButton(
                    song: widget.song,
                    auth: widget.auth,
                  ),
                ),
              ),
              SizedBox(height: controlsGap),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _Controls(
                  player: widget.player,
                  bright: true,
                  lyricStyle: true,
                  posterStyle: true,
                  largePlaybackButtons: true,
                  onQueue: widget.onQueue,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildArtwork({required double borderRadius}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onOpenLyrics,
      child: Hero(
        tag: 'player_cover',
        child: _PlayerCoverArtwork(
          song: widget.song,
          borderRadius: borderRadius,
        ),
      ),
    );
  }

  /// 手表等极小屏布局：内容一屏放不下，改为纵向滚动。
  ///
  /// 封面按屏宽弹性缩放，歌词预览 / 进度条 / 控制按钮依次排布；
  /// 使用 [AlwaysScrollableScrollPhysics] 保证即使内容刚好铺满也能拖动，
  /// 不会出现"整页滑不动、底部控件看不到"的情况。
  Widget _buildWatchScrollable(BoxConstraints constraints) {
    final artworkSize = (constraints.maxWidth * .58).clamp(64.0, 132.0);
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: artworkSize.toDouble(),
            child: _buildArtwork(borderRadius: 6),
          ),
          const SizedBox(height: 4),
          _PosterLyricPreview(
            player: widget.player,
            onTap: widget.onOpenLyrics,
            isPageVisible: widget.isPageVisible,
            compact: true,
          ),
          const SizedBox(height: 2),
          _PosterActions(
            player: widget.player,
            auth: widget.auth,
            song: widget.song,
          ),
          _Progress(
            player: widget.player,
            bright: true,
            compact: true,
            trailing: _ProgressCommentButton(
              song: widget.song,
              auth: widget.auth,
            ),
          ),
          const SizedBox(height: 2),
          // 先给控件明确宽度，再在手表上等比缩小，避免无界 LayoutBuilder。
          FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 280,
              child: _Controls(
                player: widget.player,
                bright: true,
                compactOverride: true,
                denseOverride: true,
                lyricStyle: true,
                onQueue: widget.onQueue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

({double current, double next, double height}) _posterLyricLayout(
  BuildContext context, {
  required bool compact,
}) {
  final scaler = MediaQuery.textScalerOf(context);
  final current = math.max(
    compact ? 22.0 : 36.0,
    scaler.scale(compact ? 15 : 22) * 1.22 + 2,
  );
  final next = math.max(
    compact ? 16.0 : 25.0,
    scaler.scale(
              compact
                  ? 12
                  : (Theme.of(context).textTheme.titleMedium?.fontSize ?? 16),
            ) *
            1.18 +
        2,
  );
  return (
    current: current,
    next: next,
    height: math.max(
      compact ? 58.0 : 104.0,
      current + next + (compact ? 3 : 8) + 16,
    ),
  );
}

class _PosterLyricPreview extends StatefulWidget {
  const _PosterLyricPreview({
    required this.player,
    required this.onTap,
    this.isPageVisible = true,
    this.compact = false,
  });

  final PlayerController player;
  final VoidCallback? onTap;
  final bool isPageVisible;

  /// 手表等极小屏：缩小行高与字号，减少占用的竖向空间。
  final bool compact;

  @override
  State<_PosterLyricPreview> createState() => _PosterLyricPreviewState();
}

class _PosterLyricPreviewState extends State<_PosterLyricPreview> {
  late final Ticker _ticker;
  LumiereStageClock? _stageClock;
  bool _stageListening = false;

  void _onStageFrame() => _onTick(Duration.zero);

  final _positionNotifier = ValueNotifier<Duration>(Duration.zero);
  int _currentIndex = -1;
  List<LyricLine> _lastLyrics = const [];
  bool _lastIsPreparing = false;
  late bool _lastDrawLightLyricsEnabled;

  @override
  void initState() {
    super.initState();
    _positionNotifier.value = widget.player.smoothPosition;
    _lastLyrics = widget.player.lyrics;
    _lastIsPreparing = widget.player.isPreparing;
    _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
    _currentIndex = activeLyricIndexAt(_lastLyrics, _positionNotifier.value);
    _ticker = Ticker(_onTick);
    widget.player.addListener(_syncTicker);
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stageListening) _stageClock?.removeListener(_onStageFrame);
    _stageListening = false;
    _stageClock = LumiereStageScope.maybeOf(context);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _PosterLyricPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_syncTicker);
      widget.player.addListener(_syncTicker);
    }
    if (!widget.player.isScrubbing) {
      _positionNotifier.value = widget.player.smoothPosition;
    }
    _syncTicker();
  }

  @override
  void dispose() {
    if (_stageListening) _stageClock?.removeListener(_onStageFrame);
    widget.player.removeListener(_syncTicker);
    _ticker.dispose();
    _positionNotifier.dispose();
    super.dispose();
  }

  void _syncTicker() {
    final lyricsChanged = !identical(widget.player.lyrics, _lastLyrics);
    final preparingChanged = widget.player.isPreparing != _lastIsPreparing;
    final animationChanged =
        widget.player.drawLightLyricsEnabled != _lastDrawLightLyricsEnabled;
    if (lyricsChanged || preparingChanged || animationChanged) {
      _lastLyrics = widget.player.lyrics;
      _lastIsPreparing = widget.player.isPreparing;
      _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
      _positionNotifier.value = widget.player.smoothPosition;
      _currentIndex = activeLyricIndexAt(_lastLyrics, _positionNotifier.value);
      if (mounted) {
        setState(() {});
      }
    }
    final shared = widget.player.drawLightLyricsEnabled && _stageClock != null;
    final shouldTick =
        widget.player.isPlaying &&
        widget.player.lyrics.isNotEmpty &&
        !widget.player.isScrubbing;
    final listenToStage = shouldTick && shared;
    if (_stageListening != listenToStage) {
      if (_stageListening) _stageClock?.removeListener(_onStageFrame);
      _stageListening = listenToStage;
      if (_stageListening) _stageClock?.addListener(_onStageFrame);
    }
    if (shouldTick && !shared && !_ticker.isActive) {
      _ticker.start();
    } else if ((!shouldTick || shared) && _ticker.isActive) {
      _ticker.stop();
    }
    _onTick(Duration.zero);
  }

  void _onTick(Duration elapsed) {
    if (!mounted || widget.player.isScrubbing) {
      return;
    }
    final lyrics = widget.player.lyrics;
    if (lyrics.isEmpty) return;
    final newPos = widget.player.smoothPosition;
    _positionNotifier.value = newPos;
    final newIndex = activeLyricIndexAt(lyrics, newPos);
    // 只有换行时才调用 setState 重建组件树，避免卡拉OK逐字进度每帧全量 rebuild
    if (newIndex != _currentIndex) {
      setState(() {
        _currentIndex = newIndex;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = widget.player.lyrics;
    final compact = widget.compact;
    final layout = _posterLyricLayout(context, compact: compact);
    if (lyrics.isEmpty) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          height: layout.height,
          child: Center(
            child: Text(
              widget.player.isPreparing ? '歌词加载中...' : '暂无歌词',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white.withValues(alpha: .78),
                fontWeight: FontWeight.w800,
                fontSize: compact ? 15 : null,
              ),
            ),
          ),
        ),
      );
    }

    final index = _currentIndex >= 0 && _currentIndex < lyrics.length
        ? _currentIndex
        : activeLyricIndexAt(lyrics, _positionNotifier.value);
    final current = lyrics[index];
    final next = index + 1 < lyrics.length ? lyrics[index + 1] : null;
    final currentStyle = Theme.of(context).textTheme.titleLarge!.copyWith(
      color: Colors.white,
      fontSize: compact ? 15 : 22,
      height: 1.22,
      fontWeight: FontWeight.w900,
    );
    final nextStyle = Theme.of(context).textTheme.titleMedium!.copyWith(
      color: Colors.white.withValues(alpha: .46),
      fontSize: compact ? 12 : null,
      height: 1.18,
      fontWeight: FontWeight.w700,
    );

    // 歌词预览每帧更新位置，用 ExcludeSemantics 防止 Windows AXTree 竞态崩溃
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: SizedBox(
          height: layout.height,
          child: Column(
            key: ValueKey(current.time.inMilliseconds),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: layout.current,
                child: _MarqueeSingleLine(
                  textKey: current.time.inMilliseconds,
                  child: _LyricText(
                    line: current,
                    active: true,
                    positionListenable: _positionNotifier,
                    styleOverride: currentStyle,
                    textAlign: TextAlign.center,
                    singleLine: true,
                  ),
                ),
              ),
              SizedBox(height: compact ? 3 : 8),
              SizedBox(
                height: layout.next,
                child: _MarqueeSingleLine(
                  textKey:
                      current.translation != null &&
                          current.translation!.isNotEmpty
                      ? current.time.inMilliseconds
                      : (next?.time.inMilliseconds ?? -1),
                  child: Text(
                    current.translation != null &&
                            current.translation!.isNotEmpty
                        ? current.translation!
                        : (next?.text ?? ''),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: nextStyle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MarqueeSingleLine extends StatefulWidget {
  const _MarqueeSingleLine({required this.child, required this.textKey});

  final Widget child;
  final Object textKey;

  @override
  State<_MarqueeSingleLine> createState() => _MarqueeSingleLineState();
}

class _MarqueeSingleLineState extends State<_MarqueeSingleLine>
    with SingleTickerProviderStateMixin {
  final _viewportKey = GlobalKey();
  final _contentKey = GlobalKey();
  late final AnimationController _controller;
  double _overflow = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(covariant _MarqueeSingleLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.textKey != widget.textKey) {
      _controller
        ..stop()
        ..reset();
      _overflow = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _measure() {
    if (!mounted) {
      return;
    }
    final viewport = _viewportKey.currentContext?.size?.width ?? 0;
    final content = _contentKey.currentContext?.size?.width ?? 0;
    final overflow = math.max(0.0, content - viewport);
    if ((overflow - _overflow).abs() < 1) {
      return;
    }
    setState(() => _overflow = overflow);
    if (overflow > 0) {
      _controller
        ..duration = Duration(milliseconds: (overflow * 42).round() + 2600)
        ..repeat(reverse: true);
    } else {
      _controller
        ..stop()
        ..reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          key: _viewportKey,
          child: SizedBox(
            width: constraints.maxWidth,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final offset = _overflow <= 0
                    ? 0.0
                    : -_overflow * _controller.value;
                return Align(
                  alignment: _overflow <= 0
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: Transform.translate(
                    offset: Offset(offset, 0),
                    child: child,
                  ),
                );
              },
              child: OverflowBox(
                minWidth: 0,
                maxWidth: double.infinity,
                alignment: Alignment.centerLeft,
                child: RepaintBoundary(key: _contentKey, child: widget.child),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LyricPlayerPage extends StatefulWidget {
  const _LyricPlayerPage({
    super.key,
    required this.player,
    required this.auth,
    required this.song,
    required this.onQueue,
    required this.isPageVisible,
    this.isWatch = false,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final VoidCallback onQueue;
  final bool isPageVisible;

  /// 手表等极小屏：压缩内边距、字号与悬浮按钮尺寸。
  final bool isWatch;

  @override
  State<_LyricPlayerPage> createState() => _LyricPlayerPageState();
}

class _LyricPlayerPageState extends State<_LyricPlayerPage>
    with AutomaticKeepAliveClientMixin {
  late _LyricDisplayMode _displayMode;
  late Future<MusicVideo?> _mv;
  List<LyricLine> _lastLyrics = const [];

  /// 歌词字体缩放倍率（持久化）。
  static const _lyricScaleKey = 'settings.lyric_scale';
  double _lyricScale = 1.0;

  /// 歌词正文对齐方式（靠左 / 居中 / 靠右）。
  LyricLayout _lyricLayout = LyricLayout.left;

  bool _lastLyricBlurEnabled = false;
  bool _lastDrawLightLyricsEnabled = false;
  bool _lastIsPreparing = false;
  bool _lastPlaybackControlsEnabled = true;

  @override
  void initState() {
    super.initState();
    _mv = _lookupMv();
    _lastLyrics = widget.player.lyrics;
    _lastLyricBlurEnabled = widget.player.lyricBlurEnabled;
    _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
    _lastIsPreparing = widget.player.isPreparing;
    _lastPlaybackControlsEnabled = widget.player.lyricPlaybackControlsEnabled;
    _displayMode = _initialLyricDisplayMode(_lastLyrics);
    _loadLyricScale();
    _loadLyricLayout();
    widget.player.addListener(_onPlayerLyricsChanged);
  }

  Future<MusicVideo?> _lookupMv() async {
    try {
      return await widget.player.api.mv.forSong(widget.song);
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayerLyricsChanged);
    super.dispose();
  }

  void _onPlayerLyricsChanged() {
    final blurChanged = widget.player.lyricBlurEnabled != _lastLyricBlurEnabled;
    final animationChanged =
        widget.player.drawLightLyricsEnabled != _lastDrawLightLyricsEnabled;
    final preparingChanged = widget.player.isPreparing != _lastIsPreparing;
    final controlsChanged =
        widget.player.lyricPlaybackControlsEnabled !=
        _lastPlaybackControlsEnabled;
    if (widget.player.lyrics != _lastLyrics ||
        blurChanged ||
        animationChanged ||
        preparingChanged ||
        controlsChanged) {
      _lastLyrics = widget.player.lyrics;
      _lastLyricBlurEnabled = widget.player.lyricBlurEnabled;
      _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
      _lastIsPreparing = widget.player.isPreparing;
      _lastPlaybackControlsEnabled = widget.player.lyricPlaybackControlsEnabled;
      setState(() {
        _displayMode = _normalizeLyricDisplayMode(_lastLyrics, _displayMode);
      });
    }
  }

  Future<void> _loadLyricScale() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _lyricScale = prefs.getDouble(_lyricScaleKey) ?? 1.0);
    }
  }

  Future<void> _setLyricScale(double scale) async {
    final clamped = scale.clamp(0.7, 1.6);
    setState(() => _lyricScale = clamped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_lyricScaleKey, clamped);
  }

  Future<void> _loadLyricLayout() async {
    final layout = await loadLyricLayout();
    if (mounted) setState(() => _lyricLayout = layout);
  }

  Future<void> _setLyricLayout(LyricLayout layout) async {
    setState(() => _lyricLayout = layout);
    await saveLyricLayout(layout);
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(covariant _LyricPlayerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player || oldWidget.song != widget.song) {
      _mv = _lookupMv();
    }
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_onPlayerLyricsChanged);
      widget.player.addListener(_onPlayerLyricsChanged);
      _lastLyrics = widget.player.lyrics;
      _lastLyricBlurEnabled = widget.player.lyricBlurEnabled;
      _lastDrawLightLyricsEnabled = widget.player.drawLightLyricsEnabled;
      _lastIsPreparing = widget.player.isPreparing;
      _lastPlaybackControlsEnabled = widget.player.lyricPlaybackControlsEnabled;
    }
    if (oldWidget.song.hash != widget.song.hash ||
        oldWidget.player.lyrics != widget.player.lyrics) {
      _displayMode = _normalizeLyricDisplayMode(
        widget.player.lyrics,
        _displayMode,
      );
    }
  }

  _LyricDisplayMode _initialLyricDisplayMode(List<LyricLine> lyrics) {
    final availableModes = _availableLyricDisplayModes(lyrics);
    return availableModes.isNotEmpty
        ? availableModes.first
        : _LyricDisplayMode.lyricsOnly;
  }

  _LyricDisplayMode _normalizeLyricDisplayMode(
    List<LyricLine> lyrics,
    _LyricDisplayMode currentMode,
  ) {
    final availableModes = _availableLyricDisplayModes(lyrics);
    if (availableModes.contains(currentMode)) {
      return currentMode;
    }
    return availableModes.isNotEmpty
        ? availableModes.first
        : _LyricDisplayMode.lyricsOnly;
  }

  void _showLyricSettings() {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: AnimatedBuilder(
            animation: widget.player,
            builder: (context, _) => StatefulBuilder(
              builder: (context, setSheetState) {
                final availableModes = _availableLyricDisplayModes(
                  widget.player.lyrics,
                );
                final displayMode = _normalizeLyricDisplayMode(
                  widget.player.lyrics,
                  _displayMode,
                );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 弹层里的设置都是即时生效的，不再需要「完成」按钮。
                    const Text(
                      '歌词排版',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _LyricSettingsCard(
                      child: LyricLayoutSelector(
                        value: _lyricLayout,
                        onChanged: (layout) {
                          _setLyricLayout(layout);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LyricSettingsCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LyricScaleControl(
                            value: _lyricScale,
                            onChanged: (value) {
                              _setLyricScale(value);
                              setSheetState(() {});
                            },
                          ),
                          const SizedBox(height: 2),
                          const _LyricSheetDivider(),
                          const SizedBox(height: 2),
                          LyricLineGapControl(theme: ThemeController.instance),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LyricSettingsCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _LyricSheetGroupTitle('歌词样式'),
                          const SizedBox(height: 8),
                          LyricStyleSelector(player: widget.player),
                        ],
                      ),
                    ),
                    if (availableModes.length > 1) ...[
                      const SizedBox(height: 10),
                      _LyricSettingsCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _LyricSheetGroupTitle('歌词模式'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final mode in availableModes)
                                  ChoiceChip(
                                    label: Text(_lyricDisplayModeLabel(mode)),
                                    selected: displayMode == mode,
                                    onSelected: (_) {
                                      AppHaptics.selectionClick();
                                      setState(() => _displayMode = mode);
                                      setSheetState(() {});
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _LyricSettingsCard(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: SwitchListTile.adaptive(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        title: const Text(
                          '歌词页播放控制',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text('显示进度条和播放按钮，也可在设置中调整'),
                        value: widget.player.lyricPlaybackControlsEnabled,
                        onChanged: (value) {
                          AppHaptics.selectionClick();
                          widget.player.setLyricPlaybackControlsEnabled(value);
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final displayMode = _normalizeLyricDisplayMode(
      widget.player.lyrics,
      _displayMode,
    );

    return Padding(
      padding: widget.isWatch
          ? const EdgeInsets.fromLTRB(6, 2, 6, 6)
          : const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = _LyricViewport(
            player: widget.player,
            lyrics: widget.player.lyrics,
            isPreparing: widget.player.isPreparing,
            displayMode: displayMode,
            isPageVisible: widget.isPageVisible,
            lyricScale: _lyricScale,
            lyricLayout: _lyricLayout,
            compact: widget.isWatch,
          );
          if (!widget.player.lyricPlaybackControlsEnabled) return viewport;
          final controls = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Progress(
                player: widget.player,
                bright: true,
                compact: true,
                tightSpacing: true,
                showTime: false,
                enlarged: true,
                trailingWidth: 96,
                trailing: FutureBuilder<MusicVideo?>(
                  key: ObjectKey(widget.song),
                  future: _mv,
                  builder: (context, snapshot) {
                    final mv = snapshot.data;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (mv != null) ...[
                          _ProgressMvButton(
                            player: widget.player,
                            song: widget.song,
                            video: mv,
                          ),
                        ],
                        _ProgressCommentButton(
                          song: widget.song,
                          auth: widget.auth,
                          iconSize: 20,
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: math.max(constraints.maxWidth, 280),
                    child: _Controls(
                      player: widget.player,
                      bright: true,
                      lyricStyle: true,
                      enlargedPhoneLyricControls: true,
                      onQueue: widget.onQueue,
                    ),
                  ),
                ),
              ),
              // 底部留白：整块（进度条 + 播放按钮）贴底，加大这一处即可
              // 把整块往上抬，10 比原来的 8 正好抬 2dp。
              const SizedBox(height: 10),
            ],
          );

          // Keep playback controls outside the scrolling lyric viewport.
          if (widget.isWatch || constraints.maxHeight < 240) {
            return SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(height: widget.isWatch ? 96 : 120, child: viewport),
                  controls,
                ],
              ),
            );
          }
          return Column(
            children: [
              Expanded(child: viewport),
              const SizedBox(height: 4),
              controls,
            ],
          );
        },
      ),
    );
  }
}

class _TabletPosterActions extends StatefulWidget {
  const _TabletPosterActions({
    super.key,
    required this.player,
    required this.song,
    required this.builder,
  });

  final PlayerController player;
  final Song song;
  final Widget Function(MusicVideo?) builder;

  @override
  State<_TabletPosterActions> createState() => _TabletPosterActionsState();
}

class _TabletPosterActionsState extends State<_TabletPosterActions> {
  late final Future<MusicVideo?> _video = widget.player.api.mv.forSong(
    widget.song,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<MusicVideo?>(
    future: _video,
    builder: (context, snapshot) => widget.builder(snapshot.data),
  );
}

class _ProgressMvButton extends StatelessWidget {
  const _ProgressMvButton({
    required this.player,
    required this.song,
    required this.video,
  });

  static const buttonWidth = 48.0;
  final PlayerController player;
  final Song song;
  final MusicVideo video;

  bool get _isCurrentSong {
    final current = player.currentSong;
    return current?.source == song.source &&
        current?.id == song.id &&
        current?.hash == song.hash;
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '播放 MV',
    constraints: const BoxConstraints.tightFor(width: buttonWidth, height: 48),
    padding: EdgeInsets.zero,
    iconSize: 20,
    color: Colors.white.withValues(alpha: .60),
    // 用「MV」文字标签代替线条图标：歌词页/播放球上更小，纯图标几乎看不清。
    // 尺寸与右侧评论气泡（27 宽、气泡高 22.7）对齐，两个图标并排时
    // 主体量级一致，不会被其中一个压过去。
    icon: Container(
      width: 30,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(5.5),
        border: Border.all(
          color: Colors.white.withValues(alpha: .58),
          width: 1.15,
        ),
      ),
      child: Text(
        'MV',
        style: TextStyle(
          fontSize: 10.5,
          height: 1,
          fontWeight: FontWeight.w800,
          letterSpacing: .5,
          color: Colors.white.withValues(alpha: .90),
        ),
      ),
    ),
    onPressed: _playerHapticAction(
      () => unawaited(
        playMusicVideo(
          context: context,
          service: player.api.mv,
          video: video,
          onBeforePlay: player.pause,
          isActive: () => context.mounted && _isCurrentSong,
        ),
      ),
    ),
  );
}

class _ProgressCommentButton extends StatefulWidget {
  const _ProgressCommentButton({
    required this.song,
    required this.auth,
    this.iconSize = 16,
  });

  static const buttonWidth = 48.0;

  final Song song;
  final AuthController auth;
  final double iconSize;

  @override
  State<_ProgressCommentButton> createState() => _ProgressCommentButtonState();
}

class _ProgressCommentButtonState extends State<_ProgressCommentButton> {
  static const _pageSize = 20;

  /// 评论总数；null 表示还没拿到（或拉取失败），此时只显示纯图标。
  int? _total;
  MusicCommentService? _service;

  @override
  void initState() {
    super.initState();
    _loadTotal();
  }

  @override
  void didUpdateWidget(covariant _ProgressCommentButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_songKey(oldWidget.song) != _songKey(widget.song)) {
      _total = null;
      _loadTotal();
    }
  }

  @override
  void dispose() {
    _service?.dispose();
    super.dispose();
  }

  String _songKey(Song song) => '${song.source.name}|${song.id}|${song.hash}';

  /// 只拉第一页拿总数，与评论页用同一套 service；未登录 / 网络异常静默忽略。
  Future<void> _loadTotal() async {
    final song = widget.song;
    if (!supportsComments(song)) return;
    final service = song.source == SongSource.netease
        ? NeteaseCommentService()
        : KugouCommentService();
    _service?.dispose();
    _service = service;
    try {
      // 取最后一个页签：网易云的「热门」页签只统计热评条数，没有真实总量。
      final data = await service.fetchComments(
        song: song,
        kind: service.tabs.last.kind,
        page: 1,
        pageSize: _pageSize,
      );
      if (!mounted || service != _service) return;
      setState(() => _total = data.total);
    } catch (_) {
      // 未登录、接口不支持或网络异常时保持纯图标，不打扰用户。
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    // 没有评论数（或还没拉到）也显示 0：缺口 + 数字的布局恒定，
    // 与相邻 MV 胶囊并排时不会忽大忽小产生落差。
    final count = (total != null && total > 0) ? _formatCount(total) : '0';
    return Tooltip(
      message: '查看评论',
      child: Material(
        color: Colors.transparent,
        child: InkResponse(
          onTap: _playerHapticAction(
            () => openCommentPage(context, widget.song, auth: widget.auth),
          ),
          radius: 24,
          child: SizedBox(
            width: _ProgressCommentButton.buttonWidth,
            height: 48,
            child: Center(
              child: CommentBubbleIcon(count: count),
            ),
          ),
        ),
      ),
    );
  }

  /// 数字精简：1 万以上显示「Nw+」，千级显示「Nk+」，与主流播放器口径一致。
  String _formatCount(int total) => switch (total) {
    >= 10000 => '${total ~/ 10000}w+',
    >= 1000 => '${total ~/ 1000}k+',
    _ => '$total',
  };
}

class _LyricViewport extends StatefulWidget {
  const _LyricViewport({
    required this.player,
    required this.lyrics,
    required this.isPreparing,
    required this.displayMode,
    required this.isPageVisible,
    required this.lyricScale,
    this.lyricLayout = LyricLayout.left,
    this.compact = false,
  });

  final PlayerController player;
  final List<LyricLine> lyrics;
  final bool isPreparing;
  final _LyricDisplayMode displayMode;
  final bool isPageVisible;
  final double lyricScale;

  /// 歌词正文对齐方式（靠左 / 居中 / 靠右）。
  final LyricLayout lyricLayout;

  /// 手表等极小屏：整体缩小歌词字号与行距。
  final bool compact;

  @override
  State<_LyricViewport> createState() => _LyricViewportState();
}

class _LyricViewportState extends State<_LyricViewport> {
  static const double _lyricAnchorFraction = 0.43;
  static const double _lyricBlurSigma = 3.0;
  static const double _lyricBlurStep = 0.7;

  late final LyricController _lyricController;
  late final Ticker _ticker;
  LumiereStageClock? _stageClock;
  bool _isUserSelecting = false;

  @override
  void initState() {
    super.initState();
    _lyricController = LyricController();
    _lyricController.setOnTapLineCallback((position) {
      widget.player.seek(position);
    });
    _lyricController.isSelectingNotifier.addListener(_onSelectingChanged);
    _syncLyrics();
    _ticker = Ticker(_onTick);
    widget.player.addListener(_syncTicker);
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stageClock = LumiereStageScope.maybeOf(context);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _LyricViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_syncTicker);
      widget.player.addListener(_syncTicker);
    }
    if (oldWidget.lyrics != widget.lyrics ||
        oldWidget.displayMode != widget.displayMode) {
      _syncLyrics();
    }
    _syncTicker();
  }

  @override
  void dispose() {
    widget.player.removeListener(_syncTicker);
    _lyricController.isSelectingNotifier.removeListener(_onSelectingChanged);
    _ticker.dispose();
    _lyricController.dispose();
    super.dispose();
  }

  void _onSelectingChanged() {
    _isUserSelecting = _lyricController.isSelectingNotifier.value;
    _syncTicker();
  }

  void _syncLyrics() {
    final lyrics = widget.lyrics;
    // During a song switch the renderer may already have been removed for the
    // loading placeholder. Its drag listener can no longer clear selection,
    // so reset at the controller owner before loading either empty or new data.
    _lyricController.isSelectingNotifier.value = false;
    _lyricController.setProgress(widget.player.smoothPosition);
    final showTranslation =
        widget.displayMode == _LyricDisplayMode.lyricsWithTranslation;
    final showRomanization =
        widget.displayMode == _LyricDisplayMode.lyricsWithRomanization;
    _lyricController.loadLyricModel(
      convertToFlutterLyricModel(
        lyrics,
        showTranslation: showTranslation,
        showRomanization: showRomanization,
      ),
    );
  }

  void _syncTicker() {
    final shared = widget.player.drawLightLyricsEnabled && _stageClock != null;
    final shouldTick =
        !shared &&
        widget.player.isPlaying &&
        widget.lyrics.isNotEmpty &&
        !widget.player.isScrubbing &&
        !_isUserSelecting;
    if (shouldTick && !_ticker.isActive) {
      _ticker.start();
    } else if (!shouldTick && _ticker.isActive) {
      _ticker.stop();
    }
    // Paused seeks and newly opened lyrics still need a current timing anchor.
    _onTick(Duration.zero);
  }

  void _onTick(Duration elapsed) {
    if (!mounted ||
        (widget.player.drawLightLyricsEnabled && _stageClock != null) ||
        widget.player.isScrubbing ||
        _isUserSelecting) {
      return;
    }
    _lyricController.setProgress(widget.player.smoothPosition);
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = widget.lyrics;
    if (lyrics.isEmpty) {
      return Center(
        child: Text(
          widget.isPreparing ? '正在准备音乐...' : '暂无歌词',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: widget.compact ? 15 : null,
          ),
        ),
      );
    }

    final scale = widget.lyricScale;
    // 手表等极小屏上再乘一个基础缩小系数，避免一行歌词占满整屏。
    final baseScale = widget.compact ? .58 : 1.0;
    final mainFontSize = 38.0 * scale * baseScale;
    final inactiveFontSize = 30.0 * scale * baseScale;
    final subtitleFontSize = 20.0 * scale * baseScale;

    final lyricStyle = lyricStyleWithoutLineTransitions(
      LyricStyles.default1.copyWith(
        textStyle: Theme.of(context).textTheme.headlineSmall!.copyWith(
          color: Colors.white.withValues(alpha: .30),
          fontSize: inactiveFontSize,
          height: 1.24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        activeStyle: Theme.of(context).textTheme.headlineMedium!.copyWith(
          color: Colors.white.withValues(alpha: .34),
          fontSize: mainFontSize,
          height: 1.24,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.5,
        ),
        translationStyle: Theme.of(context).textTheme.titleLarge!.copyWith(
          color: Colors.white.withValues(alpha: .25),
          fontSize: subtitleFontSize,
          height: 1.3,
          fontWeight: FontWeight.w500,
        ),
        translationActiveColor: Colors.white.withValues(alpha: .95),
        lineGap: 16 * scale * baseScale,
        translationLineGap: 6 * scale * baseScale,
        contentPadding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 8 : 20,
          vertical: 40 * scale * baseScale,
        ),
        anchorPosition: _lyricAnchorFraction,
        activeAnchorPosition: _lyricAnchorFraction,
        fadeRange: FadeRange(top: 40, bottom: 40),
        textAlign: widget.lyricLayout.textAlign,
        contentAlignment: widget.lyricLayout.contentAlignment,
        activeHighlightColor: Colors.white,
        scrollDuration: const Duration(milliseconds: 480),
        scrollCurve: const Cubic(0.16, 1.0, 0.3, 1.0),
      ),
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );

    final blurEnabled = widget.player.lyricBlurEnabled;
    final maxBlurSigma = blurEnabled ? _lyricBlurSigma : 0.0;
    final blurStep = blurEnabled ? _lyricBlurStep : 0.0;

    return ListenableBuilder(
      listenable: Listenable.merge([widget.player, ThemeController.instance]),
      builder: (context, _) => ExcludeSemantics(
        // 歌词视图高频更新会触发 Windows AXTree 竞态崩溃，排除语义树
        child: widget.player.drawLightLyricsEnabled
            ? FreeformLyricStage(
                controller: _lyricController,
                onSeek: widget.player.seek,
                scale: scale,
                compact: widget.compact,
                isPlaying:
                    widget.player.isPlaying && !widget.player.isScrubbing,
                lineGap: ThemeController.instance.lyricLineGap,
              )
            : BlurredLyricView(
                controller: _lyricController,
                style: lyricStyle.copyWith(
                  lineGap:
                      lyricStyle.lineGap +
                      ThemeController.instance.lyricLineGap,
                ),
                maxBlurSigma: maxBlurSigma,
                blurStep: blurStep,
              ),
      ),
    );
  }
}

class _LyricText extends StatelessWidget {
  const _LyricText({
    required this.line,
    required this.active,
    this.positionListenable,
    this.styleOverride,
    this.textAlign = TextAlign.start,
    this.singleLine = false,
  });

  final LyricLine line;
  final bool active;
  final ValueListenable<Duration>? positionListenable;
  final TextStyle? styleOverride;
  final TextAlign textAlign;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final style =
        styleOverride ??
        Theme.of(context).textTheme.headlineMedium!.copyWith(
          color: Colors.white,
          fontSize: active ? 34 : 27,
          height: 1.24,
          fontWeight: active ? FontWeight.w900 : FontWeight.w800,
        );

    if (!active || line.words.isEmpty) {
      if (singleLine) {
        return Text(
          line.text,
          textAlign: textAlign,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: style,
        );
      }
      return Text(line.text, textAlign: textAlign, style: style);
    }

    if (singleLine) {
      final painter = _KaraokeLinePainter(
        line: line,
        positionListenable: positionListenable,
        style: style,
        baseColor: Colors.white.withValues(alpha: .34),
        activeColor: Colors.white,
        textDirection: Directionality.of(context),
        textAlign: textAlign,
        maxLines: 1,
        maxWidth: double.infinity,
      );
      return CustomPaint(
        size: Size(painter.width, painter.height),
        painter: painter,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = _KaraokeLinePainter(
          line: line,
          positionListenable: positionListenable,
          style: style,
          baseColor: Colors.white.withValues(alpha: .34),
          activeColor: Colors.white,
          textDirection: Directionality.of(context),
          textAlign: textAlign,
          maxLines: null,
          maxWidth: constraints.maxWidth,
        );
        return CustomPaint(
          size: Size(constraints.maxWidth, painter.height),
          painter: painter,
        );
      },
    );
  }
}

class _KaraokeLinePainter extends CustomPainter {
  _KaraokeLinePainter({
    required this.line,
    this.positionListenable,
    required this.style,
    required this.baseColor,
    required this.activeColor,
    required this.textDirection,
    required this.textAlign,
    required this.maxLines,
    required this.maxWidth,
  }) : super(repaint: positionListenable) {
    _textPainter = TextPainter(
      text: TextSpan(
        text: line.text,
        style: style.copyWith(color: baseColor),
      ),
      textDirection: textDirection,
      textAlign: textAlign,
      maxLines: maxLines,
    )..layout(maxWidth: maxLines == 1 ? double.infinity : maxWidth);

    // 预先排版高亮文本画笔，避免在 paint() 循环中每帧重复 new TextPainter()..layout()
    _highlightPainter = TextPainter(
      text: TextSpan(
        text: line.text,
        style: style.copyWith(color: activeColor),
      ),
      textDirection: textDirection,
      textAlign: textAlign,
      maxLines: maxLines,
    )..layout(maxWidth: maxLines == 1 ? double.infinity : maxWidth);
  }

  final LyricLine line;
  final ValueListenable<Duration>? positionListenable;
  final TextStyle style;
  final Color baseColor;
  final Color activeColor;
  final TextDirection textDirection;
  final TextAlign textAlign;
  final int? maxLines;
  final double maxWidth;
  late final TextPainter _textPainter;
  late final TextPainter _highlightPainter;

  Duration get _currentPosition => positionListenable?.value ?? Duration.zero;
  double get width => _textPainter.width;
  double get height => _textPainter.height;

  @override
  void paint(Canvas canvas, Size size) {
    _textPainter.paint(canvas, Offset.zero);

    final currentPos = _currentPosition;
    var start = 0;
    for (final word in line.words) {
      final end = start + word.text.length;
      final progress = _wordProgress(word, currentPos);
      if (progress > 0) {
        _paintWordProgress(canvas, start, end, progress);
      }
      start = end;
    }
  }

  double _wordProgress(LyricWord word, Duration currentPos) {
    if (currentPos < word.time) return 0;
    final durationMs = word.duration.inMilliseconds;
    if (durationMs <= 0) return 1;
    final elapsed = currentPos.inMilliseconds - word.time.inMilliseconds;
    return (elapsed / durationMs).clamp(0, 1).toDouble();
  }

  void _paintWordProgress(Canvas canvas, int start, int end, double progress) {
    final selection = TextSelection(baseOffset: start, extentOffset: end);
    final boxes = _textPainter.getBoxesForSelection(selection);
    if (boxes.isEmpty) return;

    for (final box in boxes) {
      final rect = box.toRect();
      final clipWidth = rect.width * progress.clamp(0, 1);
      if (clipWidth <= 0) continue;

      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(rect.left, rect.top, clipWidth, rect.height),
      );
      _highlightPainter.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _KaraokeLinePainter oldDelegate) {
    return oldDelegate.positionListenable != positionListenable ||
        oldDelegate.line != line ||
        oldDelegate.style != style ||
        oldDelegate.maxWidth != maxWidth;
  }
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.player,
    this.bright = false,
    this.compact = false,
    this.tightSpacing = false,
    this.enlarged = false,
    this.showTime = true,
    this.trailing,
    this.trailingWidth = _ProgressCommentButton.buttonWidth,
  });

  final PlayerController player;
  final bool bright;
  final bool compact;
  final bool tightSpacing;
  final bool enlarged;
  final bool showTime;
  final Widget? trailing;
  final double trailingWidth;

  @override
  Widget build(BuildContext context) {
    // 进度高频变化：仅订阅 positionNotifier 重建本组件，
    // 不依赖外层 AnimatedBuilder(player) 的全量广播。
    // 联合监听 player：暂停状态下歌曲 load 完成时 duration/climax
    // 异步解析完成后也能驱动重绘（暂停期间 positionNotifier 不派发）。
    return ListenableBuilder(
      listenable: Listenable.merge([player, player.positionNotifier]),
      builder: (context, _) {
        final position = player.positionNotifier.value;
        final max = player.duration.inMilliseconds <= 0
            ? 1.0
            : player.duration.inMilliseconds.toDouble();
        final value = position.inMilliseconds.clamp(0, max.toInt()).toDouble();
        final textColor = bright
            ? Colors.white.withValues(alpha: .64)
            : Theme.of(context).colorScheme.onSurfaceVariant;
        // 高潮片段时间点（进度条小圆点），无高潮或无效时为空。
        final climax = player.climax;
        final climaxFraction =
            climax != null &&
                climax.isValid &&
                max > 0 &&
                climax.startTime.inMilliseconds <= max.toInt()
            ? climax.startTime.inMilliseconds / max
            : null;

        return Column(
          children: [
            SizedBox(
              height: tightSpacing ? (enlarged ? 48 : 36) : null,
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final thumbRadius = compact && !enlarged ? 4.0 : 5.0;
                        final dotSize = compact && !enlarged ? 7.0 : 8.0;
                        return Stack(
                          alignment: Alignment.centerLeft,
                          clipBehavior: Clip.none,
                          children: [
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: compact && !enlarged ? 3 : 5,
                                thumbShape: RoundSliderThumbShape(
                                  enabledThumbRadius: compact && !enlarged
                                      ? 4
                                      : 5,
                                ),
                                overlayShape: RoundSliderOverlayShape(
                                  overlayRadius: compact && !enlarged ? 10 : 14,
                                ),
                                activeTrackColor: bright
                                    ? Colors.white.withValues(alpha: .86)
                                    : Theme.of(context).colorScheme.primary,
                                inactiveTrackColor: bright
                                    ? Colors.white.withValues(alpha: .25)
                                    : Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerHighest,
                                thumbColor: Colors.white,
                              ),
                              child: Slider(
                                value: value,
                                max: max,
                                onChanged: (value) => player.previewSeek(
                                  Duration(milliseconds: value.round()),
                                ),
                                onChangeEnd: (value) => player.seek(
                                  Duration(milliseconds: value.round()),
                                ),
                              ),
                            ),
                            if (climaxFraction != null)
                              // 用 Stack 的 Alignment 定位垂直方向，而不是写死 top 值：
                              // Slider 的实际高度随主题 / 紧凑档变化，硬编码会错位（手表上会跑到轨道下方）。
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    left:
                                        thumbRadius +
                                        climaxFraction *
                                            (width - 2 * thumbRadius) -
                                        dotSize / 2,
                                  ),
                                  child: IgnorePointer(
                                    child: Container(
                                      width: dotSize,
                                      height: dotSize,
                                      decoration: BoxDecoration(
                                        color: bright
                                            ? Colors.white
                                            : Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: bright
                                              ? Colors.black.withValues(
                                                  alpha: .4,
                                                )
                                              : Colors.white,
                                          width: 1.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 2),
                    trailing!,
                  ],
                ],
              ),
            ),
            // Bring the time row into the slider's lower empty space.
            if (showTime)
              Align(
                alignment: Alignment.bottomCenter,
                heightFactor: tightSpacing ? .7 : 1,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: compact ? 2 : 4,
                    right:
                        (compact ? 2 : 4) +
                        (trailing != null ? trailingWidth + 2 : 0),
                  ),
                  child: Row(
                    children: [
                      Text(
                        formatDuration(position),
                        style: TextStyle(
                          color: textColor,
                          fontSize: compact ? 12 : null,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        formatDuration(player.duration),
                        style: TextStyle(
                          color: textColor,
                          fontSize: compact ? 12 : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

({double edge, double scale}) _largePosterControlsLayout(double width) {
  final edge = width >= 360 ? 48.0 : 44.0;
  // 保留两侧点击区域及原有小屏缩放比例，主播放按钮统一缩小四分之一。
  return (edge: edge, scale: ((width - edge * 2) / 264).clamp(0.0, 1.0));
}

class _Controls extends StatefulWidget {
  const _Controls({
    required this.player,
    required this.onQueue,
    this.bright = false,
    this.compactOverride = false,
    this.denseOverride = false,
    this.lyricStyle = false,
    this.posterStyle = false,
    this.largePlaybackButtons = false,
    this.enlargedPhoneLyricControls = false,
  });

  final PlayerController player;
  final VoidCallback onQueue;
  final bool bright;
  final bool compactOverride;
  final bool denseOverride;
  final bool lyricStyle;
  final bool posterStyle;
  final bool largePlaybackButtons;
  final bool enlargedPhoneLyricControls;

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  late bool _isPlaying;
  late PlaybackMode _playbackMode;
  late bool _isBuffering;
  late bool _isPreparing;

  @override
  void initState() {
    super.initState();
    _isPlaying = widget.player.isPlaybackRequested;
    _playbackMode = widget.player.playbackMode;
    _isBuffering = widget.player.isBuffering;
    _isPreparing = widget.player.isPreparing;
    widget.player.addListener(_onPlayerChanged);
  }

  @override
  void didUpdateWidget(covariant _Controls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_onPlayerChanged);
      _isPlaying = widget.player.isPlaybackRequested;
      _playbackMode = widget.player.playbackMode;
      _isBuffering = widget.player.isBuffering;
      _isPreparing = widget.player.isPreparing;
      widget.player.addListener(_onPlayerChanged);
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayerChanged);
    super.dispose();
  }

  void _onPlayerChanged() {
    final newIsPlaying = widget.player.isPlaybackRequested;
    final newPlaybackMode = widget.player.playbackMode;
    final newIsBuffering = widget.player.isBuffering;
    final newIsPreparing = widget.player.isPreparing;

    if (newIsPlaying != _isPlaying ||
        newPlaybackMode != _playbackMode ||
        newIsBuffering != _isBuffering ||
        newIsPreparing != _isPreparing) {
      setState(() {
        _isPlaying = newIsPlaying;
        _playbackMode = newPlaybackMode;
        _isBuffering = newIsBuffering;
        _isPreparing = newIsPreparing;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.bright
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = widget.compactOverride || constraints.maxWidth < 360;
        final dense = widget.denseOverride;
        final lyricStyle = widget.lyricStyle;
        final phoneLyricStyle =
            lyricStyle &&
            !isLandscape &&
            !AdaptiveLayout.isWatchSize(size) &&
            size.shortestSide < 600;
        final posterStyle = widget.posterStyle;
        final largePlaybackButtons = widget.largePlaybackButtons;
        final largeLayout = _largePosterControlsLayout(constraints.maxWidth);
        // 手机歌词页缩小视觉尺寸，仍保留至少 48dp 的按钮点击区域。
        final posterScale = posterStyle
            ? math.min(1.0, constraints.maxWidth / 320.0)
            : 1.0;
        // 超大按钮仅在车机模式开启时使用，普通横屏用标准尺寸。
        final isCar = isLandscape && ThemeController.instance.carModeEnabled;
        final enlargedPhoneLyrics =
            phoneLyricStyle && widget.enlargedPhoneLyricControls;
        final edgeButtonSize = enlargedPhoneLyrics
            ? 56.0
            : largePlaybackButtons
            ? largeLayout.edge
            : posterStyle
            ? 48.0 * posterScale
            : lyricStyle
            ? (phoneLyricStyle ? 48.0 : 52.0)
            : (dense ? 34.0 : (isCar ? 56.0 : (compact ? 40.0 : 44.0)));
        final edgeIconSize = enlargedPhoneLyrics
            ? 24.0
            : posterStyle
            ? 24.0 * posterScale
            : lyricStyle
            ? (phoneLyricStyle ? 20.0 : 24.0)
            : (dense ? 21.0 : (isCar ? 34.0 : (compact ? 24.0 : 27.0)));
        final skipButtonSize = enlargedPhoneLyrics
            ? 56.0
            : largePlaybackButtons
            ? 60.0 * largeLayout.scale
            : posterStyle
            ? 64.0 * posterScale
            : lyricStyle
            ? (phoneLyricStyle ? 48.0 : 52.0)
            : (dense ? 42.0 : (isCar ? 72.0 : (compact ? 50.0 : 56.0)));
        final skipIconSize = enlargedPhoneLyrics
            ? 32.0
            : largePlaybackButtons
            ? 45.0 * largeLayout.scale
            : posterStyle
            ? 44.0 * posterScale
            : lyricStyle
            ? (phoneLyricStyle ? 27.0 : 32.0)
            : (dense ? 33.0 : (isCar ? 54.0 : (compact ? 40.0 : 46.0)));
        final playButtonSize = largePlaybackButtons
            ? 78.0 * largeLayout.scale
            : posterStyle
            ? 80.0 * posterScale
            : lyricStyle
            ? 56.0
            : (dense ? 58.0 : (isCar ? 96.0 : (compact ? 72.0 : 82.0)));
        final playIconSize = largePlaybackButtons
            ? 57.0 * largeLayout.scale
            : posterStyle
            ? 56.0 * posterScale
            : lyricStyle
            ? (phoneLyricStyle ? 34.0 : 36.0)
            : (dense ? 46.0 : (isCar ? 72.0 : (compact ? 56.0 : 64.0)));
        final gap = largePlaybackButtons
            ? 0.0
            : posterStyle
            ? 4.0 * posterScale
            : lyricStyle
            ? (phoneLyricStyle ? 8.0 : 4.0)
            : (dense ? 3.0 : (isCar ? 24.0 : (compact ? 5.0 : 9.0)));

        return TrackSwipeRegion(
          onNext: widget.player.next,
          onPrevious: widget.player.previous,
          enabled:
              !(AdaptiveLayout.isWatchSize(size) && size.longestSide < 600),
          child: Row(
            mainAxisAlignment: (lyricStyle && !phoneLyricStyle) || posterStyle
                ? MainAxisAlignment.spaceEvenly
                : MainAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: edgeButtonSize,
                child: IconButton(
                  tooltip: '${widget.player.playbackModeLabel}，点击切换',
                  color: phoneLyricStyle ? color.withValues(alpha: .64) : color,
                  iconSize: edgeIconSize,
                  padding: EdgeInsets.zero,
                  onPressed: () {
                    AppHaptics.selectionClick();
                    widget.player.cyclePlaybackMode();
                    Toast.show(
                      '已切换到${widget.player.playbackModeLabel}',
                      duration: const Duration(milliseconds: 1100),
                    );
                  },
                  icon: Icon(_playbackModeIcon(_playbackMode)),
                ),
              ),
              if (phoneLyricStyle) const Spacer() else SizedBox(width: gap),
              SizedBox.square(
                dimension: skipButtonSize,
                child: IconButton(
                  tooltip: '上一首',
                  color: color,
                  iconSize: skipIconSize,
                  padding: EdgeInsets.zero,
                  onPressed: _playerHapticAction(widget.player.previous),
                  icon: const Icon(Icons.skip_previous_rounded),
                ),
              ),
              SizedBox(width: gap),
              SizedBox.square(
                dimension: playButtonSize,
                child: Material(
                  color: widget.bright
                      ? Colors.white.withValues(alpha: .18)
                      : Theme.of(context).colorScheme.primaryContainer,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: _isPlaying ? '暂停' : '播放',
                    color: color,
                    iconSize: playIconSize,
                    padding: EdgeInsets.zero,
                    onPressed: _playerHapticAction(widget.player.togglePlay),
                    icon: _isPreparing || _isBuffering
                        ? Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox.square(
                                dimension: playIconSize,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: color,
                                ),
                              ),
                              Icon(
                                _isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: playIconSize * .65,
                              ),
                            ],
                          )
                        : Icon(
                            _isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                  ),
                ),
              ),
              SizedBox(width: gap),
              SizedBox.square(
                dimension: skipButtonSize,
                child: IconButton(
                  tooltip: '下一首',
                  color: color,
                  iconSize: skipIconSize,
                  padding: EdgeInsets.zero,
                  onPressed: _playerHapticAction(widget.player.next),
                  icon: const Icon(Icons.skip_next_rounded),
                ),
              ),
              if (phoneLyricStyle) const Spacer() else SizedBox(width: gap),
              SizedBox.square(
                dimension: edgeButtonSize,
                child: IconButton(
                  tooltip: '播放列表',
                  color: phoneLyricStyle ? color.withValues(alpha: .64) : color,
                  iconSize: edgeIconSize,
                  padding: EdgeInsets.zero,
                  onPressed: _playerHapticAction(widget.onQueue),
                  icon: const Icon(Icons.queue_music_rounded),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  IconData _playbackModeIcon(PlaybackMode mode) {
    return switch (mode) {
      PlaybackMode.playlistLoop => Icons.repeat_rounded,
      PlaybackMode.shuffle => Icons.shuffle_rounded,
      PlaybackMode.singleLoop => Icons.repeat_one_rounded,
    };
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.size,
    this.visualSize,
    this.iconColor = Colors.white,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final IconData icon;
  final Color iconColor;

  /// 传入后按钮按此边长渲染（手表等极小屏使用）；
  /// 为空时保持 IconButton 的默认尺寸与点击热区。
  final double? size;
  final double? visualSize;

  @override
  Widget build(BuildContext context) {
    final buttonSize = size;
    if (visualSize != null) {
      return Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkResponse(
            onTap: _playerHapticAction(onPressed),
            radius: (buttonSize ?? 44) / 2,
            child: SizedBox.square(
              dimension: buttonSize ?? 44,
              child: Center(
                child: Container(
                  width: visualSize,
                  height: visualSize,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: visualSize! * .6,
                    color: iconColor.withValues(
                      alpha: onPressed == null ? .4 : 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (buttonSize != null) {
      // IconButton 会补足 48dp 的最小点击热区，极小屏上会撑破布局，
      // 这里改用固定边长的 InkWell 自行控制尺寸。
      return Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.white.withValues(alpha: .14),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _playerHapticAction(onPressed),
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: buttonSize,
              child: Icon(
                icon,
                size: buttonSize * .62,
                color: iconColor.withValues(alpha: onPressed == null ? .4 : 1),
              ),
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: .14),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          color: iconColor,
          onPressed: _playerHapticAction(onPressed),
          icon: Icon(icon),
        ),
      ),
    );
  }
}

class _PosterActions extends StatelessWidget {
  const _PosterActions({
    required this.player,
    required this.auth,
    required this.song,
    this.onLyricSettings,
    this.showComment = false,
    this.vertical = false,
    this.singleRow = false,
    this.video,
  });

  final PlayerController player;
  final AuthController auth;
  final Song song;
  final VoidCallback? onLyricSettings;
  final bool showComment;
  final bool vertical;
  final bool singleRow;
  final MusicVideo? video;

  @override
  Widget build(BuildContext context) {
    final downloads = player.downloadController;
    return AnimatedBuilder(
      animation: Listenable.merge([player, ?downloads]),
      builder: (context, _) {
        final entry = downloads?.entryFor(song);
        final downloading = entry?.status == DownloadStatus.downloading;
        final downloaded = entry?.status == DownloadStatus.downloaded;
        final qualityLabel = switch (player.audioQuality) {
          AudioQuality.standard => '标准',
          AudioQuality.high => '高品质',
          AudioQuality.lossless => '无损',
        };
        final qualityBadge = switch (player.audioQuality) {
          AudioQuality.standard => 'SD',
          AudioQuality.high => 'HQ',
          AudioQuality.lossless => 'SQ',
        };
        final qualityColor = switch (player.audioQuality) {
          AudioQuality.standard => const Color(0xFFD5DDE5),
          AudioQuality.high => const Color(0xFF8DCAFF),
          AudioQuality.lossless => const Color(0xFFF6D48B),
        };
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: showComment ? 440 : 280),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final actions = <Widget>[
                  if (song.source == SongSource.kugou)
                    _PosterActionButton(
                      tooltip: player.isAccompaniment ? '切回原唱' : '播放伴奏',
                      icon: player.isMatchingAccompaniment
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Container(
                                height: 26,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: player.isAccompaniment
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.white.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: player.isAccompaniment
                                        ? Theme.of(context).colorScheme.primary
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
                                        color: Colors.white.withValues(
                                          alpha: .95,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                      onTap: player.isMatchingAccompaniment
                          ? null
                          : () {
                              unawaited(() async {
                                final requestedSong = player.currentSong;
                                final enabled = await player
                                    .toggleAccompaniment();
                                if (context.mounted &&
                                    identical(player.currentSong, requestedSong)) {
                                  if (enabled) {
                                    Toast.show(
                                      player.isAccompaniment
                                          ? '已开启K歌'
                                          : '已关闭K歌',
                                    );
                                  } else {
                                    final error = player.errorMessage;
                                    if (error != null) {
                                      Toast.error(error);
                                    } else {
                                      Toast.show('当前歌曲暂无可用伴奏');
                                    }
                                  }
                                }
                              }());
                            },
                    ),
                  _PosterActionButton(
                    tooltip: '添加到歌单',
                    icon: const Icon(Icons.playlist_add_rounded, size: 26),
                    onTap: () {
                      if (!auth.isLoggedIn) {
                        Toast.show('请先登录后添加到歌单');
                        return;
                      }
                      if (song.source != SongSource.kugou) {
                        Toast.show('当前音源暂不支持添加到歌单');
                        return;
                      }
                      showAddToPlaylistSheet(
                        context: context,
                        auth: auth,
                        song: song,
                      );
                    },
                  ),
                  _PosterActionButton(
                    tooltip: '当前音质：$qualityLabel，点击切换',
                    icon: Container(
                      width: 40,
                      height: 25,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: qualityColor.withValues(alpha: .12),
                        border: Border.all(
                          color: qualityColor.withValues(alpha: .85),
                          width: 1.2,
                        ),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            qualityBadge,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: qualityColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: .8,
                                ),
                          ),
                        ),
                      ),
                    ),
                    onTap: () => _showAudioQualityPicker(context, player),
                  ),
                  _PosterActionButton(
                    tooltip: downloaded
                        ? '已下载'
                        : downloading
                        ? '正在下载'
                        : '下载歌曲',
                    icon: downloading
                        ? SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(
                              value: (entry?.progress ?? 0) > 0
                                  ? entry!.progress
                                  : null,
                              strokeWidth: 2,
                              color: Colors.white70,
                            ),
                          )
                        : Icon(
                            downloaded
                                ? Icons.download_done_rounded
                                : Icons.file_download_outlined,
                            size: 26,
                          ),
                    onTap: () => downloadSongWithFeedback(
                      downloads: downloads,
                      song: song,
                      quality: player.audioQuality,
                    ),
                  ),
                  if (onLyricSettings != null)
                    _PosterActionButton(
                      tooltip: '歌词显示与字体设置',
                      icon: const Icon(Icons.text_fields_rounded, size: 26),
                      onTap: onLyricSettings!,
                    ),
                  if (showComment)
                    _PosterActionButton(
                      tooltip: '查看评论',
                      icon: const Icon(Icons.comment_outlined, size: 23),
                      onTap: () => openCommentPage(context, song, auth: auth),
                    ),
                  if (video case final mv?)
                    _ProgressMvButton(player: player, song: song, video: mv),
                ];
                if (vertical) {
                  return Wrap(
                    direction: Axis.vertical,
                    alignment: WrapAlignment.spaceEvenly,
                    runAlignment: WrapAlignment.spaceEvenly,
                    spacing: 4,
                    runSpacing: 8,
                    children: [
                      for (final action in actions)
                        SizedBox.square(dimension: 48, child: action),
                    ],
                  );
                }
                if (singleRow || constraints.maxWidth >= actions.length * 48) {
                  return Row(
                    children: [
                      for (final action in actions) Expanded(child: action),
                    ],
                  );
                }
                final columns = (constraints.maxWidth / 48).floor().clamp(
                  1,
                  actions.length,
                );
                final actionWidth = constraints.maxWidth / columns;
                return Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    for (final action in actions)
                      SizedBox(width: actionWidth, child: action),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _PosterActionButton extends StatelessWidget {
  const _PosterActionButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _playerHapticAction(onTap),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: SizedBox(
              height: 48,
              child: Center(
                child: IconTheme(
                  data: const IconThemeData(color: Colors.white70),
                  child: DefaultTextStyle(
                    style: const TextStyle(color: Colors.white70),
                    child: icon,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.page, this.compact = false});

  final int page;

  /// 手表等极小屏：缩小指示点与下边距，给内容多留几像素。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dotHeight = compact ? 4.0 : 6.0;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 4 : 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(2, (index) {
              final active = index == page;
              return AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                width: active ? (compact ? 12.0 : 18.0) : dotHeight,
                height: dotHeight,
                margin: EdgeInsets.symmetric(horizontal: compact ? 3 : 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: active ? .85 : .45),
                  border: Border.all(
                    color: Colors.black.withValues(alpha: .22),
                    width: .6,
                  ),
                  borderRadius: BorderRadius.circular(99),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// 歌词排版里的分组卡片：把每块设置收进一个圆角底卡，避免控件散落。
class _LyricSettingsCard extends StatelessWidget {
  const _LyricSettingsCard({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(12, 10, 12, 10),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 用 Material 而不是 Container 做底：卡片里含 SwitchListTile，
    // 若被 DecoratedBox 包住，ListTile 的水波纹与背景会画不出来并触发断言。
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .45)),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 分组卡片内的小标题。
class _LyricSheetGroupTitle extends StatelessWidget {
  const _LyricSheetGroupTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w800,
      letterSpacing: .3,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

/// 同卡片内两块设置之间的细分割线。
class _LyricSheetDivider extends StatelessWidget {
  const _LyricSheetDivider();

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    thickness: 1,
    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .35),
  );
}
