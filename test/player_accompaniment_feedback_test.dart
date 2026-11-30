import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/services/playback_failure.dart';
import 'package:kgka_music_hl/ui/pages/player_page.dart';
import 'package:kgka_music_hl/ui/widgets/toast.dart';

class _Api extends MusicApi {
  _Api(super.client);
  final result = Completer<String?>();
  @override
  Future<String?> accompanimentUrl(Song song, {String? fileName}) =>
      result.future;
}

class _SuccessfulPlayer extends PlayerController {
  _SuccessfulPlayer(super.api, super.handler);

  @override
  Future<bool> toggleAccompaniment() async {
    isAccompaniment = !isAccompaniment;
    notifyListeners();
    return true;
  }
}

void main() {
  testWidgets('K song reports both successful enabling and disabling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    final client = ApiClient();
    final api = _Api(client);
    final player = _SuccessfulPlayer(api, MusicAudioHandler());
    await player.settingsRestored;
    final auth = AuthController(api, CacheService());
    player.restoreFromServerQueue(const [
      Song(id: 'one', hash: 'one', title: 'Song', artist: 'Singer'),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: Toast.navigatorKey,
        home: PlayerPage(player: player, auth: auth),
      ),
    );
    await tester.pumpAndSettle();
    final loopButton = find.byTooltip('歌单循环，点击切换').hitTestable();
    final queueButton = find.byTooltip('播放列表').hitTestable();
    final loop = tester.getRect(loopButton);
    final queue = tester.getRect(queueButton);
    expect(loop.left, greaterThanOrEqualTo(20));
    expect(390 - queue.right, closeTo(loop.left, .5));
    expect(loop.width, greaterThanOrEqualTo(44));
    expect(queue.width, greaterThanOrEqualTo(44));
    await tester.tap(find.byTooltip('播放伴奏'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('已开启K歌'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切回原唱'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('已关闭K歌'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    auth.dispose();
    theme.dispose();
    client.close();
  });

  for (final changeSong in [false, true]) {
    testWidgets(
      'accompaniment failure feedback respects song identity: $changeSong',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final theme = ThemeController();
        final client = ApiClient();
        final api = _Api(client);
        final player = PlayerController(api, MusicAudioHandler());
        await player.settingsRestored;
        final auth = AuthController(api, CacheService());
        player.restoreFromServerQueue(const [
          Song(id: 'one', hash: 'one', title: 'Song', artist: 'Singer'),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: Toast.navigatorKey,
            home: PlayerPage(player: player, auth: auth),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('播放伴奏'));
        await tester.pump();
        if (changeSong) {
          player.currentSong = const Song(
            id: 'two',
            hash: 'two',
            title: 'Next',
            artist: 'Singer',
          );
          player.notifyListeners();
        }
        api.result.completeError(const PlaybackFailure('伴奏服务暂时不可用，请稍后重试'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('当前歌曲暂无可用伴奏'), findsNothing);
        expect(
          find.text('伴奏服务暂时不可用，请稍后重试'),
          changeSong ? findsNothing : findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        player.dispose();
        auth.dispose();
        theme.dispose();
        client.close();
      },
    );
  }
}
