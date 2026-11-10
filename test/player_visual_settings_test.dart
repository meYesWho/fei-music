import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/ui/widgets/lyric_line_gap_control.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'lyric line gap defaults to zero and restores persisted values',
    () async {
      SharedPreferences.setMockInitialValues({});
      final theme = ThemeController();
      await theme.load();
      expect(theme.lyricLineGap, 0);
      await theme.setLyricLineGap(24);
      final restored = ThemeController();
      await restored.load();
      expect(restored.lyricLineGap, 24);
      await restored.setLyricLineGap(100);
      expect(restored.lyricLineGap, 48);
      await restored.setLyricLineGap(double.nan);
      expect(restored.lyricLineGap, 48);
      await restored.setLyricLineGap(-2);
      expect(restored.lyricLineGap, 0);
      theme.dispose();
      restored.dispose();
    },
  );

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
}
