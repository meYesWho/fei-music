import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';

class _DurationPlayer extends AudioPlayer {
  final durations = StreamController<Duration?>.broadcast();
  @override
  Stream<Duration?> get durationStream => durations.stream;
  @override
  Future<void> dispose() async {
    await durations.close();
    await super.dispose();
  }
}

class _Handler extends MusicAudioHandler {
  @override
  // ignore: overridden_fields
  final _DurationPlayer audioPlayer = _DurationPlayer();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('car media browser exposes the queue and current track', () async {
    final handler = MusicAudioHandler();
    addTearDown(handler.close);
    const first = Song(id: 'a', hash: 'a', title: 'A', artist: 'Artist');
    const second = Song(id: 'b', hash: 'b', title: 'B', artist: 'Artist');
    final changed = handler
        .subscribeToChildren(AudioService.browsableRootId)
        .first;
    await handler.setSongQueue(
      queueSongs: [first, second],
      queueIndex: 1,
      currentSong: second,
    );
    expect(await changed, isEmpty);
    expect(
      (await handler.getChildren(
        AudioService.browsableRootId,
      )).map((item) => item.id),
      ['a', 'b'],
    );
    expect(
      (await handler.getChildren(AudioService.recentRootId)).single.id,
      'b',
    );
    expect((await handler.getMediaItem('a'))?.title, 'A');
    String? requestedId;
    handler.onPlayMediaId = (id) async => requestedId = id;
    await handler.skipToQueueItem(1);
    expect(requestedId, 'b');
  });

  test('a queue refresh preserves the current lyric metadata', () async {
    final handler = MusicAudioHandler();
    addTearDown(handler.close);
    const song = Song(id: 'a', hash: 'a', title: 'Song', artist: 'Artist');
    Future<void> refresh() => handler.setSongQueue(
      queueSongs: [song],
      queueIndex: 0,
      currentSong: song,
    );
    await refresh();
    handler.updateLyricMetadata(lyricText: 'Current line');
    await refresh();
    expect(handler.mediaItem.value?.extras?['currentLyric'], 'Current line');
  });
  testWidgets('lock screen duration follows the decoded audio duration', (
    tester,
  ) async {
    final handler = _Handler();
    handler.mediaItem.add(const MediaItem(id: 'a', title: 'Song'));
    handler.audioPlayer.durations.add(const Duration(seconds: 180));
    await tester.pump();
    expect(handler.mediaItem.value!.duration, const Duration(seconds: 180));
    unawaited(handler.close());
    await tester.pump();
  });
}
