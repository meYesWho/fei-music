import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/shuffle_cycle.dart';
import '../core/lyric_timing.dart';
import '../models/music_models.dart';
import '../models/player_visual_style.dart';
import '../services/audio_effects_service.dart';
import '../services/audiobook_service.dart';
import '../services/cache_service.dart';
import '../services/cover_service.dart';
import '../services/desktop_lyrics_service.dart';
import '../services/music_api.dart';
import '../services/playback_failure.dart';
import '../services/local_lyrics_service.dart';
import '../services/music_audio_handler.dart';
import '../services/bluetooth_lyrics_service.dart';
import '../services/playback_history_service.dart';
import '../services/playback_stats_service.dart';
import '../services/super_lyric_service.dart';
import '../services/netease_image_provider.dart';
import 'download_controller.dart';
import 'local_music_controller.dart';

enum PlaybackMode { playlistLoop, shuffle, singleLoop }

class AudioEffectPreset {
  const AudioEffectPreset({required this.name, required this.levels});

  final String name;
  final List<int> levels;
}

class PlayerController extends ChangeNotifier {
  static const _listenTimeSettingKey = 'settings.add_listening_time_enabled';
  static const _audioQualitySettingKey = 'settings.audio_quality';
  static const _equalizerEnabledSettingKey = 'settings.equalizer_enabled';
  static const _equalizerLevelsSettingKey = 'settings.equalizer_levels';
  static const _equalizerPresetSettingKey = 'settings.equalizer_preset';
  static const _bassBoostEnabledSettingKey = 'settings.bass_boost_enabled';
  static const _bassBoostStrengthSettingKey = 'settings.bass_boost_strength';
  static const _audioInterruptionEnabledSettingKey =
      'settings.audio_interruption_enabled';
  static const _autoResumeAfterInterruptionSettingKey =
      'settings.auto_resume_after_interruption';
  static const _playbackSpeedSettingKey = 'settings.playback_speed';
  static const _desktopLyricsEnabledSettingKey =
      'settings.desktop_lyrics_enabled';
  static const _desktopLyricsSettingsKey = 'settings.desktop_lyrics_settings';
  static const _autoPlayOnStartupSettingKey = 'settings.auto_play_on_startup';
  static const _resumeLastPlaylistOnStartupSettingKey =
      'settings.resume_last_playlist_on_startup';
  static const _autoPlayOnDeviceConnectedSettingKey =
      'settings.auto_play_on_device_connected';
  static const _volumeNormalizationEnabledSettingKey =
      'settings.volume_normalization_enabled';
  static const _bluetoothLyricsEnabledSettingKey =
      'settings.bluetooth_lyrics_enabled';
  static const _keepScreenOnSettingKey = 'settings.keep_screen_on';
  static const _playerCoverStyleSettingKey = 'settings.player_cover_style';
  static const _playerBackgroundStyleSettingKey =
      'settings.player_background_style';
  static const _lyricBlurSettingKey = 'settings.lyric_blur_enabled';
  static const _drawLightLyricsSettingKey =
      'settings.draw_light_lyrics_enabled';
  static const _lyricPlaybackControlsSettingKey =
      'settings.lyric_playback_controls_enabled';
  static const _queueKey = 'playback.queue';
  static const _snapshotKey = 'playback.snapshot.v1';
  static const _currentSongKey = 'playback.current_song';
  static const _currentPositionKey = 'playback.current_position';
  static const _playbackModeKey = 'playback.mode';
  static const _queueSaveDebounceMs = 500;
  static const _positionSaveInterval = Duration(seconds: 5);
  static const _networkRecoveryProbeInterval = Duration(seconds: 5);
  static const _networkRecoveryDeadline = Duration(minutes: 10);
  static const _maxNetworkRecoveryAttempts = 4;
  static const _listenTimeReportInterval = Duration(minutes: 30);
  static const _listenTimeCheckInterval = Duration(minutes: 1);
  static const _defaultEqualizerLevels = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  static const equalizerPresets = [
    AudioEffectPreset(name: '平直', levels: _defaultEqualizerLevels),
    AudioEffectPreset(
      name: '流行',
      levels: [0, 250, 450, 350, 100, -100, 50, 300, 450, 500],
    ),
    AudioEffectPreset(
      name: '摇滚',
      levels: [500, 350, 150, -100, -250, -150, 150, 350, 550, 650],
    ),
    AudioEffectPreset(
      name: '人声',
      levels: [-250, -150, 0, 250, 500, 550, 350, 100, -100, -200],
    ),
    AudioEffectPreset(
      name: '低音',
      levels: [750, 650, 500, 250, 0, -100, -150, -200, -250, -300],
    ),
    AudioEffectPreset(
      name: '古典',
      levels: [350, 250, 100, 0, 150, 250, 300, 350, 250, 100],
    ),
    AudioEffectPreset(
      name: '电子',
      levels: [650, 450, 120, -120, -180, 100, 350, 550, 650, 700],
    ),
  ];

  /// 下载控制器（由 main.dart 在创建后注入，供 UI 访问下载功能）。
  DownloadController? downloadController;

  /// 缓存服务（由 main.dart 在创建后注入，用于歌词等缓存）。
  CacheService? cacheService;

  /// 本地音乐控制器（由 main.dart 在创建后注入，用于读取内嵌歌词等）。
  LocalMusicController? localMusic;

  PlayerController(
    this._api,
    this._audioHandler, {
    Future<bool> Function()? reacquireAudioFocus,
    AudioSession? audioSession,
  }) : _reacquireAudioFocus =
           reacquireAudioFocus ?? _defaultReacquireAudioFocus,
       _audioSession = audioSession {
    unawaited(_restoreSettings());
    unawaited(_superLyric.registerPublisher());
    _audioHandler.attachTransportControls(
      onNext: next,
      onPrevious: previous,
      onPlay: play,
      onPause: pause,
      onToggle: togglePlay,
      onSeek: seek,
    );
    _audioHandler.onPlayMediaId = (mediaId) async {
      final current = currentSong;
      if (current != null &&
          (current.hash.isEmpty ? current.id : current.hash) == mediaId) {
        await play();
        return;
      }
      final song = queue
          .where((song) => (song.hash.isEmpty ? song.id : song.hash) == mediaId)
          .firstOrNull;
      if (song == null) return;
      await playSong(song);
    };
    _desktopLyrics.setVisibilityChangedHandler(_handleDesktopLyricsVisibility);
    _positionSub = audioPlayer.positionStream.listen((value) {
      if (!_isSeeking && !_isChangingSource) {
        _setPositionBase(value, playing: isPlaying);
      }
      if (!_isChangingSource &&
          isPlaying &&
          value >= const Duration(seconds: 3)) {
        _failedSongs.clear();
      }
      _maybeCompleteFromPosition(value);
      _maybeStopClimaxPreview(value);
      _maybeSyncDesktopLyricFromPosition();
      _syncSuperLyricFromPosition();
      _syncBluetoothLyricsFromPosition();
      // position 高频变化仅推送到 positionNotifier，避免全量广播触发整页 rebuild
    });
    // The position stream sends timing anchors. Android's Choreographer
    // interpolates them at display refresh, so app frames need no platform call
    // (or permanent callback retaining this controller after disposal).
    _durationSub = audioPlayer.durationStream.listen((value) {
      duration = value ?? Duration.zero;
      notifyListeners();
    });
    _stateSub = audioPlayer.playerStateStream.listen((value) {
      isPlaying = value.playing;
      isBuffering =
          value.processingState == ProcessingState.loading ||
          value.processingState == ProcessingState.buffering;
      if (!_isSeeking && !_isChangingSource) {
        _setPositionBase(audioPlayer.position, playing: isPlaying);
      }
      if (!value.playing && !_isChangingSource && currentSong != null) {
        unawaited(_persistQueueState());
      }
      _syncListeningTimeTracker();
      _syncDesktopPlayState();
      notifyListeners();
    });
    _playbackErrorSub = audioPlayer.errorStream.listen((error) {
      if (_isChangingSource)
        return; // load failures are handled by their request.
      errorMessage = PlaybackFailure.messageFor(error);
      isBuffering = false;
      notifyListeners();
      if (_canRecoverNetworkPlayback) {
        _startNetworkPlaybackRecovery();
      } else {
        _scheduleFailureSkip(_songLoadSerial);
      }
    });
    _processingStateSub = audioPlayer.processingStateStream.distinct().listen((
      state,
    ) {
      if (state == ProcessingState.completed) {
        if (!_isChangingSource) {
          unawaited(_handleCompleted());
        }
      }
    });
    _androidAudioSessionSub = audioPlayer.androidAudioSessionIdStream.listen((
      sessionId,
    ) {
      _androidAudioSessionId = sessionId;
      unawaited(_refreshEqualizerConfig());
      unawaited(_applyEqualizer());
      unawaited(_applyBassBoost());
      unawaited(_applyVolumeNormalization());
    });
    unawaited(_setupAudioSessionListeners());
    unawaited(_refreshVolumeNormalizationSupport());
  }

  final MusicApi _api;
  final MusicAudioHandler _audioHandler;
  final AudioSession? _audioSession;
  final Future<bool> Function() _reacquireAudioFocus;

  static Future<bool> _defaultReacquireAudioFocus() async {
    final session = await AudioSession.instance;
    await session.setActive(false);
    return session.setActive(true);
  }

  /// 持久化设置恢复完成信号。
  ///
  /// 用于“开机自启播放”等依赖持久化开关值的流程等待设置加载完成，
  /// 避免在 [_restoreSettings] 完成前把开关误读为默认值。
  final Completer<void> _settingsRestored = Completer<void>();

  /// 设置（含开机自启开关）从本地恢复完成的 Future。
  Future<void> get settingsRestored => _settingsRestored.future;
  final AudioEffectsService _audioEffects = AudioEffectsService();
  final DesktopLyricsService _desktopLyrics = DesktopLyricsService();
  final PlaybackHistoryService _historyService = PlaybackHistoryService();
  final PlaybackStatsService _statsService = PlaybackStatsService();
  final SuperLyricService _superLyric = SuperLyricService();
  final BluetoothLyricsService _bluetoothLyrics = BluetoothLyricsService();

  AudioPlayer get audioPlayer => _audioHandler.audioPlayer;

  MusicApi get api => _api;

  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration?> _durationSub;
  late final StreamSubscription<PlayerState> _stateSub;
  late final StreamSubscription<PlayerException> _playbackErrorSub;
  late final StreamSubscription<ProcessingState> _processingStateSub;
  late final StreamSubscription<int?> _androidAudioSessionSub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<Set<AudioDevice>>? _devicesSub;
  Set<AudioDevice>? _previousDevices;
  Song? _interruptedSong;
  int? _interruptedIntentRevision;
  bool _resumeInterruptedPlayback = false;
  bool _iosAudioInterrupted = false;
  int _iosInterruptionRevision = 0;
  final Stopwatch _positionClock = Stopwatch();
  // 平滑位置的上一次取值：用于过滤位置流的小幅倒退（音频缓冲/时钟抖动），
  // 避免歌词高亮和卡拉OK进度出现回跳。seek/换歌的大跨度回退会重建基线。
  Duration _lastSmoothPosition = Duration.zero;
  final _shuffleCycle = ShuffleCycle<String>();
  final Set<String> _failedSongs = {};
  Timer? _failureSkipTimer;
  Timer? _networkRecoveryTimer;
  DateTime? _networkRecoveryDeadlineAt;
  Duration _networkRecoveryPosition = Duration.zero;
  int _networkRecoveryAttempts = 0;
  Future<void> _persistence = Future<void>.value();
  bool _restoringQueue = false;
  Duration? _pendingResumePosition;

  /// 高潮试听结束时间（播放到该时间自动暂停）。
  Duration? _climaxEndTime;

  /// 当前歌曲的高潮片段时间（用于进度条标记），可能为 null。
  SongClimax? climax;
  Timer? _completionFallbackTimer;
  Timer? _listenTimeTimer;
  Timer? _queueSaveTimer;
  Timer? _positionSaveTimer;
  Timer? _playCacheTimer;
  DateTime? _listenTimeStartedAt;
  Duration _pendingListenTime = Duration.zero;
  bool _isReportingListenTime = false;
  int _seekSerial = 0;
  bool _isSeeking = false;
  bool _isScrubbing = false;
  bool _isHandlingCompletion = false;
  AudiobookPlaybackSession? _audiobookSession;
  AudiobookPlaybackSession? get audiobookSession => _audiobookSession;
  bool _loadingAudiobookContinuation = false;
  bool _isPersonalFmActive = false;
  bool _isLoadingPersonalFm = false;
  int _personalFmRequestSerial = 0;
  String? _completedSongHash;
  bool _isAppForeground = true;
  bool _wasAppBackgrounded = false;
  Song? _songPlayingWhenBackgrounded;
  bool _isRecoveringForegroundAudio = false;
  int _playbackIntentRevision = 0;
  bool _desktopLyricsPreviewVisible = false;

  Song? currentSong;
  String? _originalPlaybackUrl;
  int _accompanimentRequestSerial = 0;
  String? accompanimentUrl;
  bool isAccompaniment = false;
  bool isMatchingAccompaniment = false;
  List<Song> queue = const [];
  List<LyricLine> lyrics = const [];
  PlaybackMode playbackMode = PlaybackMode.playlistLoop;
  Duration position = Duration.zero;

  /// 播放进度的高频通道。position 每 ~200ms 随音频 tick 变化，
  /// 若走 notifyListeners 会让所有订阅者全量 rebuild；改为独立
  /// ValueNotifier 后，只有进度条/时间等真正需要 position 的 UI 订阅它。
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  Duration duration = Duration.zero;
  bool isPlaying = false;
  bool isBuffering = false;
  bool isPreparing = false;
  bool _isChangingSource = false;
  int _songLoadSerial = 0;
  int _lyricsLoadSerial = 0;
  ({int requestSerial, int songSerial, Song song})? _pendingLyrics;
  bool _playWhenReady = false;
  bool addListeningTimeEnabled = true;
  bool keepScreenOnEnabled = false;
  bool lyricBlurEnabled = false;
  bool drawLightLyricsEnabled = false;
  bool lyricPlaybackControlsEnabled = true;
  PlayerCoverStyle playerCoverStyle = PlayerCoverStyle.classic;
  PlayerBackgroundStyle playerBackgroundStyle = PlayerBackgroundStyle.coverBlur;
  AudioQuality audioQuality = AudioQuality.high;

