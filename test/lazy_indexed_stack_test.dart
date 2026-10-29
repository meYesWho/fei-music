import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/lazy_indexed_stack.dart';

class Probe extends StatefulWidget {
  const Probe({super.key, required this.onInit, required this.onTick});
  final VoidCallback onInit;
  final VoidCallback onTick;
  @override
  State<Probe> createState() => ProbeState();
}

class ProbeState extends State<Probe> with SingleTickerProviderStateMixin {
  late final AnimationController controller;
  @override
  void initState() {
    super.initState();
    widget.onInit();
    controller =
        AnimationController(vsync: this, duration: const Duration(seconds: 1))
          ..addListener(widget.onTick)
          ..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  testWidgets('tabs initialize lazily and retained hidden tabs stop ticking', (
    tester,
  ) async {
    var selected = 0;
    var firstTicks = 0;
    var secondTicks = 0;
    var firstInits = 0;
    var secondInits = 0;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return LazyIndexedStack(
              index: selected,
              children: [
                Probe(onInit: () => firstInits++, onTick: () => firstTicks++),
                Probe(onInit: () => secondInits++, onTick: () => secondTicks++),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(firstTicks, greaterThan(0));
    expect(secondInits, 0);
    update(() => selected = 1);
    await tester.pump();
    final pausedTicks = firstTicks;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(
      firstTicks - pausedTicks,
      0,
      reason: 'hidden tab must do no animation work',
    );
    expect(secondTicks, greaterThan(0));
    update(() => selected = 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(firstInits, 1);
    expect(secondInits, 1);
    expect(firstTicks, greaterThan(pausedTicks));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
