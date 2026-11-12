import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/audiobook_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';

class _Service implements AudiobookService {
  final pages = <int>[];
  bool fail = false;
  Completer<void>? pending;
  @override
  Future<AudiobookChapters> chapters(
    Audiobook book, {
    int page = 1,
    int pageSize = 30,
  }) async {
    pages.add(page);
    if (page > 1) await pending?.future;
    if (fail) throw StateError('offline');
    return AudiobookChapters(
      songs: List.generate(page == 1 ? 30 : 2, (i) {
        final n = (page - 1) * 30 + i + 1;
        return Song(id: '$n', hash: '$n', title: '第$n集', artist: '作者');
      }),
      hasMore: page == 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends MusicApi {
  _Api(super.client, this.service);
  final AudiobookService service;
  @override
  AudiobookService get audiobooks => service;
  @override
  Future<PlayUrl> songUrl(
    Song song, {
    AudioQuality quality = AudioQuality.standard,
    bool hashOnly = false,
  }) async =>
      PlayUrl.fromJson({'url': 'https://example.invalid/${song.hash}.mp3'});
  @override
  Future<List<LyricLine>> lyrics(Song song) async => [];
  @override
  Future<SongClimax?> songClimax(String hash) async => null;
}

class _CompletionPlayer extends AudioPlayer {
  Duration offset = Duration.zero;
  ProcessingState state = ProcessingState.ready;
  @override
  ProcessingState get processingState => state;
  @override
  Duration get position => offset;
  final states = StreamController<ProcessingState>.broadcast();
  @override
  Stream<ProcessingState> get processingStateStream => states.stream;
}

class _Handler extends MusicAudioHandler {
  @override
  // ignore: overridden_fields
  final _CompletionPlayer audioPlayer = _CompletionPlayer();
  @override
  Future<void> pause() async {}
  @override
  Future<void> seekFromController(Duration position) async {
    audioPlayer.offset = position;
    audioPlayer.state = ProcessingState.ready;
    audioPlayer.states.add(ProcessingState.ready);
  }

  @override
  Future<void> play() async {}
  @override
  Future<void> loadSong({
    required Song song,
    required String url,
    required List<Song> queueSongs,
    required int queueIndex,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlayerController player;
  late _Handler handler;
  late _Service service;
  late AudiobookPlaybackSession session;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient();
    addTearDown(client.close);
    handler = _Handler();
    service = _Service();
    player = PlayerController(_Api(client, service), handler);
    await player.settingsRestored;
    session = AudiobookPlaybackSession(
      service,
      const Audiobook(id: 'book', title: '小说'),
    );
    await session.loadMore();
  });
  tearDown(() => player.dispose());
  test(
    'restart restores the chapter offset and its next-page continuation',
    () async {
      await player.playAudiobookChapter(session.songs.last, session);
      player.position = const Duration(minutes: 7, seconds: 12);
      await player.pause();
      player.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final client = ApiClient();
      addTearDown(client.close);
      handler = _Handler();
      player = PlayerController(_Api(client, service), handler);
      await player.settingsRestored;
      await player.restoreQueueState();
      expect(player.currentSong?.hash, '30');
      expect(player.position, const Duration(minutes: 7, seconds: 12));
      expect(player.audiobookSession?.book.id, 'book');
      await player.prepareRestoredSong();
      expect(
        handler.audioPlayer.position,
        const Duration(minutes: 7, seconds: 12),
      );
      await player.next();
      expect(player.currentSong?.hash, '31');
      expect(service.pages, [1, 2]);
    },
  );

  test(
    'a corrupt optional session preserves the saved chapter and offset',
    () async {
      await player.playAudiobookChapter(session.songs.last, session);
      player.position = const Duration(seconds: 42);
      player.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final prefs = await SharedPreferences.getInstance();
      final snapshot =
          jsonDecode(prefs.getString('playback.snapshot.v1')!)
              as Map<String, dynamic>;
      snapshot['audiobookSession'] = {'page': -1};
      await prefs.setString('playback.snapshot.v1', jsonEncode(snapshot));
      final client = ApiClient();
      addTearDown(client.close);
      handler = _Handler();
      player = PlayerController(_Api(client, service), handler);
      await player.settingsRestored;
      await player.restoreQueueState();
      expect(player.currentSong?.hash, '30');
      expect(player.position, const Duration(seconds: 42));
      expect(player.audiobookSession, isNull);
    },
  );

  test(
    'explicit queue clears continuation even when it matches the previous queue',
    () async {
      await player.playAudiobookChapter(session.songs.first, session);
      expect(player.audiobookSession, same(session));
      await player.playAudiobookChapter(
        session.songs.first,
        session,
        orderedSongs: List<Song>.of(session.songs),
      );
      expect(player.audiobookSession, isNull);
      expect(player.queue.map((s) => s.hash), session.songs.map((s) => s.hash));
    },
  );

  test(
    'a music single-loop preference does not repeat audiobook chapters',
    () async {
      player.playbackMode = PlaybackMode.singleLoop;
      await player.playAudiobookChapter(session.songs.last, session);
      handler.audioPlayer.states.add(ProcessingState.completed);
      for (var i = 0; i < 20 && player.currentSong?.hash != '31'; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(player.currentSong?.hash, '31');
    },
  );

  test(
    'completion automatically loads chapter 31 after the page is closed',
    () async {
      await player.playAudiobookChapter(session.songs.last, session);
      handler.audioPlayer.states.add(ProcessingState.completed);
      for (var i = 0; i < 20 && player.currentSong?.hash != '31'; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(player.currentSong?.hash, '31');
      expect(service.pages, [1, 2]);
    },
  );

  test(
    'a replay after cancelling chapter continuation can complete again',
    () async {
      await player.playAudiobookChapter(session.songs.last, session);
      service.pending = Completer<void>();
      handler.audioPlayer.state = ProcessingState.completed;
      handler.audioPlayer.states.add(ProcessingState.completed);
      for (var i = 0; i < 20 && !service.pages.contains(2); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(service.pages, [1, 2]);
      await player.pause();
      service.pending!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(player.currentSong?.hash, '30');
      await player.togglePlay();
      expect(handler.audioPlayer.position, Duration.zero);
      handler.audioPlayer.states.add(ProcessingState.completed);
      for (var i = 0; i < 20 && player.currentSong?.hash != '31'; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(player.currentSong?.hash, '31');
      expect(service.pages, [1, 2]);
    },
  );

  test('manual and automatic loads share the same next page request', () async {
    await player.playAudiobookChapter(session.songs.last, session);
    service.pending = Completer<void>();
    final manual = session.loadMore();
    final automatic = player.next();
    service.pending!.complete();
    await Future.wait([manual, automatic]);
    expect(service.pages, [1, 2]);
    expect(player.currentSong?.hash, '31');
  });

  test('chapter 30 continues to 31 without loading more manually', () async {
    await player.playAudiobookChapter(session.songs.last, session);
    await player.next();
    expect(player.currentSong?.hash, '31');
    expect(service.pages, [1, 2]);
    expect(player.queue, hasLength(32));
  });
  test('chapter loading failure stays at 30 and can retry', () async {
    await player.playAudiobookChapter(session.songs.last, session);
    service.fail = true;
    await player.next();
    expect(player.currentSong?.hash, '30');
    expect(player.errorMessage, contains('章节加载失败'));
    service.fail = false;
    await player.next();
    expect(player.currentSong?.hash, '31');
  });
  test('last chapter does not wrap to chapter one', () async {
    await session.loadMore();
    await player.playAudiobookChapter(session.songs.last, session);
    await player.next();
    expect(player.currentSong?.hash, '32');
  });
  test(
    'late chapter response does not replace a newly selected song',
    () async {
      await player.playAudiobookChapter(session.songs.last, session);
      service.pending = Completer<void>();
      final loading = player.next();
      await player.playSong(
        const Song(id: 'music', hash: 'music', title: '音乐', artist: '歌手'),
        queue: const [],
      );
      service.pending!.complete();
      await loading;
      expect(player.currentSong?.hash, 'music');
    },
  );
}