  /// Looks up and activates the server-provided accompaniment for the current song.
  Future<bool> toggleAccompaniment() async {
    final song = currentSong;
    if (song == null || isPreparing) return false;
    final requestSerial = ++_accompanimentRequestSerial;
    final songSerial = _songLoadSerial;
    final playbackIntentRevision = _playbackIntentRevision;
    bool isCurrent() =>
        !_isDisposed &&
        requestSerial == _accompanimentRequestSerial &&
        songSerial == _songLoadSerial &&
        identical(currentSong, song);

    isMatchingAccompaniment = true;
    errorMessage = null;
    notifyListeners();
    try {
      final switchingToAccompaniment = !isAccompaniment;
      String? url;
      if (switchingToAccompaniment) {
        url = accompanimentUrl ?? await _api.accompanimentUrl(song);
        if (!isCurrent()) return false;
        accompanimentUrl = url;
      } else {
        url = _originalPlaybackUrl;
      }
      if (url == null || url.isEmpty || !isCurrent()) return false;
      return await _switchPlaybackSource(
        url,
        song: song,
        accompaniment: switchingToAccompaniment,
        playbackIntentRevision: playbackIntentRevision,
        isCurrent: isCurrent,
      );
    } catch (error) {
      if (isCurrent()) errorMessage = PlaybackFailure.messageFor(error);
      return false;
    } finally {
      if (!_isDisposed && requestSerial == _accompanimentRequestSerial) {
        isMatchingAccompaniment = false;
        notifyListeners();
      }
    }
  }

  Future<bool> _switchPlaybackSource(
    String url, {
    required Song song,
    required bool accompaniment,
    required int playbackIntentRevision,
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return false;
    final targetPosition = smoothPosition;
    // A pause/play issued during lookup or source loading owns the final intent.
    if (playbackIntentRevision == _playbackIntentRevision) {
      _playWhenReady = isPlaying;
    }
    isPreparing = true;
    _isChangingSource = true;
    errorMessage = null;
    notifyListeners();
    try {
      await _audioHandler.pauseFromController();
      if (!isCurrent()) return false;
      await _audioHandler.loadSong(
        song: song,
        url: url,
        queueSongs: queue,
        queueIndex: currentIndex,
      );
      if (!isCurrent()) return false;
      if (targetPosition > Duration.zero) {
        await _audioHandler.seekFromController(_clampPosition(targetPosition));
        if (!isCurrent()) return false;
      }
      isAccompaniment = accompaniment;
      isPreparing = false;
      if (_playWhenReady) await _startAudioIfAllowed();
      if (!isCurrent()) return false;
      return true;
    } catch (error) {
      if (isCurrent()) errorMessage = PlaybackFailure.messageFor(error);
      return false;
    } finally {
      if (isCurrent()) {
        _isChangingSource = false;
        isPreparing = false;
        notifyListeners();
      }
    }
  }

  bool get isPersonalFmActive => _isPersonalFmActive;

  bool get isLoadingPersonalFm => _isLoadingPersonalFm;

  bool autoPlayOnStartupEnabled = false;
  bool resumeLastPlaylistOnStartupEnabled = false;
  double playbackSpeed = 1.0;
  bool equalizerEnabled = false;
  List<int> equalizerLevels = List<int>.of(_defaultEqualizerLevels);
  String equalizerPresetName = '平直';
  EqualizerConfig equalizerConfig = EqualizerConfig.fallback(
    _defaultEqualizerLevels,
  );
  bool bassBoostEnabled = false;
  double bassBoostStrength = 0.45;
  bool audioInterruptionEnabled = true;
  bool autoResumeAfterInterruption =
      defaultTargetPlatform == TargetPlatform.iOS;
  bool autoPlayOnDeviceConnected = false;
  bool volumeNormalizationEnabled = false;
  bool _isVolumeNormalizationSupported = false;
  bool _isDisposed = false;
  int _volumeNormalizationRevision = 0;
  bool get isVolumeNormalizationSupported => _isVolumeNormalizationSupported;
  bool bluetoothLyricsEnabled = true;
  bool desktopLyricsEnabled = false;
  DesktopLyricsSettings desktopLyricsSettings = const DesktopLyricsSettings();
  Timer? _autoResumeTimer;
  Duration? sleepTimerRemaining;
  Timer? _sleepTimer;
  DateTime? _sleepTimerEnd;
  bool _sleepFinishCurrentSong = false;
  bool _sleepFinishCurrentSongOption = false;
  String? errorMessage;
  int seekRevision = 0;
  int? _androidAudioSessionId;
  bool get isScrubbing => _isScrubbing;
  bool get isPlaybackRequested => isPreparing ? _playWhenReady : isPlaying;
  bool get isAudioEffectsSupported => _audioEffects.isAudioEffectsSupported;
  bool get isBassBoostSupported => _audioEffects.isBassBoostSupported;
  String get audioEffectsLabel {
    if (!isAudioEffectsSupported) {
      return '当前平台暂不支持';
    }
    if (equalizerEnabled) {
      return '均衡器：$equalizerPresetName';
    }
    if (bassBoostEnabled) {
      return 'Bass ${(bassBoostStrength * 100).round()}%';
    }
    return '关闭';
  }

  String get playbackSpeedLabel {
    if (playbackSpeed == playbackSpeed.roundToDouble()) {
      return '${playbackSpeed.round()}x';
    }
    return '${playbackSpeed}x';
  }

  Duration get smoothPosition {
    final raw = _isScrubbing
        ? position
        : (!isPlaying ? position : position + _positionClock.elapsed);
    var value = raw;
    if (value < Duration.zero) {
      value = Duration.zero;
    } else if (duration > Duration.zero && value > duration) {
      value = duration;
    }
    if (_isScrubbing) {
      // 拖动进度条时位置必须严格跟随手指。
      _lastSmoothPosition = value;
      return value;
    }
    if (value < _lastSmoothPosition) {
      if (_lastSmoothPosition - value > const Duration(milliseconds: 250)) {
        // 明显回退：视为 seek 或切歌，直接重建基线。
        _lastSmoothPosition = value;
      }
    } else {
      _lastSmoothPosition = value;
    }
    return _lastSmoothPosition;
  }

  int get currentIndex {
    final song = currentSong;
    if (song == null) {
      return -1;
    }
    final identicalIndex = queue.indexWhere((item) => identical(item, song));
    if (identicalIndex >= 0) {
      return identicalIndex;
    }
    return queue.indexWhere(
      (item) => _songIdentity(item) == _songIdentity(song),
    );
  }

  int get activeLyricIndex => activeLyricIndexAt(lyrics, smoothPosition);

  String get playbackModeLabel {
    return switch (playbackMode) {
      PlaybackMode.playlistLoop => '歌单循环',
      PlaybackMode.shuffle => '随机播放',
      PlaybackMode.singleLoop => '单曲循环',
    };
  }

  PlaybackMode cyclePlaybackMode() {
    _shuffleCycle.clear();
    playbackMode = switch (playbackMode) {
      PlaybackMode.playlistLoop => PlaybackMode.shuffle,
      PlaybackMode.shuffle => PlaybackMode.singleLoop,
      PlaybackMode.singleLoop => PlaybackMode.playlistLoop,
    };
    if (playbackMode == PlaybackMode.shuffle && queue.isNotEmpty) {
      final currentIdentity = currentSong == null
          ? null
          : _songIdentity(currentSong!);
      _shuffleCycle.reset(
        queue.map(_songIdentity).where((identity) => identity.isNotEmpty),
        current: currentIdentity,
      );
    }
    _saveQueueState();
    notifyListeners();
    return playbackMode;
  }

  Future<void> setAddListeningTimeEnabled(bool enabled) async {
    if (addListeningTimeEnabled == enabled) {
      return;
    }
    addListeningTimeEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_listenTimeSettingKey, enabled);
    if (!enabled) {
      _resetListeningTimeTracker();
    } else {
      _syncListeningTimeTracker();
    }
    notifyListeners();
  }

