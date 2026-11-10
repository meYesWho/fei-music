import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/models/music_rank.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/ui/pages/ranking_page.dart';

class _Api implements MusicApi {
  int completeRequests = 0;
  @override
  Future<SongPage> rankSongPage(
    String id, {
    int page = 1,
    int pageSize = 50,
  }) async => SongPage(
    songs: [Song(id: 'one', hash: 'one', title: '第一首', artist: '歌手')],
    rawItemCount: 50,
    totalCount: 100,
  );
  @override
  Future<List<Song>> rankSongs(String id) async {
    completeRequests++;
    return [Song(id: 'one', hash: 'one', title: '第一首', artist: '歌手')];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends ChangeNotifier implements AuthController {
  @override
  bool isLiked(Song song) => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  Song? played;
  @override
  bool get isPlaying => false;
  @override
  Song? get currentSong => null;
  @override
  Future<void> playSong(
    Song song, {
    List<Song>? queue,
    bool preservePersonalFmSession = false,
  }) async {
    played = song;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('tapping a rank song plays without waiting for all pages', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    final api = _Api();
    final player = _Player();
    final auth = _Auth();
    await tester.pumpWidget(
      MaterialApp(
        home: RankingDetailPage(
          api: api,
          auth: auth,
          player: player,
          rank: const MusicRank(id: 'rank', name: '测试榜单'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('第一首'));
    await tester.pump();
    expect(player.played?.hash, 'one');
    expect(api.completeRequests, 0);
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    auth.dispose();
    theme.dispose();
  });
}
