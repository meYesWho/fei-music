import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/ui/widgets/animated_player_cover.dart';
import 'package:kgka_music_hl/ui/widgets/lyric_line_gap_control.dart';
import 'package:kgka_music_hl/ui/widgets/song_action_sheets.dart';
import 'package:kgka_music_hl/models/music_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('visual settings default off and restore persisted values', () async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    await theme.load();
    expect(theme.dynamicCoverEnabled, isFalse);
    expect(theme.lyricLineGap, 0);
    await theme.setDynamicCoverEnabled(true);
    await theme.setLyricLineGap(24);
    final restored = ThemeController();
    await restored.load();
    expect(restored.dynamicCoverEnabled, isTrue);
    expect(restored.lyricLineGap, 24);
    await restored.setLyricLineGap(100);
    expect(restored.lyricLineGap, 48);
    await restored.setLyricLineGap(double.nan);
    expect(restored.lyricLineGap, 48);
    await restored.setLyricLineGap(-2);
    expect(restored.lyricLineGap, 0);
    theme.dispose();
    restored.dispose();
  });

  testWidgets('line gap control updates immediately and resets', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    await theme.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LyricLineGapControl(theme: theme)),
      ),
    );
    expect(find.text('行间距'), findsOneWidget);
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(32);
    await tester.pump();
    expect(theme.lyricLineGap, 32);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 32);
    await tester.tap(find.text('重置'));
    await tester.pump();
    expect(theme.lyricLineGap, 0);
    await tester.pumpWidget(const SizedBox());
    theme.dispose();
  });

  for (final carMode in [false, true]) {
    testWidgets(
      'dynamic cover is an inline persisted switch in menu car=$carMode',
      (tester) async {
        tester.view.physicalSize = const Size(900, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({
          'theme.car_mode_enabled': carMode,
        });
        final theme = ThemeController();
        await theme.load();
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showSongActionSheet(
                    context: context,
                    song: const Song(
                      id: 'cover',
                      hash: 'cover',
                      title: 'cover',
                      artist: 'artist',
                    ),
                    actions: [
                      SongSheetAction(
                        icon: Icons.motion_photos_on_rounded,
                        title: '动态封面',
                        trailingBuilder: (context) => AnimatedBuilder(
                          animation: theme,
                          builder: (context, _) => Switch.adaptive(
                            value: theme.dynamicCoverEnabled,
                            onChanged: theme.setDynamicCoverEnabled,
                          ),
                        ),
                        onTap: () => theme.setDynamicCoverEnabled(
                          !theme.dynamicCoverEnabled,
                        ),
                      ),
                    ],
                  ),
                  child: const Text('更多'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('更多'));
        await tester.pumpAndSettle();
        final control = find.byType(Switch);
        expect(control, findsOneWidget);
        expect(tester.widget<Switch>(control).value, isFalse);
        await tester.tap(control);
        await tester.pumpAndSettle();
        expect(theme.dynamicCoverEnabled, isTrue);
        expect(tester.widget<Switch>(control).value, isTrue);
        expect(find.text('动态封面'), findsOneWidget);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('theme.dynamic_cover_enabled'), isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        theme.dispose();
      },
    );
  }

  testWidgets(
    'cover moves while enabled and playing, freezes on pause, and resets when disabled',
    (tester) async {
      Future<void> render({
        required bool enabled,
        required bool playing,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox.square(
                dimension: 200,
                child: AnimatedPlayerCover(
                  enabled: enabled,
                  isPlaying: playing,
                  borderRadius: 12,
                  child: const ColoredBox(color: Colors.blue),
                ),
              ),
            ),
          ),
        );
      }

      List<double> matrix() => tester
          .widget<Transform>(
            find.byKey(const ValueKey('dynamic-cover-transform')),
          )
          .transform
          .storage
          .toList();
      await render(enabled: false, playing: true);
      final staticMatrix = matrix();
      await tester.pump(const Duration(seconds: 2));
      expect(matrix(), staticMatrix);
      await render(enabled: true, playing: true);
      await tester.pump(const Duration(seconds: 2));
      final movingMatrix = matrix();
      expect(movingMatrix, isNot(staticMatrix));
      await render(enabled: true, playing: false);
      final pausedMatrix = matrix();
      await tester.pump(const Duration(seconds: 2));
      expect(matrix(), pausedMatrix);
      await render(enabled: true, playing: true);
      await tester.pump(const Duration(seconds: 1));
      expect(matrix(), isNot(pausedMatrix));
      await render(enabled: false, playing: true);
      expect(matrix(), staticMatrix);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
