import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/ui/widgets/audio_quality_sheet.dart';

void main() {
  for (final size in [
    const Size(180, 240),
    const Size(375, 667),
    const Size(800, 320),
    const Size(1024, 1366),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('quality radios fit $size at $brightness with large text', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        AudioQuality? result;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async => result = await showAudioQualitySheet(
                    context: context,
                    selected: AudioQuality.high,
                    title: '默认音质',
                    subtitle: '新播放的歌曲会使用这个音质',
                  ),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('打开'));
        await tester.pumpAndSettle();
        expect(find.byType(Radio<AudioQuality>), findsNWidgets(3));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('无损音质'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('无损音质'));
        await tester.pumpAndSettle();
        expect(result, AudioQuality.lossless);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
