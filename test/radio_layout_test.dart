import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/controllers/download_controller.dart';
import 'package:kgka_music_hl/controllers/local_music_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/mv_service.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/ui/pages/home_page.dart';
import 'package:kgka_music_hl/ui/widgets/artwork.dart';

final songs = List.generate(
  8,
  (i) => Song(id: '$i', hash: 'hash$i', title: '歌曲$i', artist: '歌手'),
);

class _Mv implements MvService {
  @override
  Future<List<MusicVideo>> featured() async => [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Api implements MusicApi {
  int stationCount = 10;
  @override
  MvService get mv => _Mv();
  @override
  Future<DailyRecommend> dailyRecommend() async =>
      DailyRecommend(title: '推荐', songs: songs);
  @override
  Future<List<PlaylistSummary>> recommendedPlaylists({
    int page = 1,
    int categoryId = 0,
  }) async =>
      List.generate(10, (i) => PlaylistSummary(id: '$i', title: '歌单$i'));
  @override
  Future<List<AlbumShopItem>> albumShop({
    int page = 1,
    int pageSize = 30,
  }) async => [];
  @override
  Future<List<Song>> topSongs({int type = 21608, int page = 1}) async => songs;
  @override
  Future<List<TopAlbumItem>> topAlbums({
    int page = 1,
    int pageSize = 30,
  }) async => [];
  @override
  Future<List<RecommendedSongCard>> recommendedSongCards() async => [
    RecommendedSongCard(cardId: 1, title: '猜你喜欢的歌', songs: songs),
  ];
  @override
  Future<List<FmStation>> fmRecommendedStations() async => List.generate(
    stationCount,
    (i) => FmStation(id: 'station$i', name: '推荐电台$i', type: 0),
  );
  @override
  Future<List<FmClassGroup>> fmClassGroups() async => [];
  @override
  Future<Map<String, FmImage>> fmImages(List<String> ids) async => {};
  @override
  Future<List<Song>> fmSongs(
    FmStation station, {
    int offset = -1,
    int size = 20,
  }) async => songs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Auth extends ChangeNotifier implements AuthController {
  @override
  bool get isLoggedIn => false;
  @override
  bool get isRestoring => false;
  @override
  bool isLiked(Song song) => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Player extends ChangeNotifier implements PlayerController {
  Song? played;
  List<Song>? playedQueue;
  @override
  Song? get currentSong => null;
  @override
  bool get isPlaying => false;
  @override
  bool get isPersonalFmActive => false;
  @override
  bool get isLoadingPersonalFm => false;
  @override
  bool get autoPlayOnStartupEnabled => false;
  @override
  Future<void> get settingsRestored async {}
  @override
  Future<void> playSong(
    Song song, {
    List<Song>? queue,
    bool preservePersonalFmSession = false,
    Duration startPosition = Duration.zero,
    bool automaticRecovery = false,
  }) async {
    played = song;
    playedQueue = queue;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Cache extends CacheService {
  @override
  Future<CacheResult<T>?> read<T>(
    String key, {
    required T Function(Map<String, dynamic>) decode,
    Duration ttl = const Duration(hours: 24),
  }) async => null;
  @override
  Future<void> write(String key, Map<String, dynamic> json) async {}
}

class _Downloads implements DownloadController {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Local implements LocalMusicController {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  testWidgets(
    'radio square cards support small screens landscape and large text',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final scenario in [
        (375.0, 812.0, 1.0),
        (320.0, 812.0, 1.8),
        (812.0, 375.0, 1.8),
      ]) {
        final (width, height, scale) = scenario;
        SharedPreferences.setMockInitialValues({});
        final theme = ThemeController();
        final player = _Player();
        final auth = _Auth();
        final api = _Api();
        tester.view.physicalSize = Size(width, height);
        tester.view.devicePixelRatio = 1;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: scale == 1 ? Brightness.light : Brightness.dark,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: Scaffold(
              body: HomePage(
                api: api,
                auth: auth,
                player: player,
                cache: _Cache(),
                theme: theme,
                downloads: _Downloads(),
                localMusic: _Local(),
                updateCheck: Future.value(null),
                sectionIndex: 2,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final pageScroll = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('推荐电台0'),
          180,
          scrollable: pageScroll,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('刷新').last);
        await tester.pumpAndSettle();
        final cover = find.descendant(
          of: find
              .ancestor(of: find.text('推荐电台0'), matching: find.byType(InkWell))
              .first,
          matching: find.byType(Artwork),
        );
        final size = tester.getSize(cover);
        expect(size.width, size.height);
        expect(size.width, lessThanOrEqualTo(120));
        await tester.tap(find.text('推荐电台0'));
        await tester.pumpAndSettle();
        expect(player.playedQueue, songs);
        final rail = find.ancestor(
          of: find.text('推荐电台0'),
          matching: find.byType(ListView),
        );
        await tester.drag(rail, const Offset(-1400, 0));
        await tester.pumpAndSettle();
        expect(find.text('推荐电台9'), findsOneWidget);
        api.stationCount = 1;
        await tester.ensureVisible(find.text('推荐电台'));
        await tester.tap(find.byTooltip('刷新').last);
        await tester.pumpAndSettle();
        final featured = find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == '_RadioFeaturedStation',
        );
        expect(featured, findsOneWidget);
        expect(tester.getSize(featured).width, width - 32);
        final square = find.descendant(
          of: featured,
          matching: find.byType(Artwork),
        );
        expect(tester.getSize(square), const Size(88, 88));
        final label = tester.getRect(find.text('推荐电台0'));
        expect(label.left, greaterThan(tester.getRect(square).right));
        await tester.ensureVisible(featured);
        await tester.tap(find.text('推荐电台0'));
        await tester.pumpAndSettle();
        expect(player.playedQueue, songs);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
        player.dispose();
        auth.dispose();
        theme.dispose();
      }
    },
  );
}
