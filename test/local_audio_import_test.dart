import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/local_audio_import_service.dart';

final class _PickedFile extends PlatformFile {
  _PickedFile({required this.name, required String path, int? size}) : uri = Uri.file(path);
  @override
  final String name;
  @override
  final Uri uri;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late Directory library;
  late List<PlatformFile>? selection;
  late LocalAudioImportService service;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('local_import_');
    library = Directory('${temp.path}/documents');
    selection = null;
    service = LocalAudioImportService(
      directoryProvider: () async => library,
      pickFiles: () async => selection,
    );
  });
  tearDown(() => temp.delete(recursive: true));

  Future<PlatformFile> source(String name, List<int> bytes) async {
    final file = await File('${temp.path}/$name').writeAsBytes(bytes);
    return _PickedFile(name: name, size: bytes.length, path: file.path);
  }

  test('cancel does not create a library or fail', () async {
    final result = await service.importAudio();
    expect(result.cancelled, isTrue);
    expect(await library.exists(), isFalse);
  });

  test(
    'audio is copied durably, classified local and restored after source deletion',
    () async {
      selection = [
        await source('Artist - Track.mp3', [1, 2, 3]),
      ];
      final result = await service.importAudio();
      expect(result.imported, 1);
      final song = (await service.loadSongs()).single;
      expect(song.title, 'Track');
      expect(song.artist, 'Artist');
      expect(song.source, SongSource.local);
      expect(song.id, startsWith(library.path));
      await File(selection!.single.path!).delete();
      expect(await File(song.id).readAsBytes(), [1, 2, 3]);
      final restored = await LocalAudioImportService(
        directoryProvider: () async => library,
      ).loadSongs();
      expect(restored.single.id, song.id);
      expect(restored.single.source, SongSource.local);
    },
  );

  test(
    'same content is skipped, same name with different content is retained',
    () async {
      selection = [
        await source('Track.mp3', [1, 2, 3]),
      ];
      await service.importAudio();
      selection = [
        await source('Renamed.mp3', [1, 2, 3]),
      ];
      expect((await service.importAudio()).duplicates, 1);
      selection = [
        await source('Track.mp3', [4, 5, 6]),
      ];
      expect((await service.importAudio()).imported, 1);
      expect(await service.loadSongs(), hasLength(2));
    },
  );

  test(
    'one unreadable, empty or unsupported file does not lose valid imports',
    () async {
      selection = [
        _PickedFile(name: 'gone.mp3', size: 12, path: '${temp.path}/gone.mp3'),
        await source('empty.mp3', []),
        await source('bad.txt', [4]),
        await source('Good.m4a', [1, 2, 3]),
      ];
      final result = await service.importAudio();
      expect(result.failed, 3);
      expect(result.imported, 1);
      expect((await service.loadSongs()).single.title, 'Good');
    },
  );

  test(
    'relative index paths survive an iOS container directory change',
    () async {
      selection = [
        await source('Track.mp3', [1]),
      ];
      await service.importAudio();
      final relocated = await library.rename('${temp.path}/new-documents');
      final restored = await LocalAudioImportService(
        directoryProvider: () async => relocated,
      ).loadSongs();
      expect(restored.single.id, startsWith(relocated.path));
      expect(await File(restored.single.id).exists(), isTrue);
    },
  );

  test('real embedded tags are retained for imported music', () async {
    final file = File('test/fixtures/lyrics.flac');
    selection = [
      _PickedFile(
        name: 'Wrong name.flac',
        path: file.absolute.path,
        size: await file.length(),
      ),
    ];
    await service.importAudio();
    final song = (await service.loadSongs()).single;
    expect(song.duration, isNotNull);
    expect(song.source, SongSource.local);
  });
}
