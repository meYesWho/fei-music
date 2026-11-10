import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/mv_service.dart';
import 'package:kgka_music_hl/ui/widgets/home_mv_section.dart';

class _Service extends MvService {
  _Service(this.load) : super(ApiClient());
  final Future<List<MusicVideo>> Function() load;
  @override
  Future<List<MusicVideo>> featured() => load();
}

const video = MusicVideo(id: '1', hash: 'VIDEO', title: '晴天', artist: '周杰伦');
void main() {
  testWidgets(
    'more stays available while loading and after error; retry loads cards',
    (tester) async {
      final gate = Completer<List<MusicVideo>>();
      var calls = 0;
      var more = 0;
      MusicVideo? selected;
      final service = _Service(() {
        calls++;
        return calls == 1 ? gate.future : Future.value([video]);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeMvSection(
              service: service,
              onMore: () => more++,
              onPlay: (value) async {
                selected = value;
              },
            ),
          ),
        ),
      );
      expect(find.text('精选 MV'), findsOneWidget);
      await tester.tap(find.text('更多'));
      expect(more, 1);
      gate.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('更多'));
      expect(more, 2);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('晴天'), findsOneWidget);
      await tester.tap(find.text('晴天'));
      await tester.pumpAndSettle();
      expect(selected, video);
      expect(tester.getSize(find.byType(AspectRatio)), const Size(144, 81));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('empty rail offers retry and more on narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeMvSection(
            service: _Service(() async => []),
            onMore: () {},
            onPlay: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('更多'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('video cards fit narrow screen with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: HomeMvSection(
                service: _Service(() async => [video]),
                onMore: () {},
                onPlay: (_) async {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_circle_fill_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
