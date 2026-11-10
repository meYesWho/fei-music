import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/download_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/download_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _song = Song(id: '1', hash: 'hash1', title: 'Track', artist: 'Artist');
const _otherSong = Song(
  id: '2',
  hash: 'hash2',
  title: 'Track',
  artist: 'Artist',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late DownloadService service;
  late DownloadController controller;
  late String legacyPath;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('download-index-test');
    legacyPath = '${directory.path}/Artist-Track.mp3';
    await File(legacyPath).writeAsString('legacy audio');
    service = DownloadService();
    controller = DownloadController(service, MusicApi(ApiClient()));
  });
  tearDown(() async {
    controller.dispose();
    service.dispose();
    await directory.delete(recursive: true);
  });

  Map<String, dynamic> entry(Song song, AudioQuality quality) => {
    'song': song.toCache(),
    'quality': quality.apiValue,
    'cacheKey': service.cacheKeyFor(song, quality),
    'filePath': legacyPath,
    'cachedAt': '2026-11-10T00:00:00Z',
  };

  test('unique legacy download and cache paths remain usable', () async {
    final cachePath = '${directory.path}/legacy-cache.mp3';
    await File(cachePath).writeAsString('cached');
    SharedPreferences.setMockInitialValues({
      'ka_music_downloads_index': jsonEncode([
        entry(_song, AudioQuality.standard),
      ]),
      'ka_music_play_cache_index': jsonEncode([
        {...entry(_otherSong, AudioQuality.high), 'filePath': cachePath},
      ]),
    });
    await controller.initialize();
    expect(controller.localPathFor(_song, AudioQuality.standard), legacyPath);
    expect(controller.localPathFor(_otherSong, AudioQuality.high), cachePath);
  });

  test(
    'legacy shared-quality cache paths are not trusted or deleted',
    () async {
      SharedPreferences.setMockInitialValues({
        'ka_music_play_cache_index': jsonEncode([
          entry(_song, AudioQuality.standard),
          entry(_song, AudioQuality.high),
        ]),
      });
      await controller.initialize();
      expect(controller.localPathFor(_song, AudioQuality.standard), isNull);
      expect(controller.localPathFor(_song, AudioQuality.high), isNull);
      expect(await File(legacyPath).readAsString(), 'legacy audio');
    },
  );

  test(
    'legacy same-name downloads are not attributed to either track',
    () async {
      SharedPreferences.setMockInitialValues({
        'ka_music_downloads_index': jsonEncode([
          entry(_song, AudioQuality.standard),
          entry(_otherSong, AudioQuality.standard),
        ]),
      });
      await controller.initialize();
      expect(controller.isDownloaded(_song), isFalse);
      expect(controller.isDownloaded(_otherSong), isFalse);
      expect(File(legacyPath).existsSync(), isTrue);
    },
  );
}
