import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends Fake implements AudioSession {
  Future<bool> Function() activate = () async => true;
  int activationRequests = 0;

  @override
  Future<bool> setActive(
    bool active, {
    AVAudioSessionSetActiveOptions? avAudioSessionSetActiveOptions,
    AndroidAudioFocusGainType? androidAudioFocusGainType,
    AndroidAudioAttributes? androidAudioAttributes,
    bool? androidWillPauseWhenDucked,
    AudioSessionConfiguration fallbackConfiguration =
        const AudioSessionConfiguration.music(),
  }) async {
    if (!active) return true;
    activationRequests++;
    return activate();
  }

  final interruptions = StreamController<AudioInterruptionEvent>.broadcast();
  final noisy = StreamController<void>.broadcast();
  final devices = StreamController<Set<AudioDevice>>.broadcast();
  @override
  AudioSessionConfiguration? configuration;
  @override
  Future<void> configure(AudioSessionConfiguration value) async =>
      configuration = value;
  @override
  Stream<AudioInterruptionEvent> get interruptionEventStream =>
      interruptions.stream;
  @override
  Stream<void> get becomingNoisyEventStream => noisy.stream;
  @override
  Stream<Set<AudioDevice>> get devicesStream => devices.stream;
  @override
  Future<Set<AudioDevice>> getDevices({
    bool includeInputs = true,
    bool includeOutputs = true,
  }) async => {};
  Future<void> close() async {
    await interruptions.close();
    await noisy.close();
    await devices.close();
  }
}

const _song = Song(id: 'a', hash: 'a', title: 'Song', artist: 'Artist');

class _SeekPlayer extends AudioPlayer {
  final durations = StreamController<Duration?>.broadcast();
  @override
  Stream<Duration?> get durationStream => durations.stream;
  @override
  Future<void> seek(Duration? position, {int? index}) async {}
  @override
  Future<void> dispose() async {
    await durations.close();
    await super.dispose();
  }
}

class _SeekHandler extends MusicAudioHandler {
  @override
  // ignore: overridden_fields
  final _SeekPlayer audioPlayer = _SeekPlayer();
}

class _ReadyPlayer extends AudioPlayer {
  @override
  ProcessingState get processingState => ProcessingState.ready;
}

class _RecordingHandler extends MusicAudioHandler {
  @override
  // ignore: overridden_fields
  final audioPlayer = _ReadyPlayer();
  int pauses = 0;
  int plays = 0;

  @override
  Future<void> pause() async => pauses++;

  @override
  Future<void> play() async => plays++;
}

class _ReloadHandler extends _RecordingHandler {
  final loaded = Completer<void>();
  @override
  Future<void> loadSong({
    required Song song,
    required String url,
    required List<Song> queueSongs,
    required int queueIndex,
  }) => loaded.future;
}

class _DelayedApi extends MusicApi {
  _DelayedApi() : super(ApiClient());
  final url = Completer<PlayUrl>();
  @override
  Future<PlayUrl> songUrl(
    Song song, {
    AudioQuality quality = AudioQuality.standard,
    bool hashOnly = false,
  }) => url.future;
  @override
  Future<List<LyricLine>> lyrics(Song song) async => [];
  @override
  Future<SongClimax?> songClimax(String hash) async => null;
}

class _LyricsApi extends _DelayedApi {
  final requests = <Completer<List<LyricLine>>>[];
  @override
  Future<List<LyricLine>> lyrics(Song song) {
    final request = Completer<List<LyricLine>>();
    requests.add(request);
    return request.future;
  }
}

