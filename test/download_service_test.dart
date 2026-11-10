import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/download_service.dart';

class _DownloadService extends DownloadService {
  _DownloadService(this.directory);
  final Directory directory;
  @override
  Future<Directory> downloadDir() async => directory;
  @override
  Future<Directory> playCacheDir() async => directory;
}

const _song = Song(id: '1', hash: 'track-1', title: 'Track', artist: 'Artist');

void main() {
  late Directory directory;
  late _DownloadService service;
  late HttpServer server;
  late String url;
  final bytes = utf8.encode('the complete audio byte sequence');

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('download-service-test');
    service = _DownloadService(directory);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    url = 'http://127.0.0.1:${server.port}/audio';
  });
  tearDown(() async {
    service.dispose();
    await server.close(force: true);
    await directory.delete(recursive: true);
  });

  Future<File> seedPartial() async {
    final file = File(
      '${directory.path}/${service.fileNameFor(_song, AudioQuality.standard)}.part',
    );
    await file.writeAsBytes(bytes.take(8).toList());
    return file;
  }

  Future<String> download({AudioQuality quality = AudioQuality.standard}) =>
      service.download(
        song: _song,
        quality: quality,
        url: url,
        onProgress: (_, _) {},
      );

  test('resumed 206 appends to the original bytes', () async {
    await seedPartial();
    server.listen((request) async {
      expect(request.headers.value(HttpHeaders.rangeHeader), 'bytes=8-');
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes 8-${bytes.length - 1}/${bytes.length}',
      );
      request.response.add(bytes.sublist(8));
      await request.response.close();
    });
    expect(await File(await download()).readAsBytes(), bytes);
  });

  test(
    'server ignoring Range replaces the partial with complete 200 bytes',
    () async {
      await seedPartial();
      final progress = <(int, int)>[];
      server.listen((request) async {
        request.response.contentLength = bytes.length;
        request.response.add(bytes);
        await request.response.close();
      });
      final path = await service.download(
        song: _song,
        quality: AudioQuality.standard,
        url: url,
        onProgress: (received, total) => progress.add((received, total)),
      );
      expect(await File(path).readAsBytes(), bytes);
      expect(progress.last, (bytes.length, bytes.length));
    },
  );

  for (final contentRange in [
    'bytes 0-23/24',
    'bytes 8-10/32',
    'invalid',
    null,
  ]) {
    test('invalid 206 range $contentRange leaves partial untouched', () async {
      final part = await seedPartial();
      server.listen((request) async {
        request.response.statusCode = HttpStatus.partialContent;
        if (contentRange != null) {
          request.response.headers.set(
            HttpHeaders.contentRangeHeader,
            contentRange,
          );
        }
        request.response.add(bytes.sublist(8));
        await request.response.close();
      });
      await expectLater(download(), throwsA(anything));
      expect(await part.readAsBytes(), bytes.take(8).toList());
      expect(File(part.path.replaceAll('.part', '')).existsSync(), isFalse);
    });
  }

  test('HTTP error preserves the resumable partial', () async {
    final part = await seedPartial();
    server.listen((request) async {
      request.response.statusCode = 500;
      request.response.write('error');
      await request.response.close();
    });
    await expectLater(download(), throwsA(anything));
    expect(await part.readAsBytes(), bytes.take(8).toList());
  });

  test(
    '416 retries a full request instead of treating partial as complete',
    () async {
      await seedPartial();
      var requests = 0;
      server.listen((request) async {
        requests++;
        if (requests == 1) {
          request.response.statusCode = 416;
          request.response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes */8',
          );
        } else {
          expect(request.headers.value(HttpHeaders.rangeHeader), isNull);
          request.response.add(bytes);
        }
        await request.response.close();
      });
      expect(await File(await download()).readAsBytes(), bytes);
      expect(requests, 2);
    },
  );

  test('short 206 body is never published as a completed file', () async {
    final part = await seedPartial();
    server.listen((request) async {
      request.response.statusCode = 206;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes 8-${bytes.length - 1}/${bytes.length}',
      );
      request.response.add(bytes.sublist(8, 12));
      await request.response.close();
    });
    await expectLater(download(), throwsA(anything));
    expect(await part.readAsBytes(), bytes.take(8).toList());
  });

  test('cancelled fresh response keeps bytes and resumes on retry', () async {
    final sentPrefix = Completer<void>();
    var requests = 0;
    server.listen((request) async {
      requests++;
      request.response.bufferOutput = false;
      request.response.contentLength = bytes.length;
      if (requests == 1) {
        request.response.add(bytes.sublist(0, 8));
        await request.response.flush();
        await sentPrefix.future;
        try {
          await request.response.close();
        } on HttpException {
          // The cancelled client intentionally leaves this response short.
        }
        return;
      } else {
        expect(request.headers.value(HttpHeaders.rangeHeader), 'bytes=8-');
        request.response.statusCode = 206;
        request.response.contentLength = bytes.length - 8;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes 8-${bytes.length - 1}/${bytes.length}',
        );
        request.response.add(bytes.sublist(8));
      }
      await request.response.close();
    });
    final first = service.download(
      song: _song,
      quality: AudioQuality.standard,
      url: url,
      onProgress: (received, _) {
        if (received == 8) {
          service.cancel(service.cacheKeyFor(_song, AudioQuality.standard));
          sentPrefix.complete();
        }
      },
    );
    await expectLater(first, throwsA(anything));
    final part = File(
      '${directory.path}/${service.fileNameFor(_song, AudioQuality.standard)}.part',
    );
    expect(await part.readAsBytes(), bytes.take(8).toList());
    expect(await File(await download()).readAsBytes(), bytes);
  });

  test(
    'different qualities keep separate files and original audio bytes',
    () async {
      server.listen((request) async {
        request.response.add(bytes);
        await request.response.close();
      });
      final standard = await download();
      final high = await download(quality: AudioQuality.high);
      expect(standard, isNot(high));
      expect(await File(standard).readAsBytes(), bytes);
      expect(await File(high).readAsBytes(), bytes);
    },
  );

  test('concurrent same-song requests share a single transfer', () async {
    var requests = 0;
    server.listen((request) async {
      requests++;
      request.response.add(bytes);
      await request.response.close();
    });
    final paths = await Future.wait([download(), download()]);
    expect(requests, 1);
    expect(paths[0], paths[1]);
    expect(await File(paths[0]).readAsBytes(), bytes);
  });

  test('long Unicode titles keep filename within filesystem limits', () {
    final song = Song(
      id: '1',
      hash: 'long-song',
      title: List.filled(200, '歌').join(),
      artist: 'Artist',
    );
    expect(
      utf8.encode(service.fileNameFor(song, AudioQuality.standard)).length,
      lessThanOrEqualTo(255),
    );
  });

  test('same names and sanitized hashes cannot alias a file', () {
    const other = Song(
      id: '2',
      hash: 'track/1',
      title: 'Track',
      artist: 'Artist',
    );
    const third = Song(
      id: '3',
      hash: 'track1',
      title: 'Track',
      artist: 'Artist',
    );
    expect(
      service.fileNameFor(_song, AudioQuality.standard),
      isNot(service.fileNameFor(other, AudioQuality.standard)),
    );
    expect(
      service.cacheKeyFor(other, AudioQuality.standard),
      isNot(service.cacheKeyFor(third, AudioQuality.standard)),
    );
    expect(
      service.fileNameFor(other, AudioQuality.standard),
      isNot(service.fileNameFor(third, AudioQuality.standard)),
    );
  });
}
