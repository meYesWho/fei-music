import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/mv_service.dart';
import 'package:kgka_music_hl/ui/widgets/mv_playback.dart';
import 'package:kgka_music_hl/ui/pages/mv_player_page.dart';

class _Service extends MvService {
  _Service() : super(ApiClient());
  final result = Completer<Uri>();
  int requests = 0;
  Uri? retryUri;
  @override
  Future<Uri> playbackUri(MusicVideo video) {
    requests++;
    return requests > 1 && retryUri != null
        ? Future.value(retryUri)
        : result.future;
  }
}

void main() {
  late ThemeController theme;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    theme = ThemeController();
  });
  tearDown(() => theme.dispose());
  testWidgets('MV opens in app with native controls and releases on exit', (
    tester,
  ) async {
    final platform = _VideoPlatform();
    VideoPlayerPlatform.instance = platform;
    final service = _Service();
    var pauses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => playMusicVideo(
                context: context,
                service: service,
                video: const MusicVideo(
                  id: 'one',
                  hash: 'mv',
                  title: '歌曲',
                  artist: '歌手',
                ),
                onBeforePlay: () async {
                  pauses++;
                },
              ),
              child: const Text('打开 MV'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开 MV'));
    service.result.complete(Uri.parse('https://video.example.com/mv.mp4'));
    await tester.pumpAndSettle();
    expect(pauses, 1);
    expect(find.byKey(const ValueKey('mv-video-surface')), findsOneWidget);
    expect(platform.calls, contains('play'));
    await tester.tap(find.byTooltip('暂停'));
    await tester.pump();
    expect(platform.calls.last, 'pause');
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChangeStart?.call(.5);
    slider.onChanged!(.5);
    slider.onChangeEnd!(.5);
    await tester.pump();
    expect(platform.position, const Duration(seconds: 30));
    await tester.tap(find.byTooltip('播放'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(platform.calls.last, 'pause');
    final playsBeforeResume = platform.calls
        .where((call) => call == 'play')
        .length;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(
      platform.calls.where((call) => call == 'play').length,
      playsBeforeResume,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('打开 MV'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(platform.calls, contains('dispose'));
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in [
    const Size(375, 667),
    const Size(844, 390),
    const Size(768, 1024),
    const Size(1024, 768),
  ]) {
    testWidgets('MV layout and fullscreen return at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final platform = _VideoPlatform();
      VideoPlayerPlatform.instance = platform;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: MvPlayerPage(
              video: const MusicVideo(
                id: 'v',
                hash: 'hash',
                title: 'MV 标题',
                artist: '歌手',
              ),
              uri: Uri.parse('https://video.example.com/mv.mp4'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('全屏'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('全屏'), findsNothing);
      if (size.width > size.height) {
        expect(
          tester.getSize(find.byKey(const ValueKey('mv-video-surface'))).height,
          closeTo(math.min(size.height, size.width * 9 / 16), 1),
          reason: 'Fullscreen controls must overlay the video',
        );
      }
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byTooltip('全屏'), findsOneWidget);
      expect(find.byKey(const ValueKey('mv-video-surface')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    });
  }

  testWidgets('fullscreen hides controls until tapped and restores system UI', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    VideoPlayerPlatform.instance = _VideoPlatform();
    await tester.pumpWidget(
      MaterialApp(
        home: MvPlayerPage(
          video: const MusicVideo(
            id: 'v',
            hash: 'hash',
            title: 'MV',
            artist: '歌手',
          ),
          uri: Uri.parse('https://video.example.com/mv.mp4'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全屏'));
    await tester.pumpAndSettle();
    expect(
      calls.any(
        (call) =>
            call.method == 'SystemChrome.setEnabledSystemUIMode' &&
            call.arguments == 'SystemUiMode.immersiveSticky',
      ),
      isTrue,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    await tester.tapAt(const Offset(422, 195));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      calls.any(
        (call) =>
            call.method == 'SystemChrome.setEnabledSystemUIMode' &&
            call.arguments == 'SystemUiMode.edgeToEdge',
      ),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  });

  testWidgets('retry resolves a fresh playback URL through the opening flow', (
    tester,
  ) async {
    final platform = _VideoPlatform()..fail = true;
    VideoPlayerPlatform.instance = platform;
    final service = _Service()
      ..retryUri = Uri.parse('https://video.example.com/fresh.mp4');
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => playMusicVideo(
              context: context,
              service: service,
              video: const MusicVideo(
                id: 'v',
                hash: 'hash',
                title: 'MV',
                artist: '歌手',
              ),
            ),
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    service.result.complete(Uri.parse('https://video.example.com/expired.mp4'));
    await tester.pumpAndSettle();
    platform.fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(service.requests, 2);
    expect(platform.sources.last, 'https://video.example.com/fresh.mp4');
    expect(find.byKey(const ValueKey('mv-video-surface')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  });

  testWidgets(
    'fullscreen retry restarts control hiding after playback resumes',
    (tester) async {
      final platform = _VideoPlatform();
      VideoPlayerPlatform.instance = platform;
      await tester.pumpWidget(
        MaterialApp(
          home: MvPlayerPage(
            video: const MusicVideo(
              id: 'v',
              hash: 'hash',
              title: 'MV',
              artist: '歌手',
            ),
            uri: Uri.parse('https://video.example.com/mv.mp4'),
            resolveUri: () async =>
                Uri.parse('https://video.example.com/fresh.mp4'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('全屏'));
      await tester.pumpAndSettle();
      platform.streams[0]!.addError(
        PlatformException(code: 'VideoError', message: 'expired'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsOneWidget);
      expect(platform.sources.last, 'https://video.example.com/fresh.mp4');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    },
  );

  for (final stop in ['completed', 'error', 'background']) {
    testWidgets('fullscreen shows controls again on $stop', (tester) async {
      final platform = _VideoPlatform();
      VideoPlayerPlatform.instance = platform;
      await tester.pumpWidget(
        MaterialApp(
          home: MvPlayerPage(
            video: const MusicVideo(
              id: 'v',
              hash: 'hash',
              title: 'MV',
              artist: '歌手',
            ),
            uri: Uri.parse('https://video.example.com/mv.mp4'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('全屏'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      expect(find.byType(Slider), findsNothing);
      if (stop == 'background') {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      } else if (stop == 'error') {
        platform.streams[0]!.addError(
          PlatformException(code: 'VideoError', message: 'expired'),
        );
      } else {
        platform.streams[0]!.add(
          VideoEvent(eventType: VideoEventType.completed),
        );
      }
      await tester.pumpAndSettle();
      expect(find.byTooltip('退出全屏'), findsWidgets);
      if (stop == 'completed') expect(find.byTooltip('重新播放'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    });
  }

  testWidgets('video error offers in-app retry and never opens a browser', (
    tester,
  ) async {
    final platform = _VideoPlatform()..fail = true;
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(
      MaterialApp(
        home: MvPlayerPage(
          video: const MusicVideo(
            id: 'v',
            hash: 'hash',
            title: 'MV',
            artist: '歌手',
          ),
          uri: Uri.parse('https://video.example.com/mv.mp4'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('重试'), findsOneWidget);
    platform.fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mv-video-surface')), findsOneWidget);
    expect(platform.calls, contains('play'));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  });

  testWidgets(
    'returning during initial load does not start video automatically',
    (tester) async {
      final platform = _VideoPlatform()..holdInitialization = true;
      VideoPlayerPlatform.instance = platform;
      await tester.pumpWidget(
        MaterialApp(
          home: MvPlayerPage(
            video: const MusicVideo(
              id: 'v',
              hash: 'hash',
              title: 'MV',
              artist: '歌手',
            ),
            uri: Uri.parse('https://video.example.com/mv.mp4'),
          ),
        ),
      );
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      platform.streams[0]!.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          size: const Size(1920, 1080),
          duration: const Duration(minutes: 1),
        ),
      );
      await tester.pumpAndSettle();
      expect(platform.calls, isNot(contains('play')));
      await tester.tap(find.byTooltip('播放'));
      await tester.pump();
      expect(platform.calls, contains('play'));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    },
  );

  testWidgets(
    'leaving the MV page during resolution does not pause or open video',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox();
            },
          ),
        ),
      );
      final service = _Service();
      var active = true;
      var pauses = 0;
      final opening = playMusicVideo(
        context: context,
        service: service,
        video: const MusicVideo(
          id: 'one',
          hash: 'mv',
          title: '歌曲',
          artist: '歌手',
        ),
        onBeforePlay: () async {
          pauses++;
        },
        isActive: () => active,
      );
      active = false;
      service.result.complete(Uri.parse('https://video.example.com/mv.mp4'));
      await opening;
      expect(pauses, 0);
    },
  );
}

class _VideoPlatform extends VideoPlayerPlatform {
  final calls = <String>[];
  final sources = <String?>[];
  final streams = <int, StreamController<VideoEvent>>{};
  Duration position = Duration.zero;
  bool fail = false;
  bool holdInitialization = false;
  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource.uri);
    final id = streams.length;
    final stream = StreamController<VideoEvent>();
    streams[id] = stream;
    if (fail) {
      stream.addError(
        PlatformException(code: 'VideoError', message: 'Test video error'),
      );
    } else if (!holdInitialization) {
      stream.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          size: const Size(1920, 1080),
          duration: const Duration(minutes: 1),
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => streams[playerId]!.stream;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand(
        key: ValueKey('mv-video-surface'),
        child: ColoredBox(color: Colors.black),
      );
  @override
  Future<void> play(int playerId) async {
    calls.add('play');
  }

  @override
  Future<void> pause(int playerId) async {
    calls.add('pause');
  }

  @override
  Future<void> dispose(int playerId) async {
    calls.add('dispose');
    await streams[playerId]!.close();
  }

  @override
  Future<void> seekTo(int playerId, Duration value) async {
    position = value;
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
}
