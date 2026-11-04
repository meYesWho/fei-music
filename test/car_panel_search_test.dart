import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/search_page.dart';
import 'package:kgka_music_hl/ui/widgets/car_left_player_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('car sidebar search opens the shared search page above lyrics', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    await theme.load();
    final client = ApiClient(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    final player = PlayerController(MusicApi(client), MusicAudioHandler());
    await player.settingsRestored;
    final auth = AuthController(player.api, CacheService());
    player.restoreFromServerQueue(const [
      Song(id: 'sidebar', hash: 'sidebar', title: 'Sidebar Song', artist: 'Artist'),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CarLeftPlayerPanel(
            player: player,
            auth: auth,
            onOpenPlayer: () {},
            width: 380,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final favorite = find.byKey(const ValueKey('car-player-favorite'));
    final search = find.byKey(const ValueKey('car-player-search'));
    expect(search, findsOneWidget);
    expect(tester.getRect(favorite).right, lessThanOrEqualTo(tester.getRect(search).left));
    expect(tester.getRect(search).bottom, lessThan(tester.getRect(find.byKey(const ValueKey('car-player-lyrics'))).bottom));
    await tester.tap(search);
    await tester.pumpAndSettle();
    final searchPage = tester.widget<SearchPage>(find.byType(SearchPage));
    expect(searchPage.player, same(player));
    expect(searchPage.auth, same(auth));
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    auth.dispose();
    theme.dispose();
    client.close();
  });
}
