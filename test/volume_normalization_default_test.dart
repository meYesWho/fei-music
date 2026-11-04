import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const audioEffectsChannel = MethodChannel('kgka_music_hl/audio_effects');

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioEffectsChannel, (call) async {
          if (call.method == 'isVolumeNormalizationSupported') return true;
          if (call.method == 'getEqualizerConfig') return null;
          return true;
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioEffectsChannel, null);
  });

  Future<PlayerController> createController(WidgetTester tester) async {
    final controller = PlayerController(
      MusicApi(
        ApiClient(client: MockClient((_) async => http.Response('{}', 200))),
      ),
      MusicAudioHandler(),
    );
    await controller.settingsRestored;
    await tester.pump();
    return controller;
  }

  testWidgets('volume normalization defaults off on a fresh install', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final controller = await createController(tester);
    expect(controller.volumeNormalizationEnabled, isFalse);
    controller.dispose();
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('saved volume normalization preference remains unchanged', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'settings.volume_normalization_enabled': true,
    });
    final controller = await createController(tester);
    expect(controller.volumeNormalizationEnabled, isTrue);
    controller.dispose();
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });
}
