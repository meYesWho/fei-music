import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/ui/widgets/playback_queue_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QueuePlayer extends ChangeNotifier implements PlayerController {
  _QueuePlayer(this.queue, this.currentIndex);

  @override
  final List<Song> queue;
  @override
  int currentIndex;
  @override
  Song? get currentSong => queue[currentIndex];
  @override
  bool get isPlaying => true;
  @override
  bool get isPersonalFmActive => false;

  Song? playedSong;
  List<Song>? playedQueue;

  @override
  Future<void> playSong(
    Song song, {
    List<Song>? queue,
    bool preservePersonalFmSession = false,
  }) async {
    playedSong = song;
    playedQueue = queue;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _songs = [
  Song(id: '1', title: 'Blue Sky', artist: 'Luna', hash: '1'),
  Song(id: '2', title: 'Night Drive', artist: 'Luna', hash: '2'),
  Song(id: '3', title: 'Golden Hour', artist: 'Milo', hash: '3'),
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ThemeController();
  });

  testWidgets('queue search opens the global search entry without filtering', (
    tester,
  ) async {
    final player = _QueuePlayer(_songs, 1);
    var searchCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlaybackQueuePanel(
                context: context,
                player: player,
                onOpenSearch: () {
                  expect(ModalRoute.of(context)!.isCurrent, isTrue);
                  searchCount++;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const Scaffold(appBar: null, body: Text('全曲库搜索页面')),
                    ),
                  );
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('搜索全曲库'), findsOneWidget);
    for (final song in _songs) {
      expect(find.text(song.title), findsOneWidget);
    }
    expect(find.text('正在播放'), findsOneWidget);
    expect(player.queue, _songs);
    await tester.tap(find.byKey(const ValueKey('playback-queue-search')));
    await tester.pumpAndSettle();
    expect(searchCount, 1);
    expect(find.text('全曲库搜索页面'), findsOneWidget);
    expect(find.text('播放队列'), findsNothing);
    expect(player.queue, _songs);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final song in _songs) {
      expect(find.text(song.title), findsOneWidget);
    }
    await tester.tap(find.byTooltip('关闭播放队列'));
    await tester.pumpAndSettle();
    expect(searchCount, 1);
    expect(find.text('播放队列'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('queue still scrolls to current song and clears other songs', (
    tester,
  ) async {
    final songs = List.generate(
      30,
      (index) => Song(
        id: '$index',
        title: 'Track $index',
        artist: 'Artist',
        hash: '$index',
      ),
    );
    final player = _QueuePlayer(songs, 24);
    var searchCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlaybackQueuePanel(
                context: context,
                player: player,
                showClearAction: true,
                onOpenSearch: () => searchCount++,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Track 24').hitTestable(), findsOneWidget);
    expect(find.text('正在播放').hitTestable(), findsOneWidget);
    expect(find.text('30 首歌曲'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, 4000));
    await tester.pumpAndSettle();
    expect(find.text('Track 0').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('清空队列，保留当前歌曲'));
    await tester.pumpAndSettle();
    expect(player.playedSong, songs[24]);
    expect(player.playedQueue, [songs[24]]);
    expect(searchCount, 0);
    expect(find.text('播放队列'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
