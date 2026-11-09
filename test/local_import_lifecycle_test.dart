import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/local_music_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/local_audio_import_service.dart';

class _ControlledImporter extends LocalAudioImportService {
  final loadGate = Completer<List<Song>>();
  int pickCount = 0;
  int loadCount = 0;

  @override
  Future<List<Song>> loadSongs() {
    loadCount++;
    return loadGate.future;
  }

  @override
  Future<AudioImportResult> importAudio() async {
    pickCount++;
    return const AudioImportResult(cancelled: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test(
    'dispose during startup avoids starting library or permission work',
    () async {
      final importer = _ControlledImporter();
      final controller = LocalMusicController(importer: importer);
      controller.dispose();
      importer.loadGate.complete([]);
      await controller.ready;
      expect(importer.loadCount, 0);
    },
  );

  test(
    'an import waiting for startup never opens a picker after disposal',
    () async {
      final importer = _ControlledImporter();
      final controller = LocalMusicController(importer: importer);
      final importing = controller.importAudioFiles();
      controller.dispose();
      importer.loadGate.complete([]);
      expect((await importing).cancelled, isTrue);
      expect(importer.pickCount, 0);
    },
  );
}
