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
  bool failDaily = false;
  @override
  Future<List<Audiobook>> homeSection(String section) async {
    if (section == 'daily' && failDaily) throw StateError('network');
    return [Audiobook(id: section, title: '$section 推荐')];
  }

  @override
  Future<Audiobook> detail(Audiobook book) async => book;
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
  @override
  AudiobookPlaybackSession? get audiobookSession => activeSession;
  AudiobookPlaybackSession? activeSession;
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
    AudiobookPlaybackSession session, {
    List<Song>? orderedSongs,
  }) => playSong(song, queue: List<Song>.of(orderedSongs ?? session.songs));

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
    'descending filtered and shuffled playback use explicit visible queues',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      final service = _Service();
      const book = Audiobook(id: 'book', title: '书名');
      final session = AudiobookPlaybackSession(service, book);
      session.songs.addAll(
        List.generate(
          8,
          (i) => Song(id: '$i', hash: '$i', title: '章节$i', artist: '作者'),
        ),
      );
      session.hasMore = false;
      final player = _Player()..activeSession = session;
      final auth = _Auth();
      await tester.pumpWidget(
        MaterialApp(
          home: AudiobookChaptersPage(
            book: book,
            service: service,
            player: player,
            auth: auth,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('章节正序'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('章节倒序').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('播放全部'));
      await tester.pump();
      expect(player.playedQueue!.map((s) => s.hash), [
        '7',
        '6',
        '5',
        '4',
        '3',
        '2',
        '1',
        '0',
      ]);
      await tester.enterText(find.byType(TextField), '章节3');
      await tester.pump();
      await tester.tap(find.text('播放全部'));
      await tester.pump();
      expect(player.playedQueue!.map((s) => s.hash), ['3']);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await tester.tap(find.text('随机播放'));
      await tester.pump();
      expect(
        player.playedQueue!.map((s) => s.hash).toSet(),
        session.songs.map((s) => s.hash).toSet(),
      );
      expect(player.playedQueue!.first.hash, player.played!.hash);
      expect(
        player.playedQueue!.map((s) => s.hash),
        isNot(['7', '6', '5', '4', '3', '2', '1', '0']),
      );
      await tester.pumpWidget(const SizedBox());
      player.dispose();
      auth.dispose();
      theme.dispose();
      session.dispose();
    },
  );
  testWidgets(
    'reopening the active book reuses its session without another loader',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      final service = _Service();
      const book = Audiobook(id: 'book', title: '书名');
      final session = AudiobookPlaybackSession(service, book);
      await session.loadMore();
      final player = _Player()..activeSession = session;
      final auth = _Auth();
      await tester.pumpWidget(
        MaterialApp(
          home: AudiobookChaptersPage(
            book: book,
            service: service,
            player: player,
            auth: auth,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('第1章'), findsOneWidget);
      expect(service.pages, [1]);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
      auth.dispose();
      theme.dispose();
      session.dispose();
    },
  );
  testWidgets(
    'home section failure retries independently and refreshes all groups',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      final service = _Service()..failDaily = true;
      final player = _Player();
      final auth = _Auth();
      final key = GlobalKey<AudiobookSectionState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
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
      expect(find.text('免费听书库'), findsOneWidget);
      expect(find.text('分类 · 排序 · 男/女频 · 连载状态'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('免费听书库')).dy,
        lessThan(tester.getTopLeft(find.text('每日推荐')).dy),
      );
      expect(find.text('推荐加载失败，请重试'), findsOneWidget);
      expect(find.text('rank 推荐'), findsOneWidget);
      service.failDaily = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('daily 推荐'), findsOneWidget);
      expect(find.text('推荐加载失败，请重试'), findsNothing);
      await key.currentState!.refresh();
      await tester.pumpAndSettle();
      expect(find.text('daily 推荐'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
      auth.dispose();
      theme.dispose();
    },
  );
  testWidgets(
    'chapter playback retains shared queue through pagination and sorting',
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
      expect(find.text('含付费内容，播放以账号权限为准'), findsOneWidget);
      await tester.tap(find.text('第1章'));
      await tester.pump();
      expect(player.played?.hash, 'hash1');
      expect(player.playedQueue, hasLength(1));
      await tester.ensureVisible(find.text('加载更多'));
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('第2章'));
      await tester.tap(find.text('第2章'));
      await tester.pump();
      expect(player.played?.hash, 'hash2');
      expect(player.playedQueue?.map((s) => s.hash), ['hash1', 'hash2']);
      expect(service.pages, [1, 2]);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
      auth.dispose();
      theme.dispose();
    },
  );
}
