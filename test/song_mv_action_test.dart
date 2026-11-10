import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/mv_service.dart';
import 'package:kgka_music_hl/ui/widgets/song_action_sheets.dart';

class _Mv extends MvService {
  _Mv() : super(ApiClient());
  final result = Completer<MusicVideo?>();
  @override
  Future<MusicVideo?> forSong(Song song) => result.future;
}

class _Api implements MusicApi {
  _Api(this.mv);
  @override
  final MvService mv;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  _Player(this.api);
  @override
  final MusicApi api;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final hasMv in [true, false]) {
    testWidgets('song menu only offers confirmed MV: $hasMv', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      final mv = _Mv();
      final player = _Player(_Api(mv));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSongActionSheet(
                  context: context,
                  song: const Song(
                    id: 'one',
                    hash: 'one',
                    title: '晴天',
                    artist: '周杰伦',
                  ),
                  player: player,
                  actions: [
                    SongSheetAction(
                      icon: Icons.play_arrow,
                      title: '播放',
                      onTap: () {},
                    ),
                  ],
                ),
                child: const Text('更多'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('更多'));
      await tester.pumpAndSettle();
      expect(find.text('播放'), findsOneWidget);
      expect(find.text('播放 MV'), findsNothing);
      mv.result.complete(
        hasMv
            ? const MusicVideo(
                id: 'mv',
                hash: 'hash',
                title: '晴天',
                artist: '周杰伦',
              )
            : null,
      );
      await tester.pumpAndSettle();
      expect(find.text('播放 MV'), hasMv ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
      theme.dispose();
    });
  }
  testWidgets('MV lookup failure leaves other actions usable', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    final mv = _Mv();
    final player = _Player(_Api(mv));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSongActionSheet(
                context: context,
                song: const Song(
                  id: 'song',
                  hash: 'hash',
                  title: '歌曲',
                  artist: '歌手',
                ),
                player: player,
                actions: [
                  SongSheetAction(
                    icon: Icons.play_arrow,
                    title: '播放',
                    onTap: () {},
                  ),
                ],
              ),
              child: const Text('更多'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('更多'));
    // Fail before the modal's first frame, as real fast network failures can.
    mv.result.completeError(StateError('unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('播放 MV'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    theme.dispose();
  });
}
