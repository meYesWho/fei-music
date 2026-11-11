import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingAudioHandler extends MusicAudioHandler {
  int pauseCount = 0;
  int playCount = 0;
  final seekPositions = <Duration>[];

  @override
  Future<void> pause() async {
    pauseCount++;
  }

  @override
  Future<void> play() async {
    playCount++;
  }

  @override
  Future<void> seek(Duration position) async {
    seekPositions.add(position);
  }
}

class _DeferredPauseAudioHandler extends _RecordingAudioHandler {
  final pauseGate = Completer<void>();

  @override
  Future<void> pause() async {
    pauseCount++;
    await pauseGate.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);

  testWidgets('foreground resume reactivates output for a playing song', (
    tester,
  ) async {
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => true,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await tester.pump();
    await tester.pump();

    expect(handler.pauseCount, 1);
    expect(handler.playCount, 1);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('foreground resume leaves paused playback alone', (tester) async {
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => true,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await tester.pump();

    expect(handler.pauseCount, 0);
    expect(handler.playCount, 0);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('denied focus leaves playback untouched', (tester) async {
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => false,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await tester.pump();

    expect(handler.pauseCount, 0);
    expect(handler.playCount, 0);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('manual pause cancels pending focus recovery', (tester) async {
    final focus = Completer<bool>();
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () => focus.future,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await controller.pause();
    focus.complete(true);
    await tester.pump();

    expect(handler.pauseCount, 0);
    expect(handler.playCount, 0);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('track change cancels pending focus recovery', (tester) async {
    final focus = Completer<bool>();
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () => focus.future,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    controller.currentSong = const Song(
      id: 'next',
      hash: 'next',
      title: 'Next',
      artist: 'Artist',
    );
    focus.complete(true);
    await tester.pump();

    expect(handler.pauseCount, 0);
    expect(handler.playCount, 0);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('manual seek during focus recovery keeps playback intent', (
    tester,
  ) async {
    final focus = Completer<bool>();
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () => focus.future,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await controller.seek(const Duration(seconds: 12));
    focus.complete(true);
    await tester.pump();

    expect(handler.pauseCount, 1);
    expect(handler.playCount, 1);
    expect(handler.seekPositions, [const Duration(seconds: 12)]);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('seek during pending recovery pause still resumes', (
    tester,
  ) async {
    final handler = _DeferredPauseAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => true,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await tester.pump();
    expect(handler.pauseCount, 1);
    await controller.seek(const Duration(seconds: 12));
    handler.pauseGate.complete();
    await tester.pump();

    expect(handler.playCount, 1);
    expect(handler.seekPositions, [const Duration(seconds: 12)]);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('preview seek during pending recovery pause still resumes', (
    tester,
  ) async {
    final handler = _DeferredPauseAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => true,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await tester.pump();
    expect(handler.pauseCount, 1);
    controller.previewSeek(const Duration(seconds: 12));
    handler.pauseGate.complete();
    await tester.pump();

    expect(handler.playCount, 1);
    expect(handler.seekPositions, isEmpty);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('explicit pause during pending recovery pause cancels resume', (
    tester,
  ) async {
    final handler = _DeferredPauseAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => true,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await tester.pump();
    expect(handler.pauseCount, 1);
    await controller.pause();
    handler.pauseGate.complete();
    await tester.pump();

    expect(handler.playCount, 0);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('screen off during recovery pause preserves playback', (
    tester,
  ) async {
    final handler = _DeferredPauseAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => true,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false);
    controller.setAppForeground(true);
    await tester.pump();
    expect(handler.pauseCount, 1);
    controller.setAppForeground(false);
    handler.pauseGate.complete();
    await tester.pump();

    expect(handler.playCount, 1);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('screen off alone does not pause or reacquire audio focus', (
    tester,
  ) async {
    var focusRequests = 0;
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async {
        focusRequests++;
        return true;
      },
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false, backgrounded: false);
    controller.setAppForeground(false);
    await tester.pump(const Duration(seconds: 5));

    expect(handler.pauseCount, 0);
    expect(handler.playCount, 0);
    expect(focusRequests, 0);
    expect(controller.isPlaying, isTrue);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });

  testWidgets('transient inactive state does not reset playback', (
    tester,
  ) async {
    final handler = _RecordingAudioHandler();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      reacquireAudioFocus: () async => true,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = const Song(
      id: 'song',
      hash: 'song',
      title: 'Song',
      artist: 'Artist',
    );
    controller.isPlaying = true;

    controller.setAppForeground(false, backgrounded: false);
    controller.setAppForeground(true);
    await tester.pump();

    expect(handler.pauseCount, 0);
    expect(handler.playCount, 0);
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await tester.pump();
  });
}
