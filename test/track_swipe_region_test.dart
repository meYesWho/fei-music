import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/track_swipe_region.dart';

void main() {
  late int next;
  late int previous;
  late int taps;
  Future<void> mount(
    WidgetTester tester, {
    Future<void> Function()? onNext,
  }) async {
    next = previous = taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              height: 220,
              child: TrackSwipeRegion(
                onNext:
                    onNext ??
                    () async {
                      next++;
                    },
                onPrevious: () async {
                  previous++;
                },
                child: Center(
                  child: IconButton(
                    onPressed: () {
                      taps++;
                    },
                    icon: const Icon(Icons.play_arrow),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('up and down swipes skip exactly one track', (tester) async {
    await mount(tester);
    await tester.drag(find.byType(TrackSwipeRegion), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(next, 1);
    expect(previous, 0);
    await tester.drag(find.byType(TrackSwipeRegion), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(previous, 1);
    expect(taps, 0);
  });

  testWidgets('taps and short movements do not skip', (tester) async {
    await mount(tester);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(taps, 1);
    await tester.drag(find.byType(TrackSwipeRegion), const Offset(0, 25));
    await tester.pumpAndSettle();
    expect(next + previous, 0);
  });

  testWidgets('cancelled and reversed drags do not skip', (tester) async {
    await mount(tester);
    final center = tester.getCenter(find.byType(TrackSwipeRegion));
    final cancelled = await tester.startGesture(center);
    await cancelled.moveBy(const Offset(0, -100));
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(next + previous, 0);
    final reversed = await tester.startGesture(center);
    await reversed.moveBy(const Offset(0, -90));
    await reversed.moveBy(const Offset(0, 90));
    await tester.pump(const Duration(milliseconds: 200));
    await reversed.up();
    await tester.pumpAndSettle();
    expect(next + previous, 0);
  });

  testWidgets('tablet artwork keeps horizontal and vertical track gestures', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var vertical = 0;
    var horizontal = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 420,
              height: 420,
              child: TrackSwipeRegion(
                onNext: () async {
                  vertical++;
                },
                onPrevious: () async {
                  vertical--;
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragEnd: (_) {
                    horizontal++;
                  },
                  child: const Center(child: Text('tablet artwork')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.text('tablet artwork'), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(vertical, 1);
    expect(horizontal, 0);
    await tester.drag(find.text('tablet artwork'), const Offset(-140, 0));
    await tester.pumpAndSettle();
    expect(vertical, 1);
    expect(horizontal, 1);
  });

  testWidgets('horizontal paging keeps its gesture', (tester) async {
    var skipped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PageView(
            children: [
              TrackSwipeRegion(
                onNext: () async {
                  skipped++;
                },
                onPrevious: () async {
                  skipped++;
                },
                child: const Center(child: Text('cover')),
              ),
              const Center(child: Text('lyrics')),
            ],
          ),
        ),
      ),
    );
    await tester.drag(find.text('cover'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('lyrics').hitTestable(), findsOneWidget);
    expect(skipped, 0);
  });

  testWidgets('a pending skip cannot be submitted twice', (tester) async {
    final pending = Completer<void>();
    await mount(
      tester,
      onNext: () {
        next++;
        return pending.future;
      },
    );
    await tester.drag(find.byType(TrackSwipeRegion), const Offset(0, -100));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(TrackSwipeRegion), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(next, 1);
    pending.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'lyrics scroll and seeking outside the button region stay independent',
    (tester) async {
      final scroll = ScrollController();
      var skips = 0;
      var position = .5;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  Expanded(
                    child: ListView(
                      controller: scroll,
                      children: List.generate(
                        40,
                        (i) => SizedBox(height: 50, child: Text('line $i')),
                      ),
                    ),
                  ),
                  Slider(
                    value: position,
                    onChanged: (value) => setState(() {
                      position = value;
                    }),
                  ),
                  TrackSwipeRegion(
                    onNext: () async {
                      skips++;
                    },
                    onPrevious: () async {
                      skips++;
                    },
                    child: const SizedBox(
                      height: 80,
                      width: double.infinity,
                      child: Text('controls'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(0));
      await tester.drag(find.byType(Slider), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(position, greaterThan(.5));
      expect(skips, 0);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
}
