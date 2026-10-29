import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';

void main() {
  testWidgets(
    'desktop lyrics sends timing anchors rather than one platform call per app frame',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      SharedPreferences.setMockInitialValues({});
      final calls = <MethodCall>[];
      const channel = MethodChannel('kgka_music_hl/desktop_lyrics');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return call.method == 'show' ? true : null;
      });
      final client = ApiClient(
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      final controller = PlayerController(
        MusicApi(client),
        MusicAudioHandler(),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      controller.restoreFromServerQueue(const [
        Song(id: 'test', hash: 'test', title: 'test', artist: 'test'),
      ]);
      controller.lyrics = const [
        LyricLine(
          time: Duration.zero,
          text: 'test',
          duration: Duration(seconds: 10),
        ),
      ];
      controller.desktopLyricsEnabled = true;
      controller.setAppForeground(false);
      await tester.pump();
      final sentInitialAnchor = calls.any(
        (call) => call.method == 'updateKaraokeProgress',
      );
      controller.isPlaying = true;
      calls.clear();
      for (var i = 0; i < 8; i++) {
        tester.binding.scheduleFrame();
        await tester.pump(const Duration(milliseconds: 1));
      }
      final progressCalls = calls
          .where((call) => call.method == 'updateKaraokeProgress')
          .toList();
      controller.dispose();
      client.close();
      await tester.pump();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
      debugDefaultTargetPlatformOverride = null;
      expect(sentInitialAnchor, isTrue);
      expect(
        progressCalls,
        isEmpty,
        reason:
            'Android Choreographer already interpolates between position anchors',
      );
    },
  );
}
