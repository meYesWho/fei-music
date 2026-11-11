import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/audiobook_service.dart';
import 'package:kgka_music_hl/ui/pages/audiobook_page.dart';

class _Service implements AudiobookService {
  final pages = <int>[];
  int novelLoads = 0;
  bool failNovels = false;
  bool repeatedPages = false;
  @override
  Future<List<Audiobook>> freeNovels() async {
    novelLoads++;
    if (failNovels) throw StateError('network');
    return const [Audiobook(id: 'novel', title: '小说榜推荐')];
  }

  @override
  Future<AudiobookPageData> recommendations({
    int page = 1,
    int pageSize = 20,
  }) async {
    pages.add(page);
    if (repeatedPages) {
      final group = page <= 4 ? 0 : page - 4;
      return AudiobookPageData(
        books: List.generate(
          20,
          (i) =>
              Audiobook(id: '${group * 20 + i}', title: '推荐${group * 20 + i}'),
        ),
        hasMore: true,
      );
    }
    return AudiobookPageData(
      books: page <= 10 ? [] : [const Audiobook(id: 'free', title: '免费故事')],
      hasMore: page <= 10,
    );
  }

  @override
  Future<AudiobookChapters> chapters(
    Audiobook book, {
    int page = 1,
    int pageSize = 30,
  }) async {
    pages.add(page);
    return AudiobookChapters(
      songs: [
        Song(id: '$page', hash: 'hash$page', title: '第$page章', artist: '作者'),
      ],
      hasMore: page < 2,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  Song? played;
  List<Song>? playedQueue;
  @override
  bool get isPlaying => false;
  @override
  Song? get currentSong => null;
  @override
  String? get errorMessage => null;
  @override
  Future<void> playAudiobookChapter(
    Song song,
    AudiobookPlaybackSession session,
  ) => playSong(song, queue: List<Song>.of(session.songs));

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends ChangeNotifier implements AuthController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'fills unique recommendations past repeated pages and loads on scroll',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      final service = _Service()..repeatedPages = true;
      final player = _Player();
      final auth = _Auth();
      final scroll = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              controller: scroll,
              slivers: [
                AudiobookSection(service: service, player: player, auth: auth),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Pages 2–4 repeat page 1; later pages still contain new free books.
      expect(service.pages, [1, 2, 3, 4, 5, 6]);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(service.pages, List.generate(9, (i) => i + 1));
      // Layout changes alone must not start an unbounded request chain.
      await tester.pumpAndSettle();
      expect(service.pages.length, 9);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('免费小说'));
      await tester.pumpAndSettle();
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(service.pages.length, 9);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      player.dispose();
      auth.dispose();
      theme.dispose();
    },
  );

  testWidgets('section embeds in a scroll view and refresh resets pagination', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    final service = _Service();
    final player = _Player();
    final auth = _Auth();
    final key = GlobalKey<AudiobookSectionState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: Text('首页分区')),
              AudiobookSection(
                key: key,
                service: service,
                player: player,
                auth: auth,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('首页分区'), findsOneWidget);
    expect(find.text('免费小说'), findsOneWidget);
    expect(find.text('免费推荐'), findsOneWidget);
    expect(find.text('小说榜推荐'), findsNothing);
    await tester.tap(find.text('免费小说'));
    await tester.pumpAndSettle();
    expect(find.text('小说榜推荐'), findsOneWidget);
    await tester.tap(find.text('免费推荐'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续加载'));
    await tester.pumpAndSettle();
    expect(find.text('免费故事'), findsOneWidget);
    await key.currentState!.refresh();
    await tester.pumpAndSettle();
    expect(service.pages, [
      ...List.generate(11, (i) => i + 1),
      ...List.generate(10, (i) => i + 1),
    ]);
    expect(service.novelLoads, 2);
    expect(find.text('免费故事'), findsNothing);
    expect(find.text('继续加载'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    auth.dispose();
    theme.dispose();
  });

  testWidgets('novel failure can retry without blocking free recommendations', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    final service = _Service()..failNovels = true;
    final player = _Player();
    final auth = _Auth();
    await tester.pumpWidget(
      MaterialApp(
        home: AudiobookPage(service: service, player: player, auth: auth),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('免费小说加载失败，请重试'), findsNothing);
    await tester.tap(find.text('继续加载'));
    await tester.pumpAndSettle();
    expect(find.text('免费故事'), findsOneWidget);
    await tester.tap(find.text('免费小说'));
    await tester.pumpAndSettle();
    expect(find.text('免费小说加载失败，请重试'), findsOneWidget);
    service.failNovels = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('小说榜推荐'), findsOneWidget);
    expect(find.text('免费故事'), findsNothing);
    await tester.tap(find.text('免费推荐'));
    await tester.pumpAndSettle();
    expect(find.text('免费故事'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    theme.dispose();
    player.dispose();
    auth.dispose();
  });

  testWidgets('empty filtered page still offers loading the next free books', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    final service = _Service();
    final player = _Player();
    final auth = _Auth();
    await tester.pumpWidget(
      MaterialApp(
        home: AudiobookPage(service: service, player: player, auth: auth),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂时没有可展示的免费内容'), findsOneWidget);
    await tester.tap(find.text('继续加载'));
    await tester.pumpAndSettle();
    expect(find.text('免费故事'), findsOneWidget);
    expect(service.pages, List.generate(11, (i) => i + 1));
    expect(find.text('继续加载'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    auth.dispose();
    theme.dispose();
  });

  testWidgets(
    'chapter playback uses loaded queue and only loads more on request',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      final service = _Service();
      final player = _Player();
      final auth = _Auth();
      await tester.pumpWidget(
        MaterialApp(
          home: AudiobookChaptersPage(
            book: const Audiobook(id: 'book', title: '书名', isPaid: true),
            service: service,
            player: player,
            auth: auth,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('含付费内容，播放以当前账号权限为准'), findsOneWidget);
      await tester.tap(find.text('第1章'));
      await tester.pump();
      expect(player.played?.hash, 'hash1');
      expect(player.playedQueue, hasLength(1));
      expect(service.pages, [1]);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('第2章'));
      await tester.pump();
      expect(player.played?.hash, 'hash2');
      expect(player.playedQueue?.map((song) => song.hash), ['hash1', 'hash2']);
      expect(service.pages, [1, 2]);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
      auth.dispose();
      theme.dispose();
    },
  );
}
