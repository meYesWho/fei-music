import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/ui/widgets/startup_loading_screen.dart';

void main() {
  testWidgets('shows the app brand and startup progress', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StartupLoadingScreen()));

    expect(find.text('慧声飞扬'), findsOneWidget);
    expect(find.text('正在准备播放体验'), findsOneWidget);
    expect(find.byKey(const Key('startup-animated-mark')), findsOneWidget);
  });

  testWidgets('offers a retry action after startup initialization fails', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StartupLoadingScreen(
          errorMessage: '启动初始化失败，请重试',
          onRetry: () => retried = true,
        ),
      ),
    );

    expect(find.text('启动初始化失败，请重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    expect(retried, isTrue);
  });

  testWidgets('uses a static brand mark when reduced motion is enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: const MaterialApp(home: StartupLoadingScreen()),
      ),
    );

    expect(find.byKey(const Key('startup-animated-mark')), findsNothing);
    expect(find.byKey(const Key('startup-static-mark')), findsOneWidget);
  });

  testWidgets('keeps retry reachable on a short landscape viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(640, 240),
          textScaler: TextScaler.linear(2),
        ),
        child: MaterialApp(
          home: StartupLoadingScreen(
            errorMessage: '启动初始化失败，请重试',
            onRetry: () {},
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('重试'));
    expect(
      tester
          .getRect(find.text('重试'))
          .overlaps(Offset.zero & const Size(640, 240)),
      isTrue,
    );
  });
}
