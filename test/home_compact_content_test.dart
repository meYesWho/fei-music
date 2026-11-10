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
  Future<List<Song>> fmSongs(
    FmStation station, {
    int offset = -1,
    int size = 20,
  }) async => [];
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
  for (final scenario in [
    (375.0, 1.0),
    (375.0, 1.8),
    (320.0, 1.8),
    (800.0, 1.0),
  ]) {
    final (width, scale) = scenario;
    testWidgets(
      'compact homepage keeps later songs and playlists reachable at $width / $scale',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final theme = ThemeController();
        final auth = _Auth();
        final player = _Player();
        tester.view.physicalSize = Size(width, width == 800 ? 400 : 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: scale == 1 ? Brightness.light : Brightness.dark,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: width == 800,
              ),
              child: child!,
            ),
            home: Scaffold(
              body: HomePage(
                api: _Api(),
                auth: auth,
                player: player,
                theme: theme,
                cache: _Cache(),
                downloads: _Downloads(),
                localMusic: _Local(),
                updateCheck: Future.value(null),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final radioCards = find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == '_FeatureCard',
        );
        expect(radioCards, findsNWidgets(2));
        for (final card in radioCards.evaluate()) {
          final size = tester.getSize(find.byWidget(card.widget));
          expect((size.width - size.height).abs(), lessThanOrEqualTo(1));
          expect(size.width, lessThanOrEqualTo(132));
        }
        final masterCover = find.descendant(
          of: find
              .byWidgetPredicate(
                (widget) => widget.runtimeType.toString() == '_HomeSongRow',
              )
              .first,
          matching: find.byType(Artwork),
        );
        expect(tester.getSize(masterCover), const Size(48, 48));
        final topSongCover = find.descendant(
          of: find
              .byWidgetPredicate(
                (widget) => widget.runtimeType.toString() == '_TopSongCard',
              )
              .first,
          matching: find.byType(Artwork),
        );
        expect(tester.getSize(topSongCover), const Size(88, 88));
        final songPages = find.byType(PageView);
        await tester.ensureVisible(songPages);
        await tester.pumpAndSettle();
        await tester.drag(songPages, Offset(-width * .9, 0));
        await tester.pumpAndSettle();
        final target = width >= 650 ? 6 : 3;
        await tester.tap(find.text('歌曲$target').first);
        expect(player.played?.hash, 'hash$target');
        expect(player.playedQueue, hasLength(8));
        await tester.ensureVisible(find.text('推荐歌单'));
        await tester.pumpAndSettle();
        final rail = find.ancestor(
          of: find.text('歌单0'),
          matching: find.byType(ListView),
        );
        expect(rail, findsOneWidget);
        await tester.drag(rail, const Offset(-1400, 0));
        await tester.pumpAndSettle();
        expect(find.text('歌单9'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        player.dispose();
        auth.dispose();
        theme.dispose();
      },
    );
  }
}
