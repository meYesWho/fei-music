import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/ui/widgets/audio_quality_sheet.dart';

void main() {
  for (final width in [180.0, 375.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final brightness in Brightness.values) {
        testWidgets('compact quality at $width/$scale/$brightness', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 1200);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var selected = AudioQuality.high;
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) {
                    return AudioQualityOptions(
                      compact: true,
                      selected: selected,
                      onChanged: (value) => setState(() => selected = value),
                    );
                  },
                ),
              ),
            ),
          );
          expect(find.text('流量较少'), findsOneWidget);
          expect(find.text('流量适中'), findsOneWidget);
          expect(find.text('流量较大'), findsOneWidget);
          expect(
            find.textContaining(RegExp(r'wi[ -]?fi', caseSensitive: false)),
            findsNothing,
          );
          expect(find.byIcon(Icons.check_rounded), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('无损'));
          await tester.pumpAndSettle();
          expect(selected, AudioQuality.lossless);
          expect(find.byIcon(Icons.check_rounded), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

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
        expect(find.text('128K'), findsOneWidget);
        expect(find.text('320K'), findsOneWidget);
        expect(find.text('FLAC'), findsOneWidget);
        expect(find.text('流量消耗较少'), findsOneWidget);
        expect(find.text('兼顾音质与流量'), findsOneWidget);
        expect(find.text('流量消耗较大'), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'wi[ -]?fi', caseSensitive: false)),
          findsNothing,
        );
        expect(find.textContaining('无线网络'), findsNothing);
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
