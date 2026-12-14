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
  List<Song> queue;
  @override
  int currentIndex;
  @override
  Song? get currentSong => currentIndex < 0 ? null : queue[currentIndex];
  @override
  bool get isPlaying => true;
  @override
  bool get isPersonalFmActive => false;

  @override
  Future<void> updateQueue(List<Song> songs) async {
    final current = currentSong;
    queue = List.of(songs);
    currentIndex = current == null ? -1 : queue.indexOf(current);
    notifyListeners();
  }

  Song? playedSong;
  List<Song>? playedQueue;

  @override
  Future<void> playSong(
    Song song, {
    List<Song>? queue,
    bool preservePersonalFmSession = false,
    bool automaticRecovery = false,
    Duration startPosition = Duration.zero,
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

  testWidgets('queue lists songs without a search row', (tester) async {
    final player = _QueuePlayer(_songs, 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showPlaybackQueuePanel(context: context, player: player),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('搜索全曲库'), findsNothing);
    expect(find.byKey(const ValueKey('playback-queue-search')), findsNothing);
    for (final song in _songs) {
      expect(find.text(song.title), findsOneWidget);
    }
    expect(find.text('正在播放'), findsOneWidget);
    expect(player.queue, _songs);
    await tester.tap(find.byTooltip('关闭播放列表'));
    await tester.pumpAndSettle();
    expect(find.text('播放列表'), findsNothing);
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
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showPlaybackQueuePanel(context: context, player: player),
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
    await tester.drag(find.byType(ReorderableListView), const Offset(0, 4000));
    await tester.pumpAndSettle();
    expect(find.text('Track 0').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('列表操作'));
    await tester.pumpAndSettle();
    expect(find.text('去除重复歌曲'), findsNothing);
    expect(find.text('撤销上次编辑'), findsNothing);
    await tester.tap(find.text('清空其他歌曲'));
    await tester.pumpAndSettle();
    expect(player.playedSong, isNull);
    expect(player.queue, [songs[24]]);
    expect(find.text('播放列表'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭播放列表'));
    await tester.pumpAndSettle();
    expect(find.text('播放列表'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('queue edits and selects tracks inside the same panel', (
    tester,
  ) async {
    final player = _QueuePlayer(_songs, 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showPlaybackQueuePanel(context: context, player: player),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    Future<void> choose(String tooltip, String action) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('管理队列'), findsNothing);
    await choose('Golden Hour 的操作', '上移');
    expect(player.queue, [_songs[0], _songs[2], _songs[1]]);
    await choose('Blue Sky 的操作', '移出列表');
    expect(player.queue, [_songs[2], _songs[1]]);
    await choose('列表操作', '多选歌曲');
    await choose('列表操作', '选择其余歌曲');
    expect(find.text('已选 1 首'), findsOneWidget);
    await choose('列表操作', '删除选中歌曲');
    expect(player.queue, [_songs[1]]);
    expect(player.currentSong, _songs[1]);
    expect(player.playedSong, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a handle reorders tracks without changing playback', (
    tester,
  ) async {
    final player = _QueuePlayer(_songs, 0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showPlaybackQueuePanel(context: context, player: player),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final handles = find.byType(ReorderableDelayedDragStartListener);
    final drag = await tester.startGesture(tester.getCenter(handles.first));
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveBy(const Offset(0, 130));
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(player.queue, [_songs[1], _songs[2], _songs[0]]);
    expect(player.currentSong, _songs[0]);
    expect(player.playedSong, isNull);
  });

  testWidgets('a wearable-size sheet keeps the row actions available', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(220, 250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final player = _QueuePlayer(_songs, 0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showPlaybackQueuePanel(context: context, player: player),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.byTooltip('Blue Sky 的操作'));
    await tester.pumpAndSettle();
    expect(find.text('下移'), findsOneWidget);
    expect(find.text('移出列表'), findsNothing);
    await tester.tap(find.text('下移'));
    await tester.pumpAndSettle();
    expect(player.queue, [_songs[1], _songs[0], _songs[2]]);
    expect(tester.takeException(), isNull);
  });
}
