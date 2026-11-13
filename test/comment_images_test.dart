import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/comment_images.dart';
import 'package:kgka_music_hl/ui/widgets/retryable_network_image.dart';

void main() {
  const url = 'https://example.com/tall.png?token=keep';

  testWidgets(
    'long press asks first; cancel does not save; confirm saves URL',
    (tester) async {
      final saved = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CommentImages(
              urls: const [url],
              saveImage: (url) async {
                saved.add(url);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.longPress(find.byType(RetryableNetworkImage));
      await tester.pumpAndSettle();
      expect(find.text('保存图片？'), findsOneWidget);
      expect(saved, isEmpty);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
      await tester.longPress(find.byType(RetryableNetworkImage));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(saved, [url]);
    },
  );

  testWidgets(
    'preview uses original aspect and long press does not dismiss it',
    (tester) async {
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CommentImages(
              urls: const [url],
              saveImage: (_) async {
                saves++;
                return true;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byType(RetryableNetworkImage));
      await tester.pumpAndSettle();
      final preview = find.descendant(
        of: find.byType(InteractiveViewer),
        matching: find.byType(RetryableNetworkImage),
      );
      final image = tester.widget<RetryableNetworkImage>(preview);
      expect(image.original, isTrue);
      expect(image.cacheWidth, isNull);
      expect(image.cacheHeight, isNull);
      expect(image.fit, BoxFit.contain);
      await tester.longPress(preview);
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(saves, 1);
      expect(find.byType(InteractiveViewer), findsOneWidget);
    },
  );
}
