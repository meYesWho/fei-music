import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/services/netease_image_provider.dart';
import 'package:kgka_music_hl/ui/widgets/retryable_network_image.dart';

void main() {
  for (final url in [
    'http://p1.music.126.net/portrait.jpg?param=192y192',
    'https://example.com/landscape.jpg?signature=keep',
  ]) {
    testWidgets('original preview never forces square decoding: $url', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RetryableNetworkImage(
            url: url,
            original: true,
            fit: BoxFit.contain,
          ),
        ),
      );
      final provider = tester.widget<Image>(find.byType(Image)).image;
      expect(provider, isNot(isA<ResizeImage>()));
      if (provider is NeteaseImageProvider) {
        expect(provider.url, startsWith('https://'));
        expect(provider.url, isNot(contains('param=')));
      } else {
        expect((provider as NetworkImage).url, url);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('NetEase artwork keeps its requested decode memory bound', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 48,
          height: 48,
          child: RetryableNetworkImage(
            url: 'https://p1.music.126.net/example.jpg',
            cacheWidth: 96,
            cacheHeight: 96,
          ),
        ),
      ),
    );
    final provider = tester.widget<Image>(find.byType(Image)).image;
    expect(provider, isA<ResizeImage>());
    final resize = provider as ResizeImage;
    expect(resize.width, 96);
    expect(resize.height, 96);
    expect(resize.imageProvider, isA<NeteaseImageProvider>());
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
