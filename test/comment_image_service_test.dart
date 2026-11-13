import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/services/comment_image_service.dart';
import 'package:kgka_music_hl/services/cover_service.dart';

class _NetworkBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  _NetworkBinding();
  const channel = MethodChannel('gal');
  final calls = <MethodCall>[];
  var allow = true;
  setUp(() {
    allow = true;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'requestAccess') return allow;
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'original URLs remove only NetEase resizing and retain signed queries',
    () {
      expect(
        originalImageUrl(
          'http://p1.music.126.net/a.jpg?param=192y192&token=abc',
        ),
        'https://p1.music.126.net/a.jpg?token=abc',
      );
      const signed = 'https://example.com/a.jpg?param=keep&signature=a%2Bb';
      expect(originalImageUrl(signed), signed);
    },
  );

  test(
    'saves downloaded original bytes unchanged with browser request headers',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final bytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
      String? userAgent;
      String? query;
      server.listen((request) async {
        userAgent = request.headers.value(HttpHeaders.userAgentHeader);
        query = request.uri.query;
        request.response.headers.contentType = ContentType('image', 'png');
        request.response.add(bytes);
        await request.response.close();
      });
      expect(
        await CommentImageService.save(
          'http://127.0.0.1:${server.port}/original.png?signature=keep',
        ),
        isTrue,
      );
      final saved = calls.singleWhere((call) => call.method == 'putImageBytes');
      expect(saved.arguments['bytes'], bytes);
      expect(userAgent, CoverService.imageUserAgent);
      expect(query, 'signature=keep');
    },
  );

  test('denied permission stops before downloading or writing', () async {
    allow = false;
    await expectLater(
      CommentImageService.save('http://127.0.0.1:1/image'),
      throwsA(isA<CommentImageSaveException>()),
    );
    expect(calls.map((call) => call.method), ['requestAccess']);
  });

  test('failed HTTP response never saves an error page as an image', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.statusCode = 403;
      await request.response.close();
    });
    await expectLater(
      CommentImageService.save('http://127.0.0.1:${server.port}/image'),
      throwsA(isA<CommentImageSaveException>()),
    );
    expect(calls.where((call) => call.method == 'putImageBytes'), isEmpty);
  });
}
