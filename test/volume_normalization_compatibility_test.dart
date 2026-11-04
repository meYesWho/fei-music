import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';
import 'package:kgka_music_hl/ui/pages/playback_settings_page.dart';
import 'package:kgka_music_hl/ui/widgets/audio_effects_sheet.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SessionAudioPlayer extends AudioPlayer {
  @override
  int? get androidAudioSessionId => 42;

  @override
  Stream<int?> get androidAudioSessionIdStream => Stream.value(42);
}

class _SessionAudioHandler extends MusicAudioHandler {
  final _sessionAudioPlayer = _SessionAudioPlayer();

  @override
  AudioPlayer get audioPlayer => _sessionAudioPlayer;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('kgka_music_hl/audio_effects');
  const settingKey = 'settings.volume_normalization_enabled';
  late List<MethodCall> calls;
  var supported = false;
  var applySucceeds = true;

  setUp(() {
    calls = [];
    supported = false;
    applySucceeds = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({settingKey: true});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'isVolumeNormalizationSupported') {
            return supported;
          }
          if (call.method == 'getEqualizerConfig') return null;
          if (call.method == 'configureVolumeNormalization' &&
              (call.arguments as Map)['enabled'] == true) {
            return applySucceeds;
          }
          return true;
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<PlayerController> createController(
    WidgetTester tester, {
    bool hasSession = false,
  }) async {
    final controller = PlayerController(
      MusicApi(ApiClient()),
      hasSession ? _SessionAudioHandler() : MusicAudioHandler(),
    );
    await controller.settingsRestored;
    await tester.pump();
    return controller;
  }

  testWidgets('incompatible device clears a previously enabled effect', (
    tester,
  ) async {
    final controller = await createController(tester);
    expect(controller.volumeNormalizationEnabled, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(settingKey), isFalse);
    expect(
      calls
          .where((call) => call.method == 'configureVolumeNormalization')
          .any((call) => (call.arguments as Map)['enabled'] == true),
      isFalse,
    );
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
    await tester.pump();
  });

  testWidgets('incompatible device cannot re-enable normalization', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({settingKey: false});
    final controller = await createController(tester);
    await controller.setVolumeNormalizationEnabled(true);
    expect(controller.volumeNormalizationEnabled, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(settingKey), isFalse);
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
    await tester.pump();
  });

  testWidgets('compatible device preserves and can change the setting', (
    tester,
  ) async {
    supported = true;
    final controller = await createController(tester);
    expect(controller.volumeNormalizationEnabled, isTrue);
    await controller.setVolumeNormalizationEnabled(false);
    await controller.setVolumeNormalizationEnabled(true);
    expect(controller.volumeNormalizationEnabled, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(settingKey), isTrue);
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
    await tester.pump();
  });

  testWidgets('effect initialization failure disables and saves the setting', (
    tester,
  ) async {
    supported = true;
    applySucceeds = false;
    final controller = await createController(tester, hasSession: true);
    expect(controller.volumeNormalizationEnabled, isFalse);
    expect(controller.isVolumeNormalizationSupported, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(settingKey), isFalse);
    expect(
      calls
          .where((call) => call.method == 'configureVolumeNormalization')
          .map((call) => (call.arguments as Map)['enabled']),
      containsAllInOrder([true, false]),
    );
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
    await tester.pump();
  });

  testWidgets('waiting for a session does not disable a compatible setting', (
    tester,
  ) async {
    supported = true;
    final controller = await createController(tester);
    expect(controller.volumeNormalizationEnabled, isTrue);
    expect(controller.isVolumeNormalizationSupported, isTrue);
    expect(
      calls
          .where((call) => call.method == 'configureVolumeNormalization')
          .any((call) => (call.arguments as Map)['enabled'] == true),
      isFalse,
    );
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
    await tester.pump();
  });

  testWidgets(
    'playback settings explain and disable unsupported normalization',
    (tester) async {
      final controller = await createController(tester);
      await tester.pumpWidget(
        MaterialApp(home: PlaybackSettingsPage(player: controller)),
      );
      final tile = find
          .ancestor(of: find.text('音量均衡'), matching: find.byType(Row))
          .first;
      final control = tester.widget<Switch>(
        find.descendant(of: tile, matching: find.byType(Switch)),
      );
      expect(control.value, isFalse);
      expect(control.onChanged, isNull);
      expect(find.text('当前设备暂不支持，为避免杂音已停用'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      debugDefaultTargetPlatformOverride = null;
      await tester.pump();
    },
  );

  testWidgets('audio effects page also disables unsupported normalization', (
    tester,
  ) async {
    final controller = await createController(tester);
    await tester.pumpWidget(
      MaterialApp(home: AudioEffectsPage(player: controller)),
    );
    await tester.tap(find.text('增强'));
    await tester.pump();
    final tile = find.ancestor(
      of: find.text('音量均衡'),
      matching: find.byType(SwitchListTile),
    );
    final control = tester.widget<SwitchListTile>(tile);
    expect(control.value, isFalse);
    expect(control.onChanged, isNull);
    expect(find.text('当前设备暂不支持，为避免杂音已停用'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
    await tester.pump();
  });
}