class _TrackHandler extends _RecordingHandler {
  final loadedSongs = <Song>[];
  @override
  Future<void> loadSong({
    required Song song,
    required String url,
    required List<Song> queueSongs,
    required int queueIndex,
  }) async => loadedSongs.add(song);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  void iosTest(String description, Future<void> Function(WidgetTester) body) {
    testWidgets(description, (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await body(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  Future<(PlayerController, _RecordingHandler, _Session)> setup(
    WidgetTester tester,
  ) async {
    final handler = _RecordingHandler();
    final session = _Session();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      audioSession: session,
    );
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = _song;
    addTearDown(session.close);
    addTearDown(controller.dispose);
    return (controller, handler, session);
  }

  void interruption(_Session session, bool begin, AudioInterruptionType type) {
    session.interruptions.add(AudioInterruptionEvent(begin, type));
  }

  iosTest('iOS keeps playback audio category when interruptions are disabled', (
    tester,
  ) async {
    final (controller, _, session) = await setup(tester);
    await controller.setAudioInterruptionEnabled(false);
    await tester.pump();
    expect(
      session.configuration!.avAudioSessionCategory,
      AVAudioSessionCategory.playback,
    );
    expect(
      session.configuration!.avAudioSessionMode,
      AVAudioSessionMode.defaultMode,
    );
  });

  iosTest('an interruption never starts an already paused song', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.autoResumeAfterInterruption = true;
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    interruption(session, false, AudioInterruptionType.pause);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(handler.plays, 0);
  });

  iosTest('iOS resumes an interrupted song only when the system permits', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.isPlaying = true;
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    interruption(session, false, AudioInterruptionType.unknown);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(handler.plays, 0);
    expect(handler.pauses, 1);
  });

  iosTest('iOS pauses during an interruption and resumes in the background', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.isPlaying = true;
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    await tester.pump(const Duration(seconds: 2));
    expect(handler.pauses, 1);
    expect(handler.plays, 0);
    expect(session.activationRequests, 0);

    interruption(session, false, AudioInterruptionType.pause);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(session.activationRequests, 1);
    expect(handler.plays, 1);
  });

  iosTest('manual pause cancels a pending interruption resume', (tester) async {
    final (controller, handler, session) = await setup(tester);
    controller.autoResumeAfterInterruption = true;
    controller.isPlaying = true;
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    interruption(session, false, AudioInterruptionType.pause);
    await tester.pump();
    await controller.pause();
    await tester.pump(const Duration(seconds: 1));
    expect(handler.plays, 0);
  });

