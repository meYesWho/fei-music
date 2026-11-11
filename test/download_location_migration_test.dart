import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/config/app_config.dart';
import 'package:kgka_music_hl/services/download_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 下载位置改造相关测试：目录迁移与位置配置持久化。
///
/// 迁移会真实搬动用户已下载的文件，必须有回归保护。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late DownloadService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('download-location-test');
    service = DownloadService();
  });

  tearDown(() async {
    service.dispose();
    if (root.existsSync()) await root.delete(recursive: true);
  });

  group('migrateFiles', () {
    test('moves completed audio and reports new paths', () async {
      final from = Directory('${root.path}/old');
      final to = Directory('${root.path}/new');
      await from.create(recursive: true);
      final mp3 = File('${from.path}/Artist-Track.mp3');
      final flac = File('${from.path}/Artist-Other.flac');
      await mp3.writeAsString('mp3-bytes');
      await flac.writeAsString('flac-bytes');

      final moved = await service.migrateFiles(from, to);

      expect(moved.length, 2);
      expect(moved[mp3.path], '${to.path}/Artist-Track.mp3');
      expect(moved[flac.path], '${to.path}/Artist-Other.flac');
      expect(await File('${to.path}/Artist-Track.mp3').readAsString(),
          'mp3-bytes');
      expect(await File('${to.path}/Artist-Other.flac').readAsString(),
          'flac-bytes');
      // 源文件已搬走，空目录被清理
      expect(mp3.existsSync(), isFalse);
      expect(from.existsSync(), isFalse);
    });

    test('skips unfinished partial files', () async {
      final from = Directory('${root.path}/old');
      final to = Directory('${root.path}/new');
      await from.create(recursive: true);
      await File('${from.path}/done.mp3').writeAsString('done');
      final part = File('${from.path}/half.mp3.part');
      final staged = File('${from.path}/half.mp3.response');
      await part.writeAsString('half');
      await staged.writeAsString('staged');

      await service.migrateFiles(from, to);

      expect(File('${to.path}/done.mp3').existsSync(), isTrue);
      expect(part.existsSync(), isTrue, reason: '未完成分片应留在原处');
      expect(staged.existsSync(), isTrue);
    });

    test('keeps one copy when target already has identical size', () async {
      final from = Directory('${root.path}/old');
      final to = Directory('${root.path}/new');
      await from.create(recursive: true);
      await to.create(recursive: true);
      final source = File('${from.path}/same.mp3');
      await source.writeAsString('12345');
      final existing = File('${to.path}/same.mp3');
      await existing.writeAsString('abcde');

      final moved = await service.migrateFiles(from, to);

      expect(moved[source.path], existing.path);
      expect(source.existsSync(), isFalse);
      expect(await existing.readAsString(), 'abcde');
    });

    test('is a no-op when source and target are the same directory', () async {
      final dir = Directory('${root.path}/same');
      await dir.create(recursive: true);
      await File('${dir.path}/a.mp3').writeAsString('a');

      final moved = await service.migrateFiles(dir, dir);

      expect(moved, isEmpty);
      expect(File('${dir.path}/a.mp3').existsSync(), isTrue);
    });

    test('returns empty when source does not exist', () async {
      final moved = await service.migrateFiles(
        Directory('${root.path}/missing'),
        Directory('${root.path}/new'),
      );
      expect(moved, isEmpty);
    });
  });

  group('download location settings', () {
    test('persists the selected location and custom path', () async {
      SharedPreferences.setMockInitialValues({});
      await AppConfig.saveDownloadLocation(
        DownloadLocation.custom,
        customPath: '/storage/emulated/0/MyMusic',
      );
      await AppConfig.loadDownloadLocation();

      expect(AppConfig.downloadLocation, DownloadLocation.custom);
      expect(AppConfig.customDownloadPath, '/storage/emulated/0/MyMusic');
    });

    test('custom without a path falls back to the music directory', () async {
      SharedPreferences.setMockInitialValues({});
      await AppConfig.saveDownloadLocation(DownloadLocation.custom);
      await AppConfig.loadDownloadLocation();

      expect(AppConfig.downloadLocation, DownloadLocation.music);
    });

    test('legacy unknown values default to music', () async {
      SharedPreferences.setMockInitialValues({
        'settings.download_location': 'something-else',
      });
      await AppConfig.loadDownloadLocation();

      expect(AppConfig.downloadLocation, DownloadLocation.music);
    });

    test('defaults to the public music directory on first launch', () async {
      SharedPreferences.setMockInitialValues({});
      await AppConfig.loadDownloadLocation();

      expect(AppConfig.downloadLocation, DownloadLocation.music);
      expect(AppConfig.customDownloadPath, isNull);
    });
  });
}
