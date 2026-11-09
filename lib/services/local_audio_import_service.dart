import 'dart:convert';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/music_models.dart';

class AudioImportResult {
  const AudioImportResult({
    this.imported = 0,
    this.duplicates = 0,
    this.failed = 0,
    this.cancelled = false,
  });

  final int imported;
  final int duplicates;
  final int failed;
  final bool cancelled;
}

/// Files/iCloud selections are temporary. Keep an owned copy and relative index
/// so neither picker cleanup nor an iOS sandbox path change loses the library.
class LocalAudioImportService {
  LocalAudioImportService({
    Future<Directory> Function()? directoryProvider,
    Future<List<PlatformFile>?> Function()? pickFiles,
  }) : _directoryProvider = directoryProvider ?? _defaultDirectory,
       _pickFiles = pickFiles ?? _defaultPicker;

  static const extensions = [
    'mp3',
    'm4a',
    'aac',
    'flac',
    'wav',
    'aif',
    'aiff',
    'caf',
  ];
  final Future<Directory> Function() _directoryProvider;
  final Future<List<PlatformFile>?> Function() _pickFiles;

  static Future<Directory> _defaultDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory('${documents.path}/ImportedMusic');
  }

  static Future<List<PlatformFile>?> _defaultPicker() async {
    return FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
  }

  Future<List<Map<String, dynamic>>> _readEntries(Directory directory) async {
    final index = File('${directory.path}/library.json');
    if (!await index.exists()) return [];
    final decoded = jsonDecode(await index.readAsString());
    if (decoded is! List) throw const FormatException('Invalid music library');
    return decoded.whereType<Map<String, dynamic>>().toList();
  }

  Future<void> _saveEntries(
    Directory directory,
    List<Map<String, dynamic>> entries,
  ) async {
    final temporary = File('${directory.path}/library.json.tmp');
    await temporary.writeAsString(jsonEncode(entries), flush: true);
    await temporary.rename('${directory.path}/library.json');
  }

  static bool _safeName(String name) =>
      name.isNotEmpty &&
      !name.contains('/') &&
      !name.contains('\\') &&
      name != '..';

  Future<List<Song>> loadSongs() async {
    final directory = await _directoryProvider();
    final entries = await _readEntries(directory);
    final songs = <Song>[];
    for (final entry in entries) {
      final fileName = asString(entry['fileName']) ?? '';
      if (!_safeName(fileName)) continue;
      final path = '${directory.path}/$fileName';
      if (!await File(path).exists()) continue;
      songs.add(
        Song(
          id: path,
          hash: path,
          title: asString(entry['title']) ?? '未知歌曲',
          artist: asString(entry['artist']) ?? '未知艺人',
          albumName: asString(entry['albumName']),
          duration: durationFromMilliseconds(entry['durationMs']),
          source: SongSource.local,
        ),
      );
    }
    return songs;
  }

  Future<AudioImportResult> importAudio() async {
    final selected = await _pickFiles();
    if (selected == null || selected.isEmpty) {
      return const AudioImportResult(cancelled: true);
    }
    final directory = await _directoryProvider();
    await directory.create(recursive: true);
    final entries = await _readEntries(directory);
    var imported = 0;
    var duplicates = 0;
    var failed = 0;
    for (final picked in selected) {
      File? pending;
      File? copied;
      Map<String, dynamic>? entry;
      try {
        final extension = picked.name.split('.').last.toLowerCase();
        if (!extensions.contains(extension) || picked.path == null) {
          throw const FormatException('Unsupported audio file');
        }
        final source = File(picked.path!);
        if (await source.length() == 0) {
          throw const FormatException('Empty audio file');
        }
        final digest = (await sha256.bind(source.openRead()).first).toString();
        if (entries.any(
          (item) =>
              item['digest'] == digest &&
              _safeName(asString(item['fileName']) ?? '') &&
              File('${directory.path}/${item['fileName']}').existsSync(),
        )) {
          duplicates++;
          continue;
        }
        final fileName = '$digest.$extension';
        pending = File('${directory.path}/$fileName.importing');
        await source.copy(pending.path);
        copied = await pending.rename('${directory.path}/$fileName');
        final metadata = await compute(_readImportMetadata, copied.path);
        final stem = picked.name.substring(
          0,
          picked.name.length - extension.length - 1,
        );
        final separator = stem.indexOf(' - ');
        entry = {
          'fileName': fileName,
          'digest': digest,
          'title':
              metadata['title'] ??
              (separator >= 0 ? stem.substring(separator + 3) : stem),
          'artist':
              metadata['artist'] ??
              (separator >= 0 ? stem.substring(0, separator) : '未知艺人'),
          'albumName': metadata['albumName'],
          'durationMs': metadata['durationMs'],
        };
        entries.add(entry);
        await _saveEntries(directory, entries);
        imported++;
      } catch (error) {
        if (entry != null) entries.remove(entry);
        for (final file in [pending, copied].whereType<File>()) {
          try {
            if (await file.exists()) await file.delete();
          } catch (_) {
            // Keep the rest of the selected batch importable.
          }
        }
        failed++;
        debugPrint('Could not import local audio: $error');
      }
    }
    return AudioImportResult(
      imported: imported,
      duplicates: duplicates,
      failed: failed,
    );
  }
}

Map<String, dynamic> _readImportMetadata(String path) {
  try {
    final metadata = readMetadata(File(path), getImage: false);
    String? nonempty(String? value) =>
        value == null || value.trim().isEmpty ? null : value.trim();
    return {
      'title': nonempty(metadata.title),
      'artist': nonempty(metadata.artist),
      'albumName': nonempty(metadata.album),
      'durationMs': metadata.duration?.inMilliseconds,
    };
  } catch (_) {
    // Valid audio can lack readable tags; keep its original filename as title.
    return {};
  }
}
