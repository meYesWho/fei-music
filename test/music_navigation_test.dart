import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/ui/widgets/liquid_navigation_track.dart';
import 'package:kgka_music_hl/ui/widgets/music_navigation_sidebar.dart';

class _Player extends ChangeNotifier implements PlayerController {
  @override
  Song? get currentSong =>
      const Song(id: '1', title: '测试歌曲', artist: '测试歌手', hash: '1');
  @override
  bool get isPlaying => false;
  @override
  Duration get duration => const Duration(minutes: 3);
  @override
  final positionNotifier = ValueNotifier(Duration.zero);
  int playCalls = 0;
  @override
  Future<void> togglePlay() async {
    playCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    ThemeController();
  });
  testWidgets(
    'glass lens follows drag and selects both tabs without losing taps',
    (tester) async {
      var selected = 0;
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, update) => Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  height: 60,
                  child: LiquidNavigationTrack(
                    selectedIndex: selected,
                    effectsEnabled: true,
                    onChanged: (value) => update(() => selected = value),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => taps++,
                            child: const Text('首页'),
                          ),
                        ),
                        const SizedBox(width: 54),
                        Expanded(
                          child: TextButton(
                            onPressed: () => taps++,
                            child: const Text('我的'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final lens = find.byKey(const ValueKey('liquid-nav-lens'));
      final start = tester.getTopLeft(lens).dx;
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('首页')),
      );
      await gesture.moveBy(const Offset(25, 0));
      await gesture.moveBy(const Offset(100, 0));
      await tester.pump();
      expect(tester.getTopLeft(lens).dx, greaterThan(start));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(selected, 1);
      await tester.drag(
        find.byType(LiquidNavigationTrack),
        const Offset(-220, 0),
      );
      await tester.pumpAndSettle();
      expect(selected, 0);
      await tester.tap(find.text('首页'));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'wide navigation fits short landscape and keeps player within sidebar',
    (tester) async {
      final player = _Player();
      int selected = 0;
      int opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(900, 340)),
            child: Scaffold(
              body: SizedBox(
                height: 300,
                child: Row(
                  children: [
                    MusicNavigationSidebar(
                      currentIndex: selected,
                      onSelected: (value) => selected = value,
                      player: player,
                      onOpenPlayer: () => opened++,
                    ),
                    const Expanded(child: Text('内容区域')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final sidebar = tester.getRect(
        find.byKey(const ValueKey('wide-navigation-sidebar')),
      );
      final controls = tester.getRect(
        find.byKey(const ValueKey('wide-sidebar-player')),
      );
      expect(sidebar.contains(controls.topLeft), isTrue);
      expect(sidebar.contains(controls.bottomRight), isTrue);
      await tester.tap(find.byKey(const ValueKey('wide-navigation-1')));
      expect(selected, 1);
      await tester.drag(
        find.byType(LiquidNavigationTrack),
        const Offset(0, -95),
      );
      await tester.pumpAndSettle();
      expect(selected, 0);
      await tester.drag(
        find.byType(LiquidNavigationTrack),
        const Offset(0, 95),
      );
      await tester.pumpAndSettle();
      expect(selected, 1);
      await tester.tap(find.text('测试歌曲'));
      expect(opened, 1);
      await tester.tap(find.byTooltip('播放'));
      expect(player.playCalls, 1);
      await tester.pumpWidget(const SizedBox());
      player.positionNotifier.dispose();
      player.dispose();
    },
  );

  testWidgets(
    'glass lens can reverse mid-transition without intercepting taps',
    (tester) async {
      int selected = 0;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return Center(
                  child: SizedBox(
                    width: 320,
                    height: 60,
                    child: LiquidNavigationTrack(
                      selectedIndex: selected,
                      effectsEnabled: true,
                      child: Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => selected = 0),
                              child: const Text('首页'),
                            ),
                          ),
                          const SizedBox(width: 54),
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => selected = 1),
                              child: const Text('我的'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      final lens = find.byKey(const ValueKey('liquid-nav-lens'));
      final start = tester.getTopLeft(lens).dx;
      await tester.tap(find.text('我的'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.getTopLeft(lens).dx, greaterThan(start));
      update(() => selected = 0);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(lens).dx, closeTo(start, .1));
      expect(tester.takeException(), isNull);
    },
  );
}
