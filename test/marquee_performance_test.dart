import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/marquee_text.dart';

void main() {
  testWidgets('hidden marquee stays idle and resumes when visible', (
    tester,
  ) async {
    var enabled = true;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return TickerMode(
                enabled: enabled,
                child: const SizedBox(
                  width: 100,
                  child: MarqueeText(
                    text:
                        'A long song title that needs to scroll across the screen',
                    pauseDuration: Duration(milliseconds: 100),
                    velocity: 100,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 300));
    expect(scroll.position.pixels, greaterThan(0));
    update(() => enabled = false);
    await tester.pump();
    final stoppedAt = scroll.position.pixels;
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(scroll.position.pixels, stoppedAt);
    update(() => enabled = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 300));
    expect(scroll.position.pixels, isNot(stoppedAt));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('reduced motion has no scrolling timer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const SizedBox(
            width: 100,
            child: MarqueeText(
              text: 'A very long song title that would normally keep scrolling',
              pauseDuration: Duration(milliseconds: 100),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final scrolls = find.byType(Scrollable);
    if (scrolls.evaluate().isNotEmpty) {
      expect(tester.state<ScrollableState>(scrolls).position.pixels, 0);
    }
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
