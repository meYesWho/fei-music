import 'package:flutter/material.dart';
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

      expect(tester.getSize(find.byType(HomeTopTabs)).width, lessThanOrEqualTo(320));
      expect(tester.getSize(find.byType(HomeTopTabs)).height, 48);
      for (final label in ['推荐', '排行榜', '电台', '听书']) {
        final target = find.ancestor(
          of: find.text(label),
          matching: find.byType(InkWell),
        );
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      }

      await tester.tap(find.text('电台'));
      await tester.pumpAndSettle();

      expect(selected, 2);
      await tester.tap(find.text('听书'));
      await tester.pumpAndSettle();
      expect(selected, 3);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'large text stacks labels and remains tappable at $brightness',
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
              ).copyWith(textScaler: const TextScaler.linear(2.5)),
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
          greaterThan(48),
        );
        expect(find.bySemanticsLabel('推荐'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
