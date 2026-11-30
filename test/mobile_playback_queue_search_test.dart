import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/download_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/ui/pages/player_page.dart';
import 'package:kgka_music_hl/ui/pages/search_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Player extends ChangeNotifier implements PlayerController {
  @override
  MusicApi get api => _Api();
  @override
  DownloadController? get downloadController => null;
  @override
  AudioQuality get audioQuality => AudioQuality.standard;
  @override
  final queue = const [
    Song(id: '1', title: 'Blue Sky', artist: 'Luna', hash: '1'),
    Song(id: '2', title: 'Night Drive', artist: 'Luna', hash: '2'),
    Song(id: '3', title: 'Golden Hour', artist: 'Milo', hash: '3'),
  ];
  @override
  Song? get currentSong => queue[1];
  @override
  int get currentIndex => 1;
  @override
  bool get isPlaying => true;
  @override
  bool get isPlaybackRequested => true;
  @override
  PlaybackMode get playbackMode => PlaybackMode.playlistLoop;
  @override
  String get playbackModeLabel => '歌单循环';
  @override
  bool get isBuffering => false;
  @override
  bool get isPreparing => false;
  @override
  bool get isAccompaniment => false;
  @override
  bool get isMatchingAccompaniment => false;
  @override
  bool get isPersonalFmActive => false;
  @override
  bool get keepScreenOnEnabled => false;
  @override
  String? get errorMessage => null;
  @override
  Duration get smoothPosition => Duration.zero;
  @override
  List<LyricLine> get lyrics => const [];
  @override
  bool get drawLightLyricsEnabled => false;
  @override
  bool get lyricBlurEnabled => false;
  @override
  bool get lyricPlaybackControlsEnabled => true;
  @override
  bool get isScrubbing => false;
  @override
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  @override
  Duration get duration => const Duration(minutes: 3);
  @override
  SongClimax? get climax => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements MusicApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends ChangeNotifier implements AuthController {
  @override
  bool isLiked(Song song) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ThemeController();
  });

  testWidgets(
    'mobile queue opens global search after closing and preserves queue',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final player = _Player();
      final auth = _Auth();
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(player: player, auth: auth),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('左滑看歌词'), findsNothing);
      final pages = find.byType(PageView);
      await tester.drag(pages, const Offset(-380, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<PageView>(pages).controller!.page, 1);
      expect(find.textContaining('右滑回封面'), findsNothing);
      await tester.tap(find.byTooltip('播放列表'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('mobile-playback-queue-search')),
        findsNothing,
      );
      expect(find.text('Blue Sky'), findsOneWidget);
      expect(find.byTooltip('列表操作'), findsOneWidget);
      expect(find.byTooltip('Blue Sky 的操作'), findsOneWidget);
      await tester.tap(find.byTooltip('列表操作'));
      await tester.pumpAndSettle();
      expect(find.text('多选歌曲'), findsOneWidget);
      expect(find.text('去除重复歌曲'), findsNothing);
      expect(find.text('撤销上次编辑'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Golden Hour'), findsOneWidget);
      expect(find.textContaining('正在播放'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(BottomSheet), findsNothing);
      final search = find.byTooltip('搜索歌曲');
      expect(search, findsOneWidget);
      await tester.tap(search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final searchPage = tester.widget<SearchPage>(find.byType(SearchPage));
      expect(searchPage.player, same(player));
      expect(searchPage.auth, same(auth));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PlayerPage), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(player.queue.length, 3);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
