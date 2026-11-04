import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/player_page.dart';
import 'package:kgka_music_hl/ui/widgets/freeform_lyric_stage.dart';

void main() {
  for (final size in [const Size(400, 800), const Size(900, 420)]) {
    testWidgets(
      'stage atmosphere covers full player at $size including safe areas',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = FakeViewPadding(top: 28, bottom: 20);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({
          'settings.draw_light_lyrics_enabled': true,
        });
        final theme = ThemeController();
        final client = ApiClient(
          client: MockClient((_) async => http.Response('{}', 200)),
        );
        final player = PlayerController(MusicApi(client), MusicAudioHandler());
        await player.settingsRestored;
        final auth = AuthController(player.api, CacheService());
        player.restoreFromServerQueue(const [
          Song(id: 'stage', hash: 'stage', title: 'Stage', artist: 'Artist'),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            home: PlayerPage(player: player, auth: auth),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        final atmosphere = find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter is FreeformLyricAtmospherePainter,
        );
        expect(atmosphere, findsOneWidget);
        expect(tester.getRect(atmosphere), Offset.zero & size);
        final firstPhase =
            (tester.widget<CustomPaint>(atmosphere).painter!
                    as FreeformLyricAtmospherePainter)
                .phase;
        await tester.pump(const Duration(seconds: 1));
        expect(
          (tester.widget<CustomPaint>(atmosphere).painter!
                  as FreeformLyricAtmospherePainter)
              .phase,
          firstPhase,
          reason: 'Paused playback should freeze the atmosphere',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        player.dispose();
        auth.dispose();
        theme.dispose();
        client.close();
        await tester.pump();
      },
    );
  }
}
