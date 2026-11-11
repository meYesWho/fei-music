import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/design_tokens.dart';
import 'package:kgka_music_hl/ui/widgets/toast.dart';

void main() {
  for (final type in ToastType.values) {
    testWidgets('$type uses lavender border and appropriate icon color', (
      tester,
    ) async {
      final scheme = ColorScheme.fromSeed(seedColor: Colors.orange);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Toast.navigatorKey,
          theme: ThemeData(colorScheme: scheme),
          home: const Scaffold(),
        ),
      );
      Toast.show('提示', type: type);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final container = tester.widget<Container>(
        find
            .ancestor(of: find.text('提示'), matching: find.byType(Container))
            .first,
      );
      final border = (container.decoration as BoxDecoration).border! as Border;
      expect(border.top.color, AppPalette.lavender);
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byWidget(container),
          matching: find.byType(Icon),
        ),
      );
      expect(
        icon.color,
        type == ToastType.error ? scheme.error : AppPalette.lavender,
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    });
  }
}