  Future<void> setKeepScreenOnEnabled(bool enabled) async {
    if (keepScreenOnEnabled == enabled) {
      return;
    }
    keepScreenOnEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keepScreenOnSettingKey, enabled);
    notifyListeners();
  }

  Future<void> setPlayerCoverStyle(PlayerCoverStyle style) async {
    if (playerCoverStyle == style) return;
    playerCoverStyle = style;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playerCoverStyleSettingKey, style.name);
    notifyListeners();
  }

  Future<void> setPlayerBackgroundStyle(PlayerBackgroundStyle style) async {
    if (playerBackgroundStyle == style) return;
    playerBackgroundStyle = style;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playerBackgroundStyleSettingKey, style.name);
    notifyListeners();
  }

  Future<void> setLyricBlurEnabled(bool enabled) async {
    if (lyricBlurEnabled == enabled) {
      return;
    }
    lyricBlurEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lyricBlurSettingKey, enabled);
    notifyListeners();
  }

  Future<void> setDrawLightLyricsEnabled(bool enabled) async {
    if (drawLightLyricsEnabled == enabled) return;
    drawLightLyricsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_drawLightLyricsSettingKey, enabled);
    notifyListeners();
  }

  Future<void> setLyricPlaybackControlsEnabled(bool enabled) async {
    if (lyricPlaybackControlsEnabled == enabled) return;
    lyricPlaybackControlsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lyricPlaybackControlsSettingKey, enabled);
    notifyListeners();
  }

  Future<void> playAudiobookChapter(
    Song song,
    AudiobookPlaybackSession session, {
    List<Song>? orderedSongs,
  }) {
    final playback = playSong(
      song,
      queue: List<Song>.of(orderedSongs ?? session.songs),
    );
    // Explicit visible/shuffled queues must not resume original-order pagination,
    // even when their contents happen to match the previous queue.
    _audiobookSession = orderedSongs == null ? session : null;
    return playback;
  }

  Future<void> _continueAudiobook() async {
    final session = _audiobookSession;
    if (session == null || _loadingAudiobookContinuation) return;
    final serial = _songLoadSerial;
    final intent = _playbackIntentRevision;
    final song = currentSong;
    _loadingAudiobookContinuation = true;
    try {
      var index = session.songs.indexWhere((item) => item.hash == song?.hash);
      // Empty/duplicate-only pages may still be followed by playable chapters.
      while (index == session.songs.length - 1 && session.hasMore) {
        await session.loadMore();
        if (_isDisposed ||
            serial != _songLoadSerial ||
            intent != _playbackIntentRevision ||
            _audiobookSession != session) {
          return;
        }
        index = session.songs.indexWhere((item) => item.hash == song?.hash);
      }
      if (index >= 0 && index + 1 < session.songs.length) {
        await playAudiobookChapter(session.songs[index + 1], session);
      }
    } catch (_) {
      if (!_isDisposed &&
          serial == _songLoadSerial &&
          _audiobookSession == session) {
        errorMessage = '章节加载失败，请重试';
        _completedSongHash = null;
        notifyListeners();
      }
    } finally {
      _loadingAudiobookContinuation = false;
    }
  }

  Future<void> playSong(
    Song song, {
    List<Song>? queue,
    bool preservePersonalFmSession = false,
    Duration startPosition = Duration.zero,
    bool automaticRecovery = false,
  }) async {
    if (_audiobookSession != null &&
        (queue != null && !_isSameQueue(queue, this.queue) ||
            !this.queue.any((item) => item.hash == song.hash))) {
      _audiobookSession = null;
    }
    _restoringQueue = false;
    _failureSkipTimer?.cancel();
    if (!automaticRecovery) _cancelNetworkPlaybackRecovery();
    if (!automaticRecovery) _failedSongs.clear();
    _playbackIntentRevision++;
    _pendingResumePosition = startPosition;
    _setPositionBase(startPosition, playing: false);
    final loadSerial = ++_songLoadSerial;
    _playWhenReady = true;
    final isPlayingWithinCurrentQueue =
        _isPersonalFmActive &&
        (queue == null ||
            identical(queue, this.queue) ||
            _isSameQueue(queue, this.queue));
    final shouldPreserveFm =
        preservePersonalFmSession || isPlayingWithinCurrentQueue;
    if (!shouldPreserveFm) {
      _isPersonalFmActive = false;
      _isLoadingPersonalFm = false;
      _personalFmRequestSerial++;
    }
    _climaxEndTime = null;
    climax = null;
    _completionFallbackTimer?.cancel();
    _playCacheTimer?.cancel();
    unawaited(downloadController?.cancelActivePlayCache());
    _completedSongHash = null;
    isPreparing = true;
    _isChangingSource = true;
    errorMessage = null;
    final replacesQueue =
        queue != null && queue.isNotEmpty && !_isSameQueue(queue, this.queue);
    currentSong = song;
    _originalPlaybackUrl = null;
    _accompanimentRequestSerial++;
    isMatchingAccompaniment = false;
    accompanimentUrl = null;
    isAccompaniment = false;
    _rememberPlaybackRequestDuringInterruption();
    if (queue != null && queue.isNotEmpty) {
      this.queue = queue;
    } else if (this.queue.isEmpty) {
      this.queue = [song];
    }
    final songIdentity = _songIdentity(song);
    if (replacesQueue) {
      _shuffleCycle.reset(
        this.queue.map(_songIdentity).where((identity) => identity.isNotEmpty),
        current: songIdentity,
      );
    } else if (songIdentity.isNotEmpty) {
      _shuffleCycle.markPlayed(songIdentity);
    }
    lyrics = const [];
    _lastDesktopLyricIndex = -1;
    _lastSuperLyricIndex = -1;
    _lastSuperLyricPlaying = true;
    _lastBluetoothLyricIndex = -1;
    _lastBluetoothPlaying = true;
    _saveQueueState();
    _startPositionSaving();
    notifyListeners();
    // 预缓存封面图，避免打开播放页时出现纯色背景闪烁
    _precacheCover(song);
    unawaited(_syncDesktopLyricsVisibility());
    unawaited(_loadClimax(song));
    // 歌词独立加载，音源失败或缓冲不应阻止歌词显示。
    unawaited(loadLyrics(song));

    try {
      // Stop the old song while resolving the next one. Only the latest
      // request may load a source or change preparation state.
      await _audioHandler.pauseFromController();
      if (loadSerial != _songLoadSerial) return;
      String url;
      String? networkUrl;
      final local = downloadController?.localPathFor(song, audioQuality);
      if (local != null) {
        url = local;
      } else if (song.source == SongSource.local) {
        url = song.id;
      } else {
        final playUrl = await _resolvePlayUrl(song);
        if (loadSerial != _songLoadSerial) return;
        if (playUrl.url.isEmpty) {
          throw PlaybackFailure(
            song.isCloudDrive
                ? '云盘歌曲暂时没有可播放地址'
                : song.source == SongSource.netease
                ? '网易云歌曲暂时没有可播放地址'
                : '这首歌暂时没有可播放地址',
          );
        }
        url = playUrl.url;
        networkUrl = playUrl.url;
      }
      await _audioHandler.loadSong(
        song: song,
        url: url,
        queueSongs: this.queue,
        queueIndex: currentIndex,
      );
      if (loadSerial != _songLoadSerial) return;
      _originalPlaybackUrl = url;
      _pushBluetoothLyricForCurrentLine(force: true);
      errorMessage = null; // 当前音源加载成功，清除被切换掉的旧音源错误。
      if (startPosition > Duration.zero) {
        await _audioHandler.seekFromController(_clampPosition(startPosition));
        if (loadSerial != _songLoadSerial) return;
      }
      _setPositionBase(_clampPosition(startPosition), playing: false);
      _pendingResumePosition = null;
      isPreparing = false;
      notifyListeners();
      if (_playWhenReady) await _startAudioIfAllowed();
      if (loadSerial != _songLoadSerial) return;
      // 记录播放历史与本地播放统计（后台执行，不阻塞播放）
      unawaited(_historyService.record(song));
      unawaited(_statsService.recordPlay(song));
      // 稳定播放 15 秒后再后台缓存（避免快速切歌重复消耗大量流量）
      if (networkUrl != null) {
        _schedulePlayCache(song, audioQuality, networkUrl);
      }
    } catch (error) {
      if (loadSerial != _songLoadSerial) return;
      errorMessage = PlaybackFailure.messageFor(error);
      isPreparing = false;
      notifyListeners();
      if (automaticRecovery && !_canRecoverNetworkPlayback) {
        _scheduleFailureSkip(loadSerial);
      }
    } finally {
      if (loadSerial == _songLoadSerial) {
        _isChangingSource = false;
        if (errorMessage == null) {
          _setPositionBase(audioPlayer.position, playing: isPlaying);
        }
        if (isPreparing) {
          isPreparing = false;
          notifyListeners();
        }
      }
    }
  }

  /// 启动固定为“红心 Radio + 根据口味”的私人 FM 会话。
  Future<bool> startPersonalFm({List<Song>? initialSongs}) async {
    if (_isLoadingPersonalFm) {
      return false;
    }

    _isLoadingPersonalFm = true;
    final requestSerial = ++_personalFmRequestSerial;
    errorMessage = null;
    notifyListeners();
    try {
      final songs = initialSongs?.isNotEmpty == true
          ? List<Song>.of(initialSongs!)
          : await _api.personalFm();
      if (requestSerial != _personalFmRequestSerial) {
        return false;
      }
      if (songs.isEmpty) {
        errorMessage = '暂时没有新的私人 FM 推荐';
        return false;
      }

      _isPersonalFmActive = true;
      await playSong(
        songs.first,
        queue: songs,
        preservePersonalFmSession: true,
      );
      return errorMessage == null;
    } catch (error) {
      if (requestSerial == _personalFmRequestSerial) {
        errorMessage = PlaybackFailure.messageFor(error);
      }
      return false;
    } finally {
      if (requestSerial == _personalFmRequestSerial) {
        _isLoadingPersonalFm = false;
        notifyListeners();
      }
    }
  }

  /// 预缓存歌曲封面到 Flutter ImageCache，打开播放页时可立即显示。
  ///
  /// 地址按显示尺寸规格化：网易云封面原图 1~2MB，取 `?param=480y480` 只有
  /// 300KB 左右（见 [CoverService.sized]）。歌曲完全没有封面时再按来源补取。
  void _precacheCover(Song song) {
    final coverUrl = CoverService.sized(song.coverUrl, 240);
    if (coverUrl != null && coverUrl.isNotEmpty) {
      _resolveCoverProvider(coverUrl);
      return;
    }
    unawaited(
      CoverService.instance.resolve(song).then((url) {
        if (url == null || url.isEmpty) return;
        _resolveCoverProvider(CoverService.sized(url, 240) ?? url);
      }),
    );
  }

  /// 按来源选择合适的 ImageProvider 预热。
  ///
  /// 网易云必须走 [NeteaseImageProvider]：它在 HttpClient 层用 `set` 覆盖
  /// User-Agent；用 `NetworkImage(headers:)` 会变成两个 User-Agent 而被 403。
  void _resolveCoverProvider(String url) {
    if (url.startsWith('content://')) return; // 本地封面走原生加载，不预缓存
    final ImageProvider provider = CoverService.isNeteaseImage(url)
        ? NeteaseImageProvider(url)
        : NetworkImage(url);
    provider.resolve(ImageConfiguration.empty);
  }

  /// 解析播放地址。
  ///
  /// - 云盘歌曲走 [MusicApi.cloudSongUrl]
  /// - 网易云歌曲使用外链地址
  /// - 其它歌曲走 [MusicApi.songUrl]，播放地址不可用时交由播放失败处理
  ///   跳过当前歌曲，不在后台切换到其它音质重试。
  Future<PlayUrl> _resolvePlayUrl(Song song) async {
    if (song.source == SongSource.local) {
      return PlayUrl(url: song.id, hash: song.hash);
    }
    if (song.isCloudDrive) {
      return _api.cloudSongUrl(song);
    }
    if (song.source == SongSource.netease) {
      // 网易云歌曲使用外链播放地址
      return PlayUrl(
        url: 'https://music.163.com/song/media/outer/url?id=${song.id}.mp3',
        hash: song.hash,
      );
    }

    return _api.songUrl(
      song,
      quality: audioQuality,
      hashOnly: _isPersonalFmActive,
    );
  }

  Future<bool> addToQueue(Song song) async {
    final songKey = _songIdentity(song);
    if (currentSong != null && songKey == _songIdentity(currentSong!))
      return false;
    final nextQueue = List<Song>.of(queue);
    final existingIndex = nextQueue.indexWhere(
      (item) => _songIdentity(item) == songKey,
    );
    if (existingIndex >= 0) {
      nextQueue.removeAt(existingIndex);
    }

    if (nextQueue.isEmpty) {
      nextQueue.add(song);
    } else {
      final index = currentIndex;
      final insertIndex = index < 0
          ? 0
          : (index + 1).clamp(0, nextQueue.length);
      nextQueue.insert(insertIndex, song);
    }

    queue = nextQueue;
    await _audioHandler.setSongQueue(
      queueSongs: queue,
      queueIndex: currentIndex,
      currentSong: currentSong,
    );
    _saveQueueState();
    notifyListeners();
    return true;
  }

  Future<void> setAudioQuality(
    AudioQuality quality, {
    bool reloadCurrent = false,
  }) async {
    final sameQuality = audioQuality == quality;
    if (sameQuality && !reloadCurrent) {
      return;
    }

    audioQuality = quality;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_audioQualitySettingKey, quality.apiValue);
    notifyListeners();

    if (reloadCurrent && currentSong != null && !sameQuality) {
      await _reloadCurrentSongForQuality();
    }
  }

  /// 开机自启播放开关当前是否已开启（从持久化存储读取）。
  ///
  /// 供启动流程判断是否需要预加载上次播放：开启时由首页自动播放逻辑
  /// 接管，避免两套加载流程竞争覆盖同一播放源。
  static Future<bool> isAutoPlayOnStartup() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoPlayOnStartupSettingKey) ?? false;
  }

  /// “恢复上次播放列表”开关当前是否已开启（从持久化存储读取）。
  static Future<bool> isResumeLastPlaylistOnStartup() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_resumeLastPlaylistOnStartupSettingKey) ?? false;
  }

  /// 开关开机自启播放（推荐歌单）。
  ///
  /// 与“恢复上次播放列表”互斥：开启时自动关闭另一项，两项只能启用其一。
  Future<void> setAutoPlayOnStartupEnabled(bool enabled) async {
    if (autoPlayOnStartupEnabled == enabled) return;
    autoPlayOnStartupEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoPlayOnStartupSettingKey, enabled);
    if (enabled && resumeLastPlaylistOnStartupEnabled) {
      resumeLastPlaylistOnStartupEnabled = false;
      await prefs.setBool(_resumeLastPlaylistOnStartupSettingKey, false);
    }
    notifyListeners();
  }

  /// 开关“打开应用时自动加载并播放上一次播放的列表”。
  ///
  /// 与“开机自启播放（推荐歌单）”互斥：开启时自动关闭另一项，保持只启用其一。
  Future<void> setResumeLastPlaylistOnStartupEnabled(bool enabled) async {
    if (resumeLastPlaylistOnStartupEnabled == enabled) return;
    resumeLastPlaylistOnStartupEnabled = enabled;
    if (enabled && autoPlayOnStartupEnabled) {
      autoPlayOnStartupEnabled = false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_autoPlayOnStartupSettingKey, false);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_resumeLastPlaylistOnStartupSettingKey, enabled);
    notifyListeners();
  }

  /// 开关连接新音频设备自动播放功能。
  Future<void> setAutoPlayOnDeviceConnected(bool enabled) async {
    if (autoPlayOnDeviceConnected == enabled) return;
    autoPlayOnDeviceConnected = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoPlayOnDeviceConnectedSettingKey, enabled);
    notifyListeners();
  }

  /// 开关音量均衡功能。
  Future<void> setVolumeNormalizationEnabled(bool enabled) async {
    if (enabled && !isVolumeNormalizationSupported) return;
    if (volumeNormalizationEnabled == enabled) return;
    volumeNormalizationEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_volumeNormalizationEnabledSettingKey, enabled);
    await _applyVolumeNormalization();
    notifyListeners();
  }

  /// 车载蓝牙歌词功能是否受支持（仅 Android）。
  bool get isBluetoothLyricsSupported =>
      BluetoothLyricsService.isSupportedPlatform;

  /// 开关车载蓝牙歌词功能。
  Future<void> setBluetoothLyricsEnabled(bool enabled) async {
    if (bluetoothLyricsEnabled == enabled) return;
    bluetoothLyricsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_bluetoothLyricsEnabledSettingKey, enabled);
    // 关闭时，清理残留广播
    if (!enabled && currentSong != null) {
      unawaited(
        _bluetoothLyrics.broadcastMetaChanged(
          title: currentSong!.title,
          artist: currentSong!.artist,
          album: currentSong!.albumName,
          lyric: '',
          position: position,
          duration: currentSong!.duration ?? Duration.zero,
          playing: isPlaying,
          trackIndex: currentIndex,
          listSize: queue.length,
        ),
      );
      _audioHandler.updateLyricMetadata(lyricText: null);
    } else if (enabled) {
      // 打开时立即推送一次当前状态
      _pushBluetoothLyricForCurrentLine(force: true);
    }
    notifyListeners();
  }

  /// 读取本地播放统计。
  Future<PlaybackStats> getPlaybackStats() => _statsService.getStats();

  /// 清空本地播放统计。
  Future<void> clearPlaybackStats() => _statsService.clear();

  /// 读取播放历史。
  Future<List<Song>> getPlaybackHistory({int limit = 100}) =>
      _historyService.getHistory(limit: limit);

  /// 读取播放历史总数（轻量计数，不反序列化 Song 对象）。
  Future<int> getPlaybackHistoryCount() => _historyService.count();

  /// 清空播放历史。
  Future<void> clearPlaybackHistory() => _historyService.clear();

  Future<void> setPlaybackSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 3.0);
    if ((playbackSpeed - clamped).abs() < 0.001) {
      return;
    }
    playbackSpeed = clamped;
    await audioPlayer.setSpeed(clamped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_playbackSpeedSettingKey, clamped);
    notifyListeners();
  }

  Future<void> setBassBoostEnabled(bool enabled) async {
    if (bassBoostEnabled == enabled) {
      return;
    }
    bassBoostEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_bassBoostEnabledSettingKey, enabled);
    await _applyBassBoost();
    notifyListeners();
  }

  Future<void> setBassBoostStrength(
    double strength, {
    bool persist = true,
  }) async {
    final nextStrength = strength.clamp(0.0, 1.0);
    if ((bassBoostStrength - nextStrength).abs() < 0.001) {
      if (persist) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble(_bassBoostStrengthSettingKey, nextStrength);
      }
      return;
    }
    bassBoostStrength = nextStrength;
    if (bassBoostEnabled) {
      unawaited(_applyBassBoost());
    }
    notifyListeners();

    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_bassBoostStrengthSettingKey, nextStrength);
    }
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    if (equalizerEnabled == enabled) {
      return;
    }
    equalizerEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_equalizerEnabledSettingKey, enabled);
    await _applyEqualizer();
    notifyListeners();
  }

  Future<void> setEqualizerBandLevel(
    int index,
    int levelMillibels, {
    bool persist = true,
  }) async {
    if (index < 0 || index >= equalizerLevels.length) {
      return;
    }
    final clamped = levelMillibels.clamp(
      equalizerConfig.minMillibels,
      equalizerConfig.maxMillibels,
    );
    if (equalizerLevels[index] == clamped) {
      if (persist) {
        await _persistEqualizer();
      }
      return;
    }
    equalizerLevels = List<int>.of(equalizerLevels)..[index] = clamped;
    equalizerPresetName = '自定义';
    if (equalizerEnabled) {
      unawaited(_applyEqualizer());
    }
    notifyListeners();

    if (persist) {
      await _persistEqualizer();
    }
  }

  Future<void> applyEqualizerPreset(AudioEffectPreset preset) async {
    equalizerPresetName = preset.name;
    equalizerLevels = _levelsForBandCount(
      preset.levels,
      equalizerLevels.length,
    );
    await _persistEqualizer();
    if (equalizerEnabled) {
      await _applyEqualizer();
    }
    notifyListeners();
  }

  Future<void> resetEqualizer() async {
    await applyEqualizerPreset(equalizerPresets.first);
  }

  Future<void> loadLyrics(Song song) async {
    final requestSerial = ++_lyricsLoadSerial;
    final songSerial = _songLoadSerial;
    _pendingLyrics = (
      requestSerial: requestSerial,
      songSerial: songSerial,
      song: song,
    );
    try {
      await _loadLyrics(song, requestSerial, songSerial);
    } finally {
      if (_pendingLyrics?.requestSerial == requestSerial) {
        _pendingLyrics = null;
      }
    }
  }

  Future<void> _loadLyrics(Song song, int requestSerial, int songSerial) async {
    bool isCurrentRequest() =>
        requestSerial == _lyricsLoadSerial &&
        songSerial == _songLoadSerial &&
        currentSong?.hash == song.hash;
    final cache = cacheService;
    final cacheKey = 'cache_lyric_${song.hash}';

    if (song.source == SongSource.local) {
      final lines = await LocalLyricsService(
        api: _api,
        cache: cache,
        embeddedLyricsReader: localMusic?.getEmbeddedLyrics,
      ).load(song);
      if (isCurrentRequest()) {
        lyrics = lines;
        notifyListeners();
        _syncDesktopLyrics();
        if (lines.isNotEmpty) _pushBluetoothLyricForCurrentLine(force: true);
      }
      return;
    }

    // 1. 先读缓存，命中则立即显示（无感）
    if (cache != null) {
      try {
        final cached = await cache.read<List<LyricLine>>(
          cacheKey,
          decode: (json) => (json['lines'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(LyricLine.fromCache)
              .toList(),
          ttl: const Duration(days: 30),
        );
        if (cached != null &&
            !listEquals(lyrics, cached.data) &&
            isCurrentRequest()) {
          lyrics = cached.data;
          notifyListeners();
          _syncDesktopLyrics();
          if (lyrics.isNotEmpty) _pushBluetoothLyricForCurrentLine(force: true);
        }
      } catch (_) {}
    }

    // 2. 后台静默刷新
    try {
      final fresh = await _api.lyrics(song);
      if (!isCurrentRequest()) return; // 已切歌或有更新请求，丢弃
      // Empty remote responses must not erase usable lyrics already shown
      // from cache (including a transient upstream lookup failure).
      if (fresh.isEmpty && lyrics.isNotEmpty) return;
      if (!listEquals(lyrics, fresh)) {
        lyrics = fresh;
        notifyListeners();
        if (fresh.isNotEmpty) _pushBluetoothLyricForCurrentLine(force: true);
      }
      // 只缓存有效歌词，临时空响应下次切回时仍可重试。
      if (cache != null && fresh.isNotEmpty) {
        unawaited(
          cache.write(cacheKey, {
            'lines': fresh.map((l) => l.toCache()).toList(),
          }),
        );
      }
    } catch (_) {
      if (isCurrentRequest() && lyrics.isEmpty) {
        lyrics = const [];
        notifyListeners();
      }
    }
    if (isCurrentRequest()) {
      _syncDesktopLyrics();
    }
  }

  Future<void> togglePlay() async {
    _cancelNetworkPlaybackRecovery();
    if (_iosAudioInterrupted && !isPreparing) {
      await play();
      return;
    }
    _playbackIntentRevision++;
    try {
      if (isPreparing) {
        _playWhenReady = !_playWhenReady;
        if (_playWhenReady) _rememberPlaybackRequestDuringInterruption();
        if (!_playWhenReady) await _audioHandler.pauseFromController();
        notifyListeners();
        return;
      }
      if (audioPlayer.playing &&
          errorMessage != PlaybackFailure.audioFocusUnavailable) {
        _playWhenReady = false;
        await _audioHandler.pauseFromController();
        unawaited(_persistQueueState());
      } else {
        await _playCurrentSource();
      }
    } catch (error) {
      errorMessage = PlaybackFailure.messageFor(error);
      notifyListeners();
      _scheduleFailureSkip(_songLoadSerial);
    }
  }

  Future<void> _playCurrentSource({bool audioSessionActive = false}) async {
    final song = currentSong;
    final focusDenied = errorMessage == PlaybackFailure.audioFocusUnavailable;
    if (song != null &&
        ((!focusDenied && errorMessage != null) ||
            audioPlayer.processingState == ProcessingState.idle)) {
      await playSong(
        song,
        preservePersonalFmSession: _isPersonalFmActive,
        startPosition: _pendingResumePosition ?? smoothPosition,
      );
      return;
    }
    if (!focusDenied) errorMessage = null;
    _playWhenReady = true;
    if (audioPlayer.processingState == ProcessingState.completed) {
      await _audioHandler.seekFromController(Duration.zero);
      // A cancelled continuation may have consumed this chapter's earlier
      // completion. Replaying it must allow a fresh completion event.
      _completedSongHash = null;
    }
    await _startAudioIfAllowed(
      audioSessionActive: audioSessionActive,
      restartOutput: focusDenied && audioPlayer.playing,
    );
  }

  /// 当前歌曲是否支持高潮片段。
  ///
  /// 只有酷狗提供 `/song/climax`；网易云的 hash 是 `ne_<id>`，接口只返回
  /// 空对象 `{}`，本地歌曲同理，所以直接判定不支持，避免点了才报错。
  bool get isClimaxSupported {
    final song = currentSong;
    if (song == null) return false;
    if (song.source != SongSource.kugou) return false;
    return song.hash.isNotEmpty && !song.hash.startsWith('ne_');
  }

  /// 试听当前歌曲的高潮片段：定位到高潮开始并播放，到高潮结束自动暂停。
  /// 返回是否成功（无高潮片段或失败时返回 false）。
  Future<bool> playClimaxPreview() async {
    final song = currentSong;
    if (song == null || !isClimaxSupported) return false;
    try {
      // 切歌时已经预取过就直接用，避免每次点击都多打一次接口
      final cached = climax;
      final data = cached != null && cached.isValid
          ? cached
          : await _api.songClimax(song.hash);
      if (data == null) return false;
      climax = data;
      _climaxEndTime = data.endTime;
      await seek(data.startTime);
      await play();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 高潮试听播放到结束时间时自动暂停。
  void _maybeStopClimaxPreview(Duration value) {
    final end = _climaxEndTime;
    if (end == null || value < end) return;
    _climaxEndTime = null;
    unawaited(pause());
  }

  /// 异步获取当前歌曲高潮时间，用于进度条标记（失败静默）。
  Future<void> _loadClimax(Song song) async {
    // 网易云 / 本地歌曲没有高潮数据，不发无效请求
    if (song.source != SongSource.kugou ||
        song.hash.isEmpty ||
        song.hash.startsWith('ne_')) {
      if (currentSong?.hash == song.hash && climax != null) {
        climax = null;
        notifyListeners();
      }
      return;
    }
    try {
      final result = await _api.songClimax(song.hash);
      if (currentSong?.hash != song.hash) return;
      climax = result;
      notifyListeners();
    } catch (_) {
      if (currentSong?.hash == song.hash) {
        climax = null;
      }
    }
  }

  Future<void> play() async {
    _playbackIntentRevision++;
    _failureSkipTimer?.cancel();
    _cancelNetworkPlaybackRecovery();
    if (_iosAudioInterrupted) {
      _playWhenReady = true;
      _rememberPlaybackRequestDuringInterruption();
      notifyListeners();
      if (!isPreparing) {
        await _resumeIosInterruptedPlayback(allowInBackground: true);
      }
      return;
    }
    if (isPreparing) {
      _playWhenReady = true;
      notifyListeners();
      return;
    }
    if (!audioPlayer.playing ||
        errorMessage == PlaybackFailure.audioFocusUnavailable) {
      await togglePlay();
    }
  }

  Future<void> pause() async {
    _playbackIntentRevision++;
    _playWhenReady = false;
    _failureSkipTimer?.cancel();
    _cancelNetworkPlaybackRecovery();
    unawaited(_persistQueueState());
    if (isPreparing) {
      await _audioHandler.pauseFromController();
      notifyListeners();
      return;
    }
    if (audioPlayer.playing) {
      await togglePlay();
    }
  }

  void previewSeek(Duration position) {
    _isScrubbing = true;
    _isSeeking = true;
    _setPositionBase(position, playing: false);
    notifyListeners();
  }

  Future<void> seek(Duration position) async {
    final serial = ++_seekSerial;
    final target = _clampPosition(position);
    seekRevision++;
    _isScrubbing = false;
    _isSeeking = true;
    _setPositionBase(target, playing: isPlaying);
    notifyListeners();

    try {
      await _audioHandler.seekFromController(target);
      if (serial != _seekSerial) {
        return;
      }
      _setPositionBase(target, playing: isPlaying);
      _pendingResumePosition = null;
      unawaited(_persistQueueState());
      notifyListeners();
    } finally {
      if (serial == _seekSerial) {
        _isSeeking = false;
        _isScrubbing = false;
      }
    }
  }

  Future<void> next() async {
    if (_audiobookSession != null) {
      await _continueAudiobook();
      return;
    }
    if (_isPersonalFmActive && _isAtQueueEnd) {
      await _loadNextPersonalFmBatch(isOverplay: false);
      return;
    }
    final nextSong = _nextSong();
    if (nextSong == null) return;
    await playSong(
      nextSong,
      queue: queue,
      preservePersonalFmSession: _isPersonalFmActive,
    );
  }

  Future<void> previous() async {
    final prevSong = _previousSong();
    if (prevSong != null) {
      await playSong(
        prevSong,
        queue: queue,
        preservePersonalFmSession: _isPersonalFmActive,
      );
    } else {
      await seek(Duration.zero);
    }
  }

  Future<void> _handleCompleted() async {
    if (_isHandlingCompletion || currentSong == null) return;
    if (_completedSongHash == currentSong!.hash) return;
    _isHandlingCompletion = true;
    _completionFallbackTimer?.cancel();
    _completedSongHash = currentSong!.hash;

    try {
      if (_sleepFinishCurrentSong) {
        _sleepFinishCurrentSong = false;
        _sleepFinishCurrentSongOption = false;
        sleepTimerRemaining = null;
        notifyListeners();
        unawaited(_audioHandler.pauseFromController());
        return;
      }

      // Windows 上 just_audio_windows 的 WinRT MediaPlayer 在触发 completed
      // 事件时，native 回调仍在后台线程执行。若立即调用 setUrl() 加载新音源，
      // 会与 COM 平台线程产生竞态，导致 "Lost connection to device" 进程崩溃。
      // 延迟 100ms 让 native 层完成 completed 状态的清理，再切换到下一首。
      if (Platform.isWindows) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        // 延迟后重新检查状态，避免在延迟期间用户手动切歌
        if (_completedSongHash != currentSong?.hash) return;
      }

      if (_isPersonalFmActive && _isAtQueueEnd) {
        await _loadNextPersonalFmBatch(isOverplay: true);
        return;
      }

      if (_audiobookSession != null) {
        await _continueAudiobook();
        return;
      }

      if (!_isPersonalFmActive && playbackMode == PlaybackMode.singleLoop) {
        _completedSongHash = null;
        await _audioHandler.seekFromController(Duration.zero);
        await _startAudioIfAllowed();
        return;
      }

      final nextSong = _nextSong();
      if (nextSong == null) {
        await _audioHandler.seekFromController(Duration.zero);
        return;
      }
      await playSong(
        nextSong,
        queue: queue,
        preservePersonalFmSession: _isPersonalFmActive,
        automaticRecovery: true,
      );
    } finally {
      _isHandlingCompletion = false;
    }
  }

  void _maybeCompleteFromPosition(Duration value) {
    if (_isSeeking ||
        _isScrubbing ||
        _isChangingSource ||
        _failureSkipTimer?.isActive == true ||
        !isPlaying ||
        duration <= Duration.zero) {
      return;
    }
    if (audioPlayer.processingState == ProcessingState.completed) {
      return;
    }

    final remaining = duration - value;
    if (remaining.inMilliseconds <= 750 &&
        (_completionFallbackTimer?.isActive != true)) {
      final delay =
          (remaining > Duration.zero ? remaining : Duration.zero) +
          const Duration(milliseconds: 180);
      _completionFallbackTimer = Timer(delay, () {
        if (!isPlaying || _isSeeking || _isScrubbing) return;
        final currentPosition = audioPlayer.position;
        if (duration > Duration.zero &&
            duration - currentPosition <= const Duration(milliseconds: 220)) {
          unawaited(_handleCompleted());
        }
      });
    }
  }

  Future<void> _reloadCurrentSongForQuality() async {
    final song = currentSong;
    if (song == null) {
      return;
    }

    final loadSerial = ++_songLoadSerial;
    _accompanimentRequestSerial++;
    isMatchingAccompaniment = false;
    _isChangingSource = true;
    // A new source revision cancels a lyric request started by playSong.
    // Reattach pending lyrics to this revision without clearing visible lyrics.
    if (lyrics.isEmpty) unawaited(loadLyrics(song));
    _playWhenReady = isPlaybackRequested;
    final targetPosition = smoothPosition;
    isPreparing = true;
    errorMessage = null;
    notifyListeners();

    try {
      String url;
      String? networkUrl;
      final local = downloadController?.localPathFor(song, audioQuality);
      if (local != null) {
        url = local;
      } else if (song.source == SongSource.local) {
        url = song.id;
      } else {
        final playUrl = await _resolvePlayUrl(song);
        if (loadSerial != _songLoadSerial) return;
        if (playUrl.url.isEmpty) {
          throw Exception('当前音质暂时没有可播放地址');
        }
        url = playUrl.url;
        networkUrl = playUrl.url;
      }
      await _audioHandler.loadSong(
        song: song,
        url: url,
        queueSongs: queue,
        queueIndex: currentIndex,
      );
      if (loadSerial != _songLoadSerial) return;
      _originalPlaybackUrl = url;
      isAccompaniment = false;
      if (targetPosition > Duration.zero) {
        await _audioHandler.seekFromController(_clampPosition(targetPosition));
        if (loadSerial != _songLoadSerial) return;
      }
      if (_playWhenReady) {
        await _startAudioIfAllowed();
      }
      if (loadSerial != _songLoadSerial) return;
      // 切音质稳定播放后再后台缓存
      if (networkUrl != null) {
        _schedulePlayCache(song, audioQuality, networkUrl);
      }
    } catch (error) {
      if (loadSerial != _songLoadSerial) return;
      errorMessage = PlaybackFailure.messageFor(error);
      _scheduleFailureSkip(loadSerial);
    } finally {
      if (loadSerial == _songLoadSerial) {
        _isChangingSource = false;
        if (errorMessage == null)
          _setPositionBase(audioPlayer.position, playing: isPlaying);
        isPreparing = false;
        notifyListeners();
      }
    }
  }

  Future<void> _setupAudioSessionListeners() async {
    try {
      await settingsRestored;
      if (_isDisposed) return;
      final session = _audioSession ?? await AudioSession.instance;
      await session.configure(_audioSessionConfiguration);
      if (_isDisposed) return;
      _interruptionSub = session.interruptionEventStream.listen((event) {
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          _handleIosInterruption(event);
          return;
        }
        if (event.begin) {
          // 打断开始：系统可能已自动暂停播放器。
          // 若开启了"阻止打断"，立即恢复播放以对抗暂停。
          if (!audioInterruptionEnabled && isPlaying && currentSong != null) {
            _autoResumeTimer?.cancel();
            _autoResumeTimer = Timer(const Duration(milliseconds: 300), () {
              if (!isPlaying && currentSong != null) {
                unawaited(_startAudioIfAllowed());
              }
            });
          }
        } else {
          // 打断结束：若开启了"自动恢复"或"阻止打断"，恢复播放。
          if ((autoResumeAfterInterruption || (!audioInterruptionEnabled)) &&
              currentSong != null) {
            _autoResumeTimer?.cancel();
            _autoResumeTimer = Timer(const Duration(milliseconds: 500), () {
              if (!isPlaying && currentSong != null) {
                unawaited(_startAudioIfAllowed());
              }
            });
          }
        }
      });
      _becomingNoisySub = session.becomingNoisyEventStream.listen((_) {
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          // An unplugged headset must not resume through the phone speaker.
          _autoResumeTimer?.cancel();
          _resumeInterruptedPlayback = false;
          _playbackIntentRevision++;
          _playWhenReady = false;
          unawaited(_audioHandler.pauseFromController());
          return;
        }
        if (!audioInterruptionEnabled) {
          // 阻止打断模式下忽略耳机拔出
          return;
        }
        if (autoResumeAfterInterruption && currentSong != null) {
          _autoResumeTimer?.cancel();
          _autoResumeTimer = Timer(const Duration(milliseconds: 500), () {
            if (!isPlaying && currentSong != null) {
              unawaited(_startAudioIfAllowed());
            }
          });
        }
      });
      _previousDevices = await session.getDevices();
      if (_isDisposed) return;
      _devicesSub = session.devicesStream.listen((devices) {
        if (_previousDevices != null) {
          final addedDevices = devices.difference(_previousDevices!);
          if (addedDevices.isNotEmpty) {
            // ignore: experimental_member_use
            final hasNewAudioDevice = addedDevices.any(
              (d) =>
                  d.isOutput &&
                  (
                  // ignore: experimental_member_use
                  d.type == AudioDeviceType.bluetoothA2dp ||
                      // ignore: experimental_member_use
                      d.type == AudioDeviceType.bluetoothLe ||
                      // ignore: experimental_member_use
                      d.type == AudioDeviceType.bluetoothSco ||
                      // ignore: experimental_member_use
                      d.type == AudioDeviceType.wiredHeadset ||
                      // ignore: experimental_member_use
                      d.type == AudioDeviceType.wiredHeadphones ||
                      // ignore: experimental_member_use
                      d.type == AudioDeviceType.carAudio),
            );

            if (hasNewAudioDevice &&
                autoPlayOnDeviceConnected &&
                currentSong != null &&
                !isPlaying) {
              _autoResumeTimer?.cancel();
              final song = currentSong;
              final revision = _playbackIntentRevision;
              _autoResumeTimer = Timer(const Duration(milliseconds: 500), () {
                if (!_isDisposed &&
                    !isPlaying &&
                    identical(currentSong, song) &&
                    revision == _playbackIntentRevision) {
                  unawaited(play());
                }
              });
            }
          }
        }
        _previousDevices = devices;
      });
    } catch (_) {
      // AudioSession not available on this platform
    }
  }

  void _handleIosInterruption(AudioInterruptionEvent event) {
    if (event.begin) {
      _autoResumeTimer?.cancel();
      _iosInterruptionRevision++;
      if (_iosAudioInterrupted) return;
      _iosAudioInterrupted = true;
      _interruptedSong = currentSong;
      _interruptedIntentRevision = _playbackIntentRevision;
      _resumeInterruptedPlayback =
          currentSong != null &&
          (isPlaybackRequested || _playWhenReady) &&
          (autoResumeAfterInterruption || !audioInterruptionEnabled);
      // iOS interruptions (calls/Siri) cannot be overridden while active.
      _playWhenReady = false;
      unawaited(_audioHandler.pauseFromController());
      return;
    }
    if (!_iosAudioInterrupted || event.type != AudioInterruptionType.pause) {
      return;
    }
    if (!_resumeInterruptedPlayback ||
        _interruptedIntentRevision != _playbackIntentRevision) {
      _clearIosInterruption();
      return;
    }
    // The system permits an automatic attempt even while backgrounded.
    _autoResumeTimer?.cancel();
    _autoResumeTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(
        _resumeIosInterruptedPlayback(allowInBackground: true, retry: true),
      );
    });
  }

  void _rememberPlaybackRequestDuringInterruption() {
    if (!_iosAudioInterrupted) return;
    _interruptedSong = currentSong;
    _interruptedIntentRevision = _playbackIntentRevision;
    _resumeInterruptedPlayback = true;
  }

  Future<void> _startAudioIfAllowed({
    bool audioSessionActive = false,
    bool restartOutput = false,
  }) async {
    if (_iosAudioInterrupted) {
      await _resumeIosInterruptedPlayback();
      return;
    }
    final intent = _playbackIntentRevision;
    final load = _songLoadSerial;
    final interruption = _iosInterruptionRevision;
    bool isCurrent() =>
        !_isDisposed &&
        intent == _playbackIntentRevision &&
        load == _songLoadSerial &&
        interruption == _iosInterruptionRevision;
    final mobile =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    if (!audioSessionActive && mobile) {
      final activated = await _activatePlaybackSession();
      if (!isCurrent()) return;
      if (!activated) {
        _playWhenReady = false;
        _reportAudioFocusFailure();
        return;
      }
    }
    if (restartOutput) {
      await _audioHandler.pauseFromController();
      if (!isCurrent()) return;
    }
    final hadFocusFailure =
        errorMessage == PlaybackFailure.audioFocusUnavailable;
    if (hadFocusFailure) errorMessage = null;
    await _audioHandler.playFromController();
    if (hadFocusFailure && isCurrent()) notifyListeners();
  }

  Future<bool> _activatePlaybackSession() async {
    try {
      final session = _audioSession ?? await AudioSession.instance;
      return await session.setActive(true);
    } catch (_) {
      return false;
    }
  }

  void _reportAudioFocusFailure() {
    errorMessage = PlaybackFailure.audioFocusUnavailable;
    notifyListeners();
  }

  void _clearIosInterruption() {
    _autoResumeTimer?.cancel();
    _iosAudioInterrupted = false;
    _resumeInterruptedPlayback = false;
    _interruptedSong = null;
    _interruptedIntentRevision = null;
  }

  Future<void> _resumeIosInterruptedPlayback({
    bool allowInBackground = false,
    bool retry = false,
  }) async {
    final song = _interruptedSong;
    final intentRevision = _interruptedIntentRevision;
    final interruptionRevision = _iosInterruptionRevision;
    bool canResume() =>
        !_isDisposed &&
        (_isAppForeground || allowInBackground) &&
        _iosAudioInterrupted &&
        _resumeInterruptedPlayback &&
        song != null &&
        identical(currentSong, song) &&
        intentRevision == _playbackIntentRevision &&
        interruptionRevision == _iosInterruptionRevision;

    if (!canResume()) return;
    final activated = await _activatePlaybackSession();
    if (!canResume()) return;
    if (!activated) {
      if (retry) {
        _autoResumeTimer?.cancel();
        _autoResumeTimer = Timer(const Duration(milliseconds: 500), () {
          if (canResume()) {
            unawaited(
              _resumeIosInterruptedPlayback(
                allowInBackground: allowInBackground,
              ),
            );
          }
        });
      } else {
        _reportAudioFocusFailure();
      }
      return;
    }

    _clearIosInterruption();
    _playWhenReady = true;
    if (!isPreparing) await _playCurrentSource(audioSessionActive: true);
  }

  /// 根据打断设置生成 AudioSessionConfiguration。
  ///
  /// 阻止打断时使用 [AndroidAudioFocusGainType.gain] 并禁用 androidWillPauseWhenDucked，
  /// 向系统声明不希望被其他 App 打断。同时配合 interruptionEventStream 中的
  /// 主动恢复播放作为双保险。
  AudioSessionConfiguration get _audioSessionConfiguration {
    if (audioInterruptionEnabled) {
      return const AudioSessionConfiguration.music();
    }
    // 阻止打断模式：声明需要独占音频焦点，不因降音暂停
    return const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playback,
      avAudioSessionMode: AVAudioSessionMode.defaultMode,
      androidAudioAttributes: AndroidAudioAttributes(
        contentType: AndroidAudioContentType.music,
        usage: AndroidAudioUsage.media,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
      // 不因其他 App 降音而暂停
      androidWillPauseWhenDucked: false,
    );
  }

  Future<void> setAudioInterruptionEnabled(bool enabled) async {
    if (audioInterruptionEnabled == enabled) return;
    audioInterruptionEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_audioInterruptionEnabledSettingKey, enabled);
    // 设置变更后立即重新配置 AudioSession，使新策略生效
    unawaited(_reconfigureAudioSession());
    notifyListeners();
  }

  /// 重新配置 AudioSession 以应用最新的打断策略。
  Future<void> _reconfigureAudioSession() async {
    try {
      final session = _audioSession ?? await AudioSession.instance;
      await session.configure(_audioSessionConfiguration);
    } catch (_) {
      // AudioSession not available on this platform
    }
  }

  Future<void> setAutoResumeAfterInterruption(bool enabled) async {
    if (autoResumeAfterInterruption == enabled) return;
    autoResumeAfterInterruption = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoResumeAfterInterruptionSettingKey, enabled);
    notifyListeners();
  }

  Future<void> setDesktopLyricsEnabled(bool enabled) async {
    if (desktopLyricsEnabled == enabled) return;
    desktopLyricsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_desktopLyricsEnabledSettingKey, enabled);
    notifyListeners();

    if (enabled) {
      final hasPermission = await _desktopLyrics.checkPermission();
      if (!hasPermission) {
        desktopLyricsEnabled = false;
        await prefs.setBool(_desktopLyricsEnabledSettingKey, false);
        notifyListeners();
        await _desktopLyrics.requestPermission();
        return;
      }
      final song = currentSong;
      if (song != null) {
        await _syncDesktopLyricsVisibility();
      }
    } else {
      await _desktopLyrics.hide();
    }
  }

  bool get _shouldShowDesktopLyrics {
    return desktopLyricsEnabled &&
        currentSong != null &&
        (!_isAppForeground || _desktopLyricsPreviewVisible);
  }

  Future<void> _syncDesktopLyricsVisibility() async {
    if (!_shouldShowDesktopLyrics) {
      await _desktopLyrics.hide();
      return;
    }

    final song = currentSong;
    if (song == null) return;
    final shown = await _desktopLyrics.show(
      title: song.title,
      artist: song.artist,
    );
    if (shown) {
      _syncDesktopLyrics();
      _syncDesktopPlayState();
      _syncDesktopKaraokeProgress();
    }
  }

  void _syncDesktopLyrics() {
    if (!_shouldShowDesktopLyrics) return;
    final index = activeLyricIndex;
    if (lyrics.isEmpty) {
      _desktopLyrics.updateLyrics(current: '', next: '');
      return;
    }
    final current = lyrics[index.clamp(0, lyrics.length - 1)].text;
    final nextIndex = index + 1;
    final next = nextIndex < lyrics.length ? lyrics[nextIndex].text : '';
    _desktopLyrics.updateLyrics(current: current, next: next);
  }

  void _syncDesktopPlayState() {
    if (!_shouldShowDesktopLyrics) return;
    _desktopLyrics.updatePlayState(isPlaying: isPlaying);
  }

  int _lastDesktopLyricIndex = -1;
  int _lastSuperLyricIndex = -1;
  // 初始为 false：App 启动时通常处于暂停态，若初始为 true，
  // 首个 position tick 就会向系统发送一次无意义的 stop/playstate 广播。
  bool _lastSuperLyricPlaying = false;
  int _lastBluetoothLyricIndex = -1;
  bool _lastBluetoothPlaying = false;

  void _maybeSyncDesktopLyricFromPosition() {
    if (!_shouldShowDesktopLyrics || lyrics.isEmpty) return;
    final index = activeLyricIndex;
    if (index != _lastDesktopLyricIndex) {
      _lastDesktopLyricIndex = index;
      _syncDesktopLyrics();
    }
    // Karaoke progress for current line
    _syncDesktopKaraokeProgress();
  }

  void _syncSuperLyricFromPosition() {
    if (currentSong == null) return;
    if (lyrics.isEmpty) {
      // 无歌词时仅处理播放状态变化
      if (!isPlaying && _lastSuperLyricPlaying) {
        _lastSuperLyricPlaying = false;
        _lastSuperLyricIndex = -1;
        unawaited(_superLyric.sendStop());
      } else if (isPlaying && !_lastSuperLyricPlaying) {
        _lastSuperLyricPlaying = true;
      }
      return;
    }
    final index = activeLyricIndex;
    // 行变化且正在播放 → 发歌词
    final lineChanged = isPlaying && (index != _lastSuperLyricIndex);
    // 从暂停切到播放 → 重新发送当前行
    final resumed = isPlaying && !_lastSuperLyricPlaying;
    if (lineChanged || resumed) {
      _lastSuperLyricIndex = index;
      _lastSuperLyricPlaying = true;
      final clampedIndex = index.clamp(0, lyrics.length - 1);
      final line = lyrics[clampedIndex];
      final lineEndTime =
          line.time +
          (line.duration ??
              _estimatedLineDuration(clampedIndex) ??
              Duration.zero);
      unawaited(
        _superLyric.sendLyric(
          song: currentSong!,
          line: line,
          lineEndTime: lineEndTime,
        ),
      );
    } else if (!isPlaying && _lastSuperLyricPlaying) {
      // 切到暂停：发送 stop
      _lastSuperLyricPlaying = false;
      unawaited(_superLyric.sendStop());
    }
  }

  /// 位置流中的车载蓝牙歌词同步入口。
  void _syncBluetoothLyricsFromPosition() {
    if (!bluetoothLyricsEnabled) return;
    if (currentSong == null) return;
    final index = lyrics.isEmpty ? -1 : activeLyricIndex;
    final lineChanged = index != _lastBluetoothLyricIndex;
    final playingChanged = isPlaying != _lastBluetoothPlaying;
    // 状态或行变化时推送
    if (lineChanged || playingChanged) {
      _pushBluetoothLyricForCurrentLine(
        index: index,
        forcePlayState: playingChanged,
      );
    }
  }

  /// 推送当前行歌词到车载蓝牙（MediaSession extras + 系统广播）。
  ///
  /// - [force]：忽略行/状态缓存直接发送一次（用于用户刚打开开关时）
  /// - [index]：当前歌词行索引，-1 表示无歌词；默认取 activeLyricIndex
  /// - [forcePlayState]：即使行未变也发送 playStateChanged 广播
  void _pushBluetoothLyricForCurrentLine({
    bool force = false,
    int? index,
    bool forcePlayState = false,
  }) {
    if (!bluetoothLyricsEnabled || currentSong == null) return;
    final song = currentSong!;
    if (!_audioHandler.hasMediaItemFor(song)) return;
    final resolvedIndex = index ?? (lyrics.isEmpty ? -1 : activeLyricIndex);
    // 行变化判定基准快照（下方 if/else 会更新 _lastBluetoothLyricIndex）
    final prevIndex = _lastBluetoothLyricIndex;

    final String lyricText;
    final String? translationText;
    final String? romanizationText;
    if (lyrics.isEmpty || resolvedIndex < 0) {
      lyricText = '';
      translationText = null;
      romanizationText = null;
      _lastBluetoothLyricIndex = -1;
    } else {
      final clampedIndex = resolvedIndex.clamp(0, lyrics.length - 1);
      final line = lyrics[clampedIndex];
      lyricText = line.text;
      translationText = line.translation;
      romanizationText = line.romanization;
      _lastBluetoothLyricIndex = clampedIndex;
    }

    _lastBluetoothPlaying = isPlaying;

    // 1. MediaSession extras 歌词字段（部分 App/Xposed 读取 MediaSession）
    _audioHandler.updateLyricMetadata(
      lyricText: lyricText.isEmpty ? null : lyricText,
      translationText: translationText,
      romanizationText: romanizationText,
    );

    // 2. 系统广播 + 各 App 自定义广播
    // 行变化判定必须用快照对比：不能用恒真的 lyricText.isNotEmpty，
    // 否则 lineChanged 恒真、forcePlayState 分支永远无法执行，
    // 播放/暂停状态广播会被静默吞掉。
    final lineChanged = force || prevIndex != _lastBluetoothLyricIndex;
    if (lineChanged) {
      unawaited(
        _bluetoothLyrics.broadcastMetaChanged(
          title: song.title,
          artist: song.artist,
          album: song.albumName,
          lyric: lyricText,
          position: position,
          duration: song.duration ?? Duration.zero,
          playing: isPlaying,
          trackIndex: currentIndex,
          listSize: queue.length,
        ),
      );
    }
    // 播放/暂停状态变化独立发送，不依赖行是否变化。
    if (forcePlayState) {
      unawaited(
        _bluetoothLyrics.broadcastPlayStateChanged(
          title: song.title,
          artist: song.artist,
          album: song.albumName,
          position: position,
          duration: song.duration ?? Duration.zero,
          playing: isPlaying,
        ),
      );
    }
  }

  void _syncDesktopKaraokeProgress() {
    if (!_shouldShowDesktopLyrics || lyrics.isEmpty) return;
    final index = activeLyricIndex;
    final line = lyrics[index.clamp(0, lyrics.length - 1)];
    final position = smoothPosition;
    final lineDuration = line.duration ?? _estimatedLineDuration(index);

    if (line.words.isEmpty) {
      // No word-level data: estimate progress from line duration
      final lineStart = line.time.inMilliseconds;
      final lineDurationMs = lineDuration?.inMilliseconds ?? 0;
      if (lineDurationMs > 0) {
        final elapsed = position.inMilliseconds - lineStart;
        final progress = (elapsed / lineDurationMs).clamp(0.0, 1.0);
        _desktopLyrics.updateKaraokeProgress(
          progress: progress,
          lineDuration: lineDuration,
          isPlaying: isPlaying,
        );
      } else {
        _desktopLyrics.updateKaraokeProgress(
          progress: 1.0,
          lineDuration: null,
          isPlaying: isPlaying,
        );
      }
    } else {
      // Word-level: find active word and compute progress
      final lineStart = line.time.inMilliseconds;
      final lineDurationMs = lineDuration?.inMilliseconds ?? 0;
      if (lineDurationMs > 0) {
        final elapsed = position.inMilliseconds - lineStart;
        final progress = (elapsed / lineDurationMs).clamp(0.0, 1.0);
        _desktopLyrics.updateKaraokeProgress(
          progress: progress,
          lineDuration: lineDuration,
          isPlaying: isPlaying,
        );
      }
    }
  }

  Duration? _estimatedLineDuration(int index) {
    if (index < 0 || index >= lyrics.length) {
      return null;
    }
    final explicit = lyrics[index].duration;
    if (explicit != null && explicit > Duration.zero) {
      return explicit;
    }
    if (index + 1 < lyrics.length) {
      final nextDuration = lyrics[index + 1].time - lyrics[index].time;
      if (nextDuration > Duration.zero) {
        return nextDuration;
      }
    }
    if (duration > lyrics[index].time) {
      final tailDuration = duration - lyrics[index].time;
      if (tailDuration > Duration.zero) {
        return tailDuration;
      }
    }
    return null;
  }

  Future<void> updateDesktopLyricsSettings(
    DesktopLyricsSettings settings,
  ) async {
    desktopLyricsSettings = settings;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _desktopLyricsSettingsKey,
      jsonEncode(settings.toMap()),
    );
    notifyListeners();
    await _desktopLyrics.updateSettings(settings);
  }

  bool get isDesktopLyricsSupported => DesktopLyricsService.isSupportedPlatform;

  void setAppForeground(bool isForeground, {bool backgrounded = true}) {
    if (_isDisposed) return;
    if (!isForeground && backgrounded && !_wasAppBackgrounded) {
      _wasAppBackgrounded = true;
      _songPlayingWhenBackgrounded = isPlaying ? currentSong : null;
    }
    if (_isAppForeground == isForeground) return;
    _isAppForeground = isForeground;
    if (isForeground) {
      final song = _songPlayingWhenBackgrounded;
      _songPlayingWhenBackgrounded = null;
      final wasBackgrounded = _wasAppBackgrounded;
      _wasAppBackgrounded = false;
      final current = currentSong;
      final pending = _pendingLyrics;
      final lyricsLoading =
          pending != null &&
          pending.songSerial == _songLoadSerial &&
          identical(pending.song, current);
      if (wasBackgrounded &&
          current != null &&
          lyrics.isEmpty &&
          !lyricsLoading) {
        unawaited(loadLyrics(current));
      }
      if (_iosAudioInterrupted) {
        // An ambiguous or missing end event can be reconciled on return.
        unawaited(_resumeIosInterruptedPlayback(retry: true));
      } else if (wasBackgrounded &&
          defaultTargetPlatform == TargetPlatform.android &&
          song != null &&
          identical(currentSong, song) &&
          isPlaying) {
        unawaited(_reactivateAudioAfterForeground(song));
      }
    }
    if (desktopLyricsEnabled) {
      _desktopLyrics.setAppForeground(isForeground: isForeground);
      unawaited(_syncDesktopLyricsVisibility());
    }
  }

  Future<void> _reactivateAudioAfterForeground(Song song) async {
    if (_isRecoveringForegroundAudio) return;
    _isRecoveringForegroundAudio = true;
    final loadSerial = _songLoadSerial;
    final playbackIntentRevision = _playbackIntentRevision;
    bool isStillCurrent() =>
        identical(currentSong, song) &&
        loadSerial == _songLoadSerial &&
        playbackIntentRevision == _playbackIntentRevision;
    try {
      final activated = await _reacquireAudioFocus();
      if (!_isAppForeground || !isStillCurrent() || !isPlaying) return;
      if (!activated) {
        _reportAudioFocusFailure();
        return;
      }
      // just_audio.play() is a no-op while it still reports playing.
      // Pausing then playing sends a fresh native request at its current position.
      await _audioHandler.pauseFromController();
      // Once we pause for recovery, finish even if the screen turns off.
      // Track and intent revisions still cancel a user pause or track change.
      if (!isStillCurrent()) return;
      await _startAudioIfAllowed(audioSessionActive: true);
    } catch (error) {
      if (isStillCurrent()) {
        errorMessage = PlaybackFailure.messageFor(error);
        notifyListeners();
      }
    } finally {
      _isRecoveringForegroundAudio = false;
    }
  }

  Future<void> setDesktopLyricsPreviewVisible(bool visible) async {
    if (_desktopLyricsPreviewVisible == visible) return;
    _desktopLyricsPreviewVisible = visible;
    await _syncDesktopLyricsVisibility();
  }

  Future<void> _handleDesktopLyricsVisibility({
    required bool visible,
    required bool userClosed,
  }) async {
    if (!userClosed || !desktopLyricsEnabled) {
      return;
    }
    desktopLyricsEnabled = false;
    _desktopLyricsPreviewVisible = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_desktopLyricsEnabledSettingKey, false);
    notifyListeners();
  }

  Future<bool> checkDesktopLyricsPermission() =>
      _desktopLyrics.checkPermission();

  Future<void> requestDesktopLyricsPermission() =>
      _desktopLyrics.requestPermission();

  bool get isSleepTimerActive =>
      sleepTimerRemaining != null && sleepTimerRemaining! > Duration.zero;

  bool get isSleepFinishCurrentSong => _sleepFinishCurrentSong;
  bool get sleepFinishCurrentSongOption => _sleepFinishCurrentSongOption;

  /// Set a sleep timer that pauses playback immediately or after current song finishes when it expires.
  void setSleepTimer(Duration duration, {bool finishCurrentSong = false}) {
    _sleepFinishCurrentSongOption = finishCurrentSong;
    _sleepFinishCurrentSong = false;
    _sleepTimer?.cancel();
    _sleepTimerEnd = DateTime.now().add(duration);
    sleepTimerRemaining = duration;
    notifyListeners();

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final end = _sleepTimerEnd;
      if (end == null) return;
      final remaining = end.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        if (_sleepFinishCurrentSongOption) {
          _sleepTimer?.cancel();
          _sleepTimer = null;
          _sleepTimerEnd = null;
          _sleepFinishCurrentSong = true;
          notifyListeners();
        } else {
          _executeSleepTimer();
        }
      } else {
        sleepTimerRemaining = remaining;
        notifyListeners();
      }
    });
  }

  /// Set a sleep timer that finishes the current song, then stops.
  void setSleepTimerFinishSong(Duration duration) {
    setSleepTimer(duration, finishCurrentSong: true);
  }

  /// Update the sleep timer finish song option dynamically.
  void updateSleepTimerOption(bool finishCurrentSong) {
    if (_sleepTimer != null || _sleepFinishCurrentSong) {
      _sleepFinishCurrentSongOption = finishCurrentSong;
      // If the timer has already expired and is waiting for song to finish,
      // and they turn it OFF, we should stop immediately.
      if (!finishCurrentSong && _sleepFinishCurrentSong) {
        _executeSleepTimer();
      } else {
        notifyListeners();
      }
    }
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerEnd = null;
    _sleepFinishCurrentSong = false;
    _sleepFinishCurrentSongOption = false;
    sleepTimerRemaining = null;
    notifyListeners();
  }

  void _executeSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerEnd = null;
    _sleepFinishCurrentSong = false;
    _sleepFinishCurrentSongOption = false;
    sleepTimerRemaining = null;
    notifyListeners();
    unawaited(_audioHandler.pauseFromController());
  }

  Future<void> _restoreSettings() async {
    final prefs = await SharedPreferences.getInstance();
    addListeningTimeEnabled =
        prefs.getBool(_listenTimeSettingKey) ?? addListeningTimeEnabled;
    keepScreenOnEnabled =
        prefs.getBool(_keepScreenOnSettingKey) ?? keepScreenOnEnabled;
    playerCoverStyle = PlayerCoverStyle.fromStorage(
      prefs.getString(_playerCoverStyleSettingKey),
    );
    playerBackgroundStyle = PlayerBackgroundStyle.fromStorage(
      prefs.getString(_playerBackgroundStyleSettingKey),
    );
    lyricBlurEnabled = prefs.getBool(_lyricBlurSettingKey) ?? lyricBlurEnabled;
    drawLightLyricsEnabled =
        prefs.getBool(_drawLightLyricsSettingKey) ?? drawLightLyricsEnabled;
    lyricPlaybackControlsEnabled =
        prefs.getBool(_lyricPlaybackControlsSettingKey) ??
        lyricPlaybackControlsEnabled;
    audioQuality = AudioQuality.fromApiValue(
      prefs.getString(_audioQualitySettingKey) ?? audioQuality.apiValue,
    );
    autoPlayOnStartupEnabled =
        prefs.getBool(_autoPlayOnStartupSettingKey) ?? autoPlayOnStartupEnabled;
    resumeLastPlaylistOnStartupEnabled =
        prefs.getBool(_resumeLastPlaylistOnStartupSettingKey) ??
        resumeLastPlaylistOnStartupEnabled;
    equalizerEnabled =
        prefs.getBool(_equalizerEnabledSettingKey) ?? equalizerEnabled;
    equalizerPresetName =
        prefs.getString(_equalizerPresetSettingKey) ?? equalizerPresetName;
    equalizerLevels = _restoreEqualizerLevels(
      prefs.getString(_equalizerLevelsSettingKey),
    );
    equalizerConfig = EqualizerConfig.fallback(equalizerLevels);
    bassBoostEnabled =
        prefs.getBool(_bassBoostEnabledSettingKey) ?? bassBoostEnabled;
    bassBoostStrength =
        prefs.getDouble(_bassBoostStrengthSettingKey) ?? bassBoostStrength;
    audioInterruptionEnabled =
        prefs.getBool(_audioInterruptionEnabledSettingKey) ??
        audioInterruptionEnabled;
    autoResumeAfterInterruption =
        prefs.getBool(_autoResumeAfterInterruptionSettingKey) ??
        autoResumeAfterInterruption;
    autoPlayOnDeviceConnected =
        prefs.getBool(_autoPlayOnDeviceConnectedSettingKey) ??
        autoPlayOnDeviceConnected;
    volumeNormalizationEnabled =
        prefs.getBool(_volumeNormalizationEnabledSettingKey) ??
        volumeNormalizationEnabled;
    bluetoothLyricsEnabled =
        prefs.getBool(_bluetoothLyricsEnabledSettingKey) ??
        bluetoothLyricsEnabled;
    playbackSpeed = prefs.getDouble(_playbackSpeedSettingKey) ?? playbackSpeed;
    desktopLyricsEnabled =
        prefs.getBool(_desktopLyricsEnabledSettingKey) ?? desktopLyricsEnabled;
    final dlSettingsRaw = prefs.getString(_desktopLyricsSettingsKey);
    if (dlSettingsRaw != null && dlSettingsRaw.isNotEmpty) {
      try {
        final map = jsonDecode(dlSettingsRaw);
        if (map is Map<String, dynamic>) {
          desktopLyricsSettings = DesktopLyricsSettings.fromMap(map);
        }
      } catch (_) {}
    }
    unawaited(audioPlayer.setSpeed(playbackSpeed));
    if (desktopLyricsEnabled) {
      unawaited(_desktopLyrics.updateSettings(desktopLyricsSettings));
    }
    _syncListeningTimeTracker();
    unawaited(_refreshEqualizerConfig());
    unawaited(_applyEqualizer());
    unawaited(_applyBassBoost());
    unawaited(_applyVolumeNormalization());
    notifyListeners();
    if (!_settingsRestored.isCompleted) {
      _settingsRestored.complete();
    }
  }

  List<int> _restoreEqualizerLevels(String? raw) {
    if (raw == null || raw.isEmpty) {
      return List<int>.of(_defaultEqualizerLevels);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final levels = decoded
            .whereType<num>()
            .map((value) => value.round())
            .toList();
        if (levels.isNotEmpty) {
          return _levelsForBandCount(levels, _defaultEqualizerLevels.length);
        }
      }
    } catch (_) {}
    return List<int>.of(_defaultEqualizerLevels);
  }

  Future<void> _persistEqualizer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_equalizerEnabledSettingKey, equalizerEnabled);
    await prefs.setString(_equalizerPresetSettingKey, equalizerPresetName);
    await prefs.setString(
      _equalizerLevelsSettingKey,
      jsonEncode(equalizerLevels),
    );
  }

  Future<void> _refreshEqualizerConfig() async {
    if (!isAudioEffectsSupported) {
      return;
    }
    final config = await _audioEffects.equalizerConfig(
      audioSessionId:
          _androidAudioSessionId ?? audioPlayer.androidAudioSessionId,
    );
    if (config == null || config.bands.isEmpty) {
      return;
    }
    equalizerConfig = config;
    if (equalizerLevels.length != config.bands.length) {
      equalizerLevels = _levelsForBandCount(
        equalizerLevels,
        config.bands.length,
      );
      unawaited(_persistEqualizer());
    }
    notifyListeners();
  }

  Future<void> _applyEqualizer() async {
    if (!isAudioEffectsSupported) {
      return;
    }
    await _audioEffects.configureEqualizer(
      audioSessionId:
          _androidAudioSessionId ?? audioPlayer.androidAudioSessionId,
      enabled: equalizerEnabled,
      levels: equalizerLevels,
    );
  }

  Future<void> _applyBassBoost() async {
    if (!isBassBoostSupported) {
      return;
    }

    await _audioEffects.configureBassBoost(
      audioSessionId:
          _androidAudioSessionId ?? audioPlayer.androidAudioSessionId,
      enabled: bassBoostEnabled,
      strength: bassBoostStrength,
    );
  }

  Future<void> _refreshVolumeNormalizationSupport() async {
    final supported = await _audioEffects.isVolumeNormalizationSupported();
    await settingsRestored;
    if (_isDisposed) return;
    _isVolumeNormalizationSupported = supported;
    if (!supported && volumeNormalizationEnabled) {
      volumeNormalizationEnabled = false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_volumeNormalizationEnabledSettingKey, false);
    }
    if (_isDisposed) return;
    await _applyVolumeNormalization();
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _applyVolumeNormalization() async {
    if (_isDisposed) return;
    final revision = ++_volumeNormalizationRevision;
    if (!isAudioEffectsSupported) {
      return;
    }

    final sessionId =
        _androidAudioSessionId ?? audioPlayer.androidAudioSessionId;
    final enabled =
        volumeNormalizationEnabled && isVolumeNormalizationSupported;
    // A session is only available after the native player has been loaded.
    if (enabled && (sessionId == null || sessionId <= 0)) return;
    final applied = await _audioEffects.configureVolumeNormalization(
      audioSessionId: sessionId,
      enabled: enabled,
    );
    if (!applied &&
        !_isDisposed &&
        revision == _volumeNormalizationRevision &&
        enabled &&
        volumeNormalizationEnabled &&
        sessionId ==
            (_androidAudioSessionId ?? audioPlayer.androidAudioSessionId)) {
      volumeNormalizationEnabled = false;
      _isVolumeNormalizationSupported = false;
      final prefs = await SharedPreferences.getInstance();
      if (_isDisposed || revision != _volumeNormalizationRevision) return;
      await prefs.setBool(_volumeNormalizationEnabledSettingKey, false);
      if (_isDisposed || revision != _volumeNormalizationRevision) return;
      await _audioEffects.configureVolumeNormalization(
        audioSessionId: sessionId,
        enabled: false,
      );
      if (!_isDisposed) notifyListeners();
    }
  }

  void _syncListeningTimeTracker() {
    final shouldTrack =
        addListeningTimeEnabled && isPlaying && currentSong != null;
    if (shouldTrack) {
      _listenTimeStartedAt ??= DateTime.now();
      _listenTimeTimer ??= Timer.periodic(
        _listenTimeCheckInterval,
        (_) => unawaited(_maybeReportListeningTime()),
      );
      return;
    }

    _pauseListeningTimeTracker();
  }

  void _pauseListeningTimeTracker() {
    final startedAt = _listenTimeStartedAt;
    if (startedAt != null) {
      _pendingListenTime += DateTime.now().difference(startedAt);
      _listenTimeStartedAt = null;
    }
    _listenTimeTimer?.cancel();
    _listenTimeTimer = null;
  }

  void _resetListeningTimeTracker() {
    _listenTimeStartedAt = null;
    _pendingListenTime = Duration.zero;
    _listenTimeTimer?.cancel();
    _listenTimeTimer = null;
  }

  Duration _trackedListeningTime() {
    final startedAt = _listenTimeStartedAt;
    if (startedAt == null) {
      return _pendingListenTime;
    }
    return _pendingListenTime + DateTime.now().difference(startedAt);
  }

  Future<void> _maybeReportListeningTime() async {
    if (_isReportingListenTime || !addListeningTimeEnabled) {
      return;
    }
    if (_trackedListeningTime() < _listenTimeReportInterval) {
      return;
    }

    _isReportingListenTime = true;
    try {
      await _api.addListeningTime();
      // 上报成功，同步记录本地统计的听歌时长
      unawaited(_statsService.addListenTime(_listenTimeReportInterval));
      final stillPlaying = isPlaying && currentSong != null;
      final remainder = _trackedListeningTime() - _listenTimeReportInterval;
      _pendingListenTime = remainder > Duration.zero
          ? remainder
          : Duration.zero;
      _listenTimeStartedAt = stillPlaying ? DateTime.now() : null;
      if (!stillPlaying) {
        _listenTimeTimer?.cancel();
        _listenTimeTimer = null;
      }
    } catch (error) {
      debugPrint('[KA Music][listen-time] report failed: $error');
    } finally {
      _isReportingListenTime = false;
    }
  }

  void _schedulePlayCache(Song song, AudioQuality quality, String networkUrl) {
    _playCacheTimer?.cancel();
    _playCacheTimer = Timer(const Duration(seconds: 15), () {
      if (currentSong?.hash != song.hash || !isPlaying) {
        return;
      }
      unawaited(
        downloadController?.cacheForPlayback(song, quality, networkUrl),
      );
    });
  }

  Song? _previousSong() {
    if (queue.isEmpty) {
      return null;
    }

    final index = currentIndex;
    if (_isPersonalFmActive) {
      if (index > 0) {
        return queue[index - 1];
      }
      return null;
    }
    if (playbackMode == PlaybackMode.shuffle) {
      final currentIdentity = currentSong == null
          ? null
          : _songIdentity(currentSong!);
      final prevIdentity = _shuffleCycle.previous(
        queue.map(_songIdentity).where((identity) => identity.isNotEmpty),
        current: currentIdentity,
      );
      if (prevIdentity == null) return null;
      return queue.firstWhere(
        (song) => _songIdentity(song) == prevIdentity,
        orElse: () => currentSong ?? queue.first,
      );
    }

    if (index > 0) {
      return queue[index - 1];
    }

    if (queue.length > 1) {
      return queue.last;
    }
    return null;
  }

  Song? _nextSong() {
    if (queue.isEmpty) {
      return currentSong;
    }

    final index = currentIndex;
    if (_isPersonalFmActive) {
      if (index >= 0 && index < queue.length - 1) {
        return queue[index + 1];
      }
      return null;
    }
    if (playbackMode == PlaybackMode.shuffle) {
      final currentIdentity = currentSong == null
          ? null
          : _songIdentity(currentSong!);
      final nextIdentity = _shuffleCycle.next(
        queue.map(_songIdentity).where((identity) => identity.isNotEmpty),
        current: currentIdentity,
      );
      if (nextIdentity == null) return currentSong;
      return queue.firstWhere(
        (song) => _songIdentity(song) == nextIdentity,
        orElse: () => currentSong ?? queue.first,
      );
    }

    if (index >= 0 && index < queue.length - 1) {
      return queue[index + 1];
    }

    return queue.first;
  }

  bool get _isAtQueueEnd {
    final index = currentIndex;
    return index >= 0 && index == queue.length - 1;
  }

  Future<void> _loadNextPersonalFmBatch({required bool isOverplay}) async {
    final song = currentSong;
    if (!_isPersonalFmActive || song == null || !_isAtQueueEnd) {
      return;
    }
    if (_isLoadingPersonalFm) {
      return;
    }

    _isLoadingPersonalFm = true;
    final requestSerial = ++_personalFmRequestSerial;
    errorMessage = null;
    notifyListeners();
    try {
      var incoming = await _api.personalFm(
        hash: song.hash.isEmpty ? null : song.hash,
        songId: song.id.isEmpty ? null : song.id,
        playtime: smoothPosition.inSeconds,
        isOverplay: isOverplay,
      );
      if (requestSerial != _personalFmRequestSerial) {
        return;
      }
      if (!_isPersonalFmActive || currentSong != song || !_isAtQueueEnd) {
        return;
      }

      var additions = _personalFmAdditions(incoming, song);
      if (additions.isEmpty) {
        incoming = await _api.personalFm();
        if (requestSerial != _personalFmRequestSerial ||
            !_isPersonalFmActive ||
            currentSong != song ||
            !_isAtQueueEnd) {
          return;
        }
        additions = _personalFmAdditions(incoming, song);
      }
      if (additions.isEmpty) {
        errorMessage = '私人 FM 暂时没有新的推荐歌曲';
        return;
      }

      queue = [...queue, ...additions];
      await playSong(
        additions.first,
        queue: queue,
        preservePersonalFmSession: true,
      );
    } catch (error) {
      if (requestSerial == _personalFmRequestSerial) {
        errorMessage = PlaybackFailure.messageFor(error);
      }
    } finally {
      if (requestSerial == _personalFmRequestSerial) {
        _isLoadingPersonalFm = false;
        notifyListeners();
      }
    }
  }

  String _songIdentity(Song song) {
    final value = song.hash.isNotEmpty
        ? 'hash:${song.hash}'
        : song.albumAudioId?.isNotEmpty == true
        ? 'audio:${song.albumAudioId}'
        : 'id:${song.id}';
    if (song.hash.isEmpty &&
        song.albumAudioId?.isNotEmpty != true &&
        song.id.isEmpty)
      return '';
    return '${song.source.name}:$value';
  }

  void _scheduleFailureSkip(int serial) {
    if (_isDisposed || !_playWhenReady || currentSong == null) return;
    final failed = currentSong!;
    // A failed chapter must remain selected for retry, rather than skip the story.
    if (failed.isLongAudio) return;
    final identity = _songIdentity(failed);
    if (!_failedSongs.add(identity)) return;
    final revision = _playbackIntentRevision;
    _failureSkipTimer?.cancel();
    _failureSkipTimer = Timer(const Duration(milliseconds: 400), () async {
      if (_isDisposed ||
          serial != _songLoadSerial ||
          revision != _playbackIntentRevision ||
          !_playWhenReady ||
          currentSong == null ||
          _songIdentity(currentSong!) != identity)
        return;
      final index = currentIndex;
      Song? candidate;
      for (var step = 1; step <= queue.length; step++) {
        final song = queue[(index + step) % queue.length];
        if (!_failedSongs.contains(_songIdentity(song))) {
          candidate = song;
          break;
        }
      }
      if (candidate == null) {
        _playWhenReady = false;
        await _audioHandler.pauseFromController();
        if (_isDisposed ||
            serial != _songLoadSerial ||
            revision != _playbackIntentRevision)
          return;
        errorMessage ??= '队列中的歌曲均播放失败，已停止尝试，请检查网络或稍后重试。';
        notifyListeners();
        return;
      }
      await playSong(
        candidate,
        queue: queue,
        preservePersonalFmSession: _isPersonalFmActive,
        automaticRecovery: true,
      );
    });
  }

  bool get _canRecoverNetworkPlayback =>
      !_isDisposed &&
      _playWhenReady &&
      currentSong != null &&
      currentSong!.source != SongSource.local;

  void _startNetworkPlaybackRecovery() {
    if (!_canRecoverNetworkPlayback || _networkRecoveryTimer?.isActive == true) {
      return;
    }
    _networkRecoveryDeadlineAt =
        DateTime.now().add(_networkRecoveryDeadline);
    _networkRecoveryPosition = smoothPosition;
    _networkRecoveryAttempts = 0;
    _scheduleNetworkPlaybackRecoveryProbe();
  }

  void _scheduleNetworkPlaybackRecoveryProbe() {
    _networkRecoveryTimer?.cancel();
    _networkRecoveryTimer = Timer(_networkRecoveryProbeInterval, () {
      unawaited(_runNetworkPlaybackRecoveryProbe());
    });
  }

  Future<void> _runNetworkPlaybackRecoveryProbe() async {
    final song = currentSong;
    final deadline = _networkRecoveryDeadlineAt;
    final loadSerial = _songLoadSerial;
    final intentRevision = _playbackIntentRevision;
    bool isCurrent() =>
        _canRecoverNetworkPlayback &&
        identical(currentSong, song) &&
        loadSerial == _songLoadSerial &&
        intentRevision == _playbackIntentRevision;

    if (!isCurrent() || song == null || deadline == null) {
      _cancelNetworkPlaybackRecovery();
      return;
    }
    if (DateTime.now().isAfter(deadline) ||
        _networkRecoveryAttempts >= _maxNetworkRecoveryAttempts) {
      _cancelNetworkPlaybackRecovery();
      return;
    }

    if (!await _hasExternalConnectivity() || !isCurrent()) {
      if (isCurrent() && DateTime.now().isBefore(deadline)) {
        _scheduleNetworkPlaybackRecoveryProbe();
      }
      return;
    }

    _networkRecoveryAttempts++;
    final recoveryAttempt = playSong(
      song,
      queue: queue,
      preservePersonalFmSession: _isPersonalFmActive,
      startPosition: _networkRecoveryPosition,
      automaticRecovery: true,
    );
    final recoveryLoadSerial = _songLoadSerial;
    final recoveryIntentRevision = _playbackIntentRevision;
    await recoveryAttempt;
    final attemptIsCurrent =
        _canRecoverNetworkPlayback &&
        identical(currentSong, song) &&
        recoveryLoadSerial == _songLoadSerial &&
        recoveryIntentRevision == _playbackIntentRevision;
    if (!attemptIsCurrent) return;
    if (errorMessage == null) {
      _cancelNetworkPlaybackRecovery();
      return;
    }
    if (_networkRecoveryAttempts < _maxNetworkRecoveryAttempts &&
        DateTime.now().isBefore(deadline)) {
      _scheduleNetworkPlaybackRecoveryProbe();
    } else {
      _cancelNetworkPlaybackRecovery();
    }
  }

  Future<bool> _hasExternalConnectivity() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final request = await client
          .getUrl(Uri.https('www.gstatic.com', '/generate_204'))
          .timeout(const Duration(seconds: 3));
      final response = await request.close().timeout(
        const Duration(seconds: 3),
      );
      await response.drain();
      return response.statusCode >= 200 && response.statusCode < 500;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  void _cancelNetworkPlaybackRecovery() {
    _networkRecoveryTimer?.cancel();
    _networkRecoveryTimer = null;
    _networkRecoveryDeadlineAt = null;
    _networkRecoveryAttempts = 0;
  }

  /// Edits never reload or interrupt the currently playing song.
  Future<void> updateQueue(List<Song> songs) async {
    final next = List<Song>.of(songs);
    final current = currentSong;
    if (current != null &&
        !next.any((s) => _songIdentity(s) == _songIdentity(current))) {
      next.insert(0, current);
    }
    queue = next;
    _shuffleCycle.clear();
    notifyListeners();
    _saveQueueState();
    await _audioHandler.setSongQueue(
      queueSongs: queue,
      queueIndex: currentIndex,
      currentSong: currentSong,
    );
  }

  bool _isSameQueue(List<Song> a, List<Song> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (_songIdentity(a[i]) != _songIdentity(b[i])) return false;
    }
    return true;
  }

  List<Song> _personalFmAdditions(List<Song> incoming, Song current) {
    final currentIdentity = _songIdentity(current);
    return incoming
        .where((song) {
          final identity = _songIdentity(song);
          return identity.isNotEmpty && identity != currentIdentity;
        })
        .take(5)
        .toList();
  }

  @override
  void dispose() {
    unawaited(_persistQueueState());
    _failureSkipTimer?.cancel();
    _cancelNetworkPlaybackRecovery();
    _isDisposed = true;
    _volumeNormalizationRevision++;
    _songLoadSerial++;
    _pauseListeningTimeTracker();
    _stopPositionSaving();
    _queueSaveTimer?.cancel();
    _playCacheTimer?.cancel();
    _autoResumeTimer?.cancel();
    _sleepTimer?.cancel();
    _positionSub.cancel();
    _durationSub.cancel();
    _stateSub.cancel();
    _playbackErrorSub.cancel();
    _processingStateSub.cancel();
    _androidAudioSessionSub.cancel();
    _interruptionSub?.cancel();
    _becomingNoisySub?.cancel();
    _devicesSub?.cancel();
    _completionFallbackTimer?.cancel();
    unawaited(
      _audioEffects.configureEqualizer(
        audioSessionId:
            _androidAudioSessionId ?? audioPlayer.androidAudioSessionId,
        enabled: false,
        levels: equalizerLevels,
      ),
    );
    unawaited(
      _audioEffects.configureBassBoost(
        audioSessionId:
            _androidAudioSessionId ?? audioPlayer.androidAudioSessionId,
        enabled: false,
        strength: bassBoostStrength,
      ),
    );
    unawaited(
      _audioEffects.configureVolumeNormalization(
        audioSessionId:
            _androidAudioSessionId ?? audioPlayer.androidAudioSessionId,
        enabled: false,
      ),
    );
    _audioHandler.detachTransportControls();
    _desktopLyrics.setVisibilityChangedHandler(null);
    unawaited(_audioHandler.close());
    unawaited(_desktopLyrics.hide());
    positionNotifier.dispose();
    super.dispose();
  }

  void _setPositionBase(Duration value, {required bool playing}) {
    final clamped = _clampPosition(value);
    position = clamped;
    positionNotifier.value = clamped;
    _positionClock
      ..stop()
      ..reset();
    if (playing) {
      _positionClock.start();
    }
  }

  Duration _clampPosition(Duration value) {
    if (value < Duration.zero) {
      return Duration.zero;
    }
    if (duration > Duration.zero && value > duration) {
      return duration;
    }
    return value;
  }

  List<int> _levelsForBandCount(List<int> source, int count) {
    if (count <= 0) {
      return const [];
    }
    if (source.length == count) {
      return List<int>.of(source);
    }
    if (source.length == 1) {
      return List<int>.filled(count, source.first);
    }

    return [
      for (var index = 0; index < count; index++)
        source[((index / math.max(1, count - 1)) * (source.length - 1))
            .round()],
    ];
  }

  // ===== 播放队列持久化 =====

  /// 保存播放队列状态到本地存储（防抖 500ms）。
  void _saveQueueState() {
    _queueSaveTimer?.cancel();
    _queueSaveTimer = Timer(
      const Duration(milliseconds: _queueSaveDebounceMs),
      () => _persistQueueState(),
    );
  }

  /// 立即持久化播放队列、当前歌曲和播放模式。
  Future<void> _persistQueueState() {
    if (_restoringQueue) return Future<void>.value();
    // Capture before awaiting storage so late writes cannot pair a new song
    // with the previous source's position. A single key is the restore unit.
    final snapshot = jsonEncode({
      'version': 1,
      'song': currentSong?.toCache(),
      'queue': queue.map((song) => song.toCache()).toList(),
      'positionMs': (_pendingResumePosition ?? position).inMilliseconds,
      'mode': playbackMode.name,
      'audiobookSession': _audiobookSession?.toSnapshot(),
    });
    final write = _persistence.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_snapshotKey, snapshot);
    });
    _persistence = write.catchError((Object error) {
      debugPrint('Playback state save failed: $error');
    });
    return _persistence;
  }

  /// 启动定时保存播放进度（每 5 秒）。
  void _startPositionSaving() {
    _positionSaveTimer?.cancel();
    _positionSaveTimer = Timer.periodic(_positionSaveInterval, (_) {
      _saveCurrentPosition();
    });
  }

  /// 保存当前播放进度。
  void _saveCurrentPosition() {
    if (currentSong == null || _isChangingSource) return;
    unawaited(_persistQueueState());
  }

  /// 停止定时保存播放进度。
  void _stopPositionSaving() {
    _positionSaveTimer?.cancel();
    _positionSaveTimer = null;
  }

  /// 同步保存当前播放状态（用于 dispose 时紧急保存）。
  void persistCurrentStateSync() {
    unawaited(_persistQueueState());
  }

  /// 用服务端「继续播放」列表填充队列并定位到第一首（不自动播放）。
  void restoreFromServerQueue(List<Song> songs) {
    if (songs.isEmpty || currentSong != null) return;
    queue = List<Song>.of(songs);
    currentSong = songs.first;
    position = Duration.zero;
    positionNotifier.value = Duration.zero;
    unawaited(_publishRestoredQueue());
    notifyListeners();
  }

  /// 从本地存储恢复播放队列、当前歌曲和播放进度。
  Future<void> restoreQueueState() async {
    if (currentSong != null) return;
    _restoringQueue = true;
    final prefs = await SharedPreferences.getInstance();
    if (currentSong != null) {
      _restoringQueue = false;
      return;
    }
    try {
      final raw = prefs.getString(_snapshotKey);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (data['version'] != 1) {
          throw const FormatException('Unknown playback snapshot');
        }
        final restoredQueue = (data['queue'] as List)
            .whereType<Map<String, dynamic>>()
            .map(Song.fromCache)
            .toList();
        final storedSong = data['song'];
        final song = storedSong is Map<String, dynamic>
            ? Song.fromCache(storedSong)
            : null;
        if (song != null &&
            !restoredQueue.any(
              (s) => _songIdentity(s) == _songIdentity(song),
            )) {
          restoredQueue.insert(0, song);
        }
        queue = restoredQueue;
        currentSong = song;
        // An older or malformed optional session must not discard an otherwise
        // valid chapter/position snapshot.
        try {
          final sessionData = data['audiobookSession'];
          if (sessionData is Map<String, dynamic> && song != null) {
            final session = AudiobookPlaybackSession.fromSnapshot(
              _api.audiobooks,
              sessionData,
            );
            if (session.songs.any((item) => item.hash == song.hash)) {
              _audiobookSession = session;
            }
          }
        } catch (error) {
          debugPrint('Audiobook continuation unavailable: $error');
        }
        playbackMode = PlaybackMode.values.firstWhere(
          (m) => m.name == data['mode'],
          orElse: () => PlaybackMode.playlistLoop,
        );
        final ms = data['positionMs'];
        position = Duration(milliseconds: ms is int && ms > 0 ? ms : 0);
        positionNotifier.value = position;
        _restoringQueue = false;
        unawaited(_publishRestoredQueue());
        notifyListeners();
        return;
      }
    } catch (error) {
      debugPrint('Playback snapshot unavailable, reading legacy state: $error');
    }

    // 恢复播放模式
    final modeName = prefs.getString(_playbackModeKey);
    if (modeName != null) {
      for (final mode in PlaybackMode.values) {
        if (mode.name == modeName) {
          playbackMode = mode;
          break;
        }
      }
    }

    // 恢复播放队列
    final queueJson = prefs.getString(_queueKey);
    if (queueJson != null && queueJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(queueJson);
        if (decoded is List) {
          final restored = decoded
              .whereType<Map<String, dynamic>>()
              .map(Song.fromCache)
              .where((s) => s.hash.isNotEmpty || s.id.isNotEmpty)
              .toList();
          if (restored.isNotEmpty) {
            queue = restored;
          }
        }
      } catch (_) {}
    }

    // 恢复当前歌曲
    final songJson = prefs.getString(_currentSongKey);
    if (songJson != null && songJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(songJson);
        if (decoded is Map<String, dynamic>) {
          currentSong = Song.fromCache(decoded);
        }
      } catch (_) {}
    }

    // 恢复播放进度
    final posMs = prefs.getInt(_currentPositionKey);
    if (posMs != null && posMs > 0) {
      position = Duration(milliseconds: posMs);
      positionNotifier.value = position;
    }

    _restoringQueue = false;
    unawaited(_publishRestoredQueue());
    notifyListeners();
  }

  Future<void> _publishRestoredQueue() => _audioHandler.setSongQueue(
    queueSongs: queue,
    queueIndex: currentIndex,
    currentSong: currentSong,
  );

  /// 在恢复队列后加载并准备播放当前歌曲（默认不自动播放，仅预加载）。
  ///
  /// [autoPlay] 为 true 时（“恢复上次播放列表”开机模式）加载完成后立即播放。
  Future<void> prepareRestoredSong({bool autoPlay = false}) async {
    final song = currentSong;
    if (song == null) return;
    final loadSerial = ++_songLoadSerial;
    _playWhenReady = autoPlay;
    _isChangingSource = true;
    errorMessage = null;
    climax = null;
    unawaited(_loadClimax(song));
    // 歌词独立加载，音源失败或缓冲不应阻止歌词显示。
    unawaited(loadLyrics(song));

    // 在加载前保存恢复的进度（loadSong 会重置 position 为 0）
    final restoredPosition = position;
    _pendingResumePosition = restoredPosition;

    isPreparing = true;
    notifyListeners();

    try {
      String url;
      final local = downloadController?.localPathFor(song, audioQuality);
      if (local != null) {
        url = local;
      } else if (song.source == SongSource.local) {
        url = song.id;
      } else {
        final playUrl = await _resolvePlayUrl(song);
        if (loadSerial != _songLoadSerial) return;
        if (playUrl.url.isEmpty) {
          throw const PlaybackFailure(PlaybackFailure.unavailable);
        }
        url = playUrl.url;
      }

      await _audioHandler.loadSong(
        song: song,
        url: url,
        queueSongs: queue,
        queueIndex: currentIndex,
      );
      if (loadSerial != _songLoadSerial) return;
      _originalPlaybackUrl = url;
      isAccompaniment = false;
      _pushBluetoothLyricForCurrentLine(force: true);
      errorMessage = null;

      // 跳转到保存的进度
      if (restoredPosition > Duration.zero) {
        await _audioHandler.seekFromController(
          _clampPosition(restoredPosition),
        );
        if (loadSerial != _songLoadSerial) return;
      }

      _setPositionBase(_clampPosition(restoredPosition), playing: false);
      _pendingResumePosition = null;
      _startPositionSaving();
      if (_playWhenReady) {
        await _startAudioIfAllowed();
        // 记录播放历史与本地播放统计（后台执行，不阻塞播放）
        unawaited(_historyService.record(song));
        unawaited(_statsService.recordPlay(song));
      }
    } catch (e) {
      if (loadSerial != _songLoadSerial) return;
      errorMessage = PlaybackFailure.messageFor(e);
      debugPrint('[KA Music] Failed to prepare restored song: $e');
      _scheduleFailureSkip(loadSerial);
    } finally {
      if (loadSerial == _songLoadSerial) {
        _isChangingSource = false;
        if (errorMessage == null)
          _setPositionBase(audioPlayer.position, playing: isPlaying);
        isPreparing = false;
        notifyListeners();
      }
    }
  }
}