  iosTest('returning from another app recovers a missing interruption end', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.isPlaying = true;
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;

    controller.setAppForeground(true);
    await tester.pump();

    expect(session.activationRequests, 1);
    expect(handler.plays, 1);
  });

  iosTest('play retries activation if foreground recovery was denied', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    session.activate = () async => false;
    controller.isPlaying = true;
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    controller.setAppForeground(true);
    await tester.pump();
    expect(handler.plays, 0);

    session.activate = () async => true;
    await controller.togglePlay();

    expect(session.activationRequests, 2);
    expect(handler.plays, 1);
  });

  iosTest('returning to the app resumes after an ambiguous interruption end', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.isPlaying = true;
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    interruption(session, false, AudioInterruptionType.unknown);
    await tester.pump();
    expect(handler.plays, 0);

    controller.setAppForeground(true);
    await tester.pump();
    expect(handler.plays, 1);
  });

  iosTest('foreground playback resumes when activation succeeds on retry', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    session.activate = () async => session.activationRequests > 1;
    controller.isPlaying = true;
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;

    controller.setAppForeground(true);
    await tester.pump();
    expect(handler.plays, 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(handler.plays, 1);
  });

  iosTest('lock screen play recovers a missing interruption end', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();

    await controller.play();

    expect(session.activationRequests, 1);
    expect(handler.plays, 1);
  });

  iosTest('interruption recovery reloads a failed audio source', (
    tester,
  ) async {
    final handler = _TrackHandler();
    final session = _Session();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      audioSession: session,
    );
    addTearDown(session.close);
    await controller.settingsRestored;
    await tester.pump();
    const song = Song(
      id: '/music.mp3',
      hash: '/music.mp3',
      title: 'Local',
      artist: 'Artist',
      source: SongSource.local,
    );
    controller.currentSong = song;
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.errorMessage = 'Source failed';

    await controller.togglePlay();

    expect(handler.loadedSongs, [song]);
    expect(handler.plays, 1);
    controller.dispose();
    await tester.pump();
  });

  iosTest('saved auto-resume opt-out still allows manual playback', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'settings.auto_resume_after_interruption': false,
    });
    final (controller, handler, session) = await setup(tester);
    controller.isPlaying = true;
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    controller.setAppForeground(true);
    await tester.pump();
    expect(session.activationRequests, 0);

    await controller.play();

    expect(session.activationRequests, 1);
    expect(handler.plays, 1);
  });

  iosTest('manual pause cancels foreground activation in flight', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    final activation = Completer<bool>();
    session.activate = () => activation.future;
    controller.isPlaying = true;
    controller.setAppForeground(false);
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    controller.setAppForeground(true);
    await tester.pump();
    expect(session.activationRequests, 1);

    await controller.pause();
    activation.complete(true);
    await tester.pump();

    expect(handler.plays, 0);
  });

  iosTest('bluetooth disconnect pauses without switching to speaker playback', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.autoResumeAfterInterruption = true;
    controller.isPlaying = true;
    session.noisy.add(null);
    await tester.pump();
    controller.isPlaying = false;
    await tester.pump(const Duration(seconds: 1));
    expect(handler.pauses, 1);
    expect(handler.plays, 0);
  });

  iosTest('lock screen pause updates playback intent while source is loading', (
    tester,
  ) async {
    final handler = MusicAudioHandler();
    final session = _Session();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      audioSession: session,
    );
    await controller.settingsRestored;
    await tester.pump();
    addTearDown(controller.dispose);
    controller.currentSong = _song;
    controller.isPreparing = true;
    await controller.play();
    expect(controller.isPlaybackRequested, isTrue);
    await handler.pause();
    expect(controller.isPlaybackRequested, isFalse);
  });

  iosTest('lock screen seek updates smooth lyric position', (tester) async {
    final handler = _SeekHandler();
    final session = _Session();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      audioSession: session,
    );
    await controller.settingsRestored;
    await tester.pump();
    addTearDown(controller.dispose);
    controller.currentSong = _song;
    controller.duration = const Duration(minutes: 3);
    await handler.seek(const Duration(seconds: 35));
    expect(controller.smoothPosition, const Duration(seconds: 35));
  });

  iosTest('play requested during a call waits until interruption ends', (
    tester,
  ) async {
    final (controller, handler, session) = await setup(tester);
    controller.isPlaying = true;
    interruption(session, true, AudioInterruptionType.unknown);
    await tester.pump();
    controller.isPlaying = false;
    controller.isPreparing = true;
    await controller.play();
    controller.isPreparing = false;
    expect(handler.plays, 0);
    interruption(session, false, AudioInterruptionType.pause);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(handler.plays, 1);
  });

  iosTest('disconnect during quality reload cancels its pending playback', (
    tester,
  ) async {
    final handler = _ReloadHandler();
    final session = _Session();
    final controller = PlayerController(
      MusicApi(ApiClient()),
      handler,
      audioSession: session,
    );
    await controller.settingsRestored;
    await tester.pump();
    addTearDown(controller.dispose);
    const local = Song(
      id: '/music.mp3',
      hash: '/music.mp3',
      title: 'Local',
      artist: 'Artist',
      source: SongSource.local,
    );
    controller.currentSong = local;
    controller.isPlaying = true;
    final reload = controller.setAudioQuality(
      AudioQuality.lossless,
      reloadCurrent: true,
    );
    await tester.pump();
    session.noisy.add(null);
    await tester.pump();
    controller.isPlaying = false;
    handler.loaded.complete();
    await reload;
    expect(handler.plays, 0);
  });
  iosTest('late quality URL cannot replace a newer track', (tester) async {
    final api = _DelayedApi();
    final handler = _TrackHandler();
    final controller = PlayerController(api, handler, audioSession: _Session());
    await controller.settingsRestored;
    await tester.pump();
    controller.currentSong = _song;
    final reloading = controller.setAudioQuality(
      AudioQuality.lossless,
      reloadCurrent: true,
    );
    await tester.pump();
    const next = Song(
      id: '/next.mp3',
      hash: '/next.mp3',
      title: 'Next',
      artist: 'Artist',
      source: SongSource.local,
    );
    await controller.playSong(next);
    api.url.complete(
      const PlayUrl(url: 'https://example.invalid/old.mp3', hash: 'a'),
    );
    await reloading;
    expect(handler.loadedSongs, [next]);
    expect(controller.currentSong, next);
    expect(controller.isPreparing, isFalse);
    controller.dispose();
    await tester.pump();
  });
  iosTest(
    'quality reload preserves lyrics still loading for the current song',
    (tester) async {
      final api = _LyricsApi();
      final controller = PlayerController(
        api,
        _TrackHandler(),
        audioSession: _Session(),
      );
      await controller.settingsRestored;
      await tester.pump();
      final playing = controller.playSong(_song);
      await tester.pump();
      final reloading = controller.setAudioQuality(
        AudioQuality.lossless,
        reloadCurrent: true,
      );
      await tester.pump();
      for (final request in api.requests) {
        request.complete(const [LyricLine(time: Duration.zero, text: '当前歌词')]);
      }
      api.url.complete(
        const PlayUrl(url: 'https://example.invalid/a.mp3', hash: 'a'),
      );
      await playing;
      await reloading;
      await tester.pump();
      expect(controller.lyrics.map((line) => line.text), ['当前歌词']);
      controller.dispose();
      await tester.pump();
    },
  );
}
