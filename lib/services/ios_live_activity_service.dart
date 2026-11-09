import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../controllers/player_controller.dart';

/// Keeps the iOS Live Activity in sync with the current song and lyric line.
///
/// The native side is available on iOS 16.1 and later. On other platforms,
/// and on older iOS versions, channel calls intentionally fail open.
class IosLiveActivityService {
  IosLiveActivityService(this._player);

  static const _channel = MethodChannel('kgka_music_hl/live_activity');

  /// Incremented whenever a Live Activity deep link asks to open full lyrics.
  static final ValueNotifier<int> openLyricsRequests = ValueNotifier<int>(0);
  static bool _pendingOpenLyrics = false;
  static bool get hasPendingOpenLyricsRequest => _pendingOpenLyrics;

  static bool consumeOpenLyricsRequest() {
    final pending = _pendingOpenLyrics;
    _pendingOpenLyrics = false;
    return pending;
  }

  final PlayerController _player;
  String? _lastSnapshot;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized || !Platform.isIOS) return;
    _initialized = true;
    _channel.setMethodCallHandler(_handleNativeCall);
    _player.addListener(_sync);
    _player.positionNotifier.addListener(_sync);
    if (_player.currentSong == null) {
      // Reconcile with ActivityKit once at startup so a Live Activity left by
      // an earlier process is not kept on screen after the queue was cleared.
      unawaited(_invoke('end'));
    } else {
      _sync();
    }
    try {
      final pending = await _channel.invokeMethod<bool>('consumePendingLyricsLink');
      if (pending == true) _notifyOpenLyrics();
    } on MissingPluginException {
      // Live Activities are optional on builds without the iOS bridge.
    } on PlatformException catch (error) {
      debugPrint('Unable to consume Live Activity link: $error');
    }
  }

  Future<Object?> _handleNativeCall(MethodCall call) async {
    if (call.method == 'openLyrics') {
      _notifyOpenLyrics();
      return true;
    }
    return null;
  }

  void _notifyOpenLyrics() {
    _pendingOpenLyrics = true;
    openLyricsRequests.value = openLyricsRequests.value + 1;
  }

  void _sync() {
    final song = _player.currentSong;
    if (song == null) {
      if (_lastSnapshot == null) return;
      _lastSnapshot = null;
      unawaited(_invoke('end'));
      return;
    }

    var lyric = '';
    if (_player.lyrics.isNotEmpty) {
      final index = _player.activeLyricIndex.clamp(0, _player.lyrics.length - 1);
      lyric = _player.lyrics[index].text.trim();
    }
    final snapshot = [song.id, song.hash, song.title, song.artist, song.coverUrl, lyric]
        .join('\u0000');
    if (_lastSnapshot == snapshot) return;
    _lastSnapshot = snapshot;
    unawaited(
      _invoke('startOrUpdate', {
        'songId': song.id,
        'title': song.title,
        'artist': song.artist,
        'lyric': lyric,
        'artworkUrl': song.coverUrl,
      }),
    );
  }

  Future<void> _invoke(String method, [Map<String, Object?>? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // The application remains fully usable without Live Activity support.
    } on PlatformException catch (error) {
      debugPrint('Live Activity $method failed: $error');
    }
  }

  void dispose() {
    if (!_initialized) return;
    _player.removeListener(_sync);
    _player.positionNotifier.removeListener(_sync);
    _channel.setMethodCallHandler(null);
    _initialized = false;
  }
}
