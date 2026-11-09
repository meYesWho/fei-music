import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/local_music_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/local_songs_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  testWidgets(
    'iOS local music offers Files import instead of Android permissions',
    (tester) async {
      final local = LocalMusicController();
      final apiClient = ApiClient();
      final player = PlayerController(MusicApi(apiClient), MusicAudioHandler());
      addTearDown(local.dispose);
      addTearDown(player.dispose);
      addTearDown(apiClient.close);
      await player.settingsRestored;
      await tester.pumpWidget(
        MaterialApp(
          home: LocalSongsPage(player: player, localMusic: local),
        ),
      );
      await tester.pump();
      expect(find.text('导入音频'), findsOneWidget);
      expect(find.text('授予权限'), findsNothing);
      expect(find.text('仅支持 Android 设备'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
