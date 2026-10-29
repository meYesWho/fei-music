import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/services/netease_image_provider.dart';
import 'package:kgka_music_hl/ui/widgets/retryable_network_image.dart';

void main() {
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
