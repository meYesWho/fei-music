import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/home_top_tabs.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('compact tabs fit a narrow viewport at $brightness', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness, useMaterial3: true),
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, setState) => HomeTopTabs(
                  index: selected,
                  onChanged: (value) => setState(() => selected = value),
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byType(HomeTopTabs)).width,
        lessThanOrEqualTo(320),
      );
      expect(
        tester.getSize(find.byType(HomeTopTabs)).height,
        greaterThanOrEqualTo(44),
      );
      expect(tester.widget<Text>(find.text('排行榜')).style?.fontSize, 14);
      final unselected = tester.widget<AnimatedContainer>(
        find.ancestor(
          of: find.text('排行榜'),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final scheme = Theme.of(tester.element(find.text('排行榜'))).colorScheme;
      expect(
        (unselected.decoration as BoxDecoration).color,
        Colors.transparent,
      );
      expect(
        tester.widget<Text>(find.text('排行榜')).style?.color,
        scheme.onSurfaceVariant,
      );
      for (final label in ['推荐', '排行榜', '电台', '听书']) {
        final target = find.ancestor(
          of: find.text(label),
          matching: find.byType(InkWell),
        );
        expect(tester.getSize(target).height, greaterThanOrEqualTo(44));
      }

      await tester.tap(find.text('电台'));
      await tester.pumpAndSettle();

      expect(selected, 2);
      await tester.tap(find.text('听书'));
      await tester.pumpAndSettle();
      expect(selected, 3);
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.8, 2.5]) {
      testWidgets(
        'large text preserves full labels and remains tappable at $brightness / $scale',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(320, 720);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness, useMaterial3: true),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Center(child: HomeTopTabs(index: 0, onChanged: (_) {})),
              ),
            ),
          );

          expect(
            tester.getSize(find.byType(HomeTopTabs)).width,
            lessThanOrEqualTo(320),
          );
          expect(
            tester.getSize(find.byType(HomeTopTabs)).height,
            greaterThanOrEqualTo(44),
          );
          expect(find.bySemanticsLabel('推荐'), findsOneWidget);
          for (final label in ['推荐', '排行榜', '电台', '听书']) {
            final paragraph = tester.renderObject<RenderParagraph>(
              find.text(label),
            );
            expect(paragraph.didExceedMaxLines, isFalse);
          }
          final lastTab = find.text('听书');
          await tester.ensureVisible(lastTab);
          await tester.pumpAndSettle();
          expect(lastTab.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
