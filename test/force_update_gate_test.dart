import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kgka_music_hl/models/app_version.dart';
import 'package:kgka_music_hl/ui/widgets/app_update_widgets.dart';

void main() {
  testWidgets('forced update screen cannot be dismissed with system back', (
    tester,
  ) async {
    final version = AppVersionInfo(
      platform: 'android',
      versionName: '9.1',
      versionCode: 910,
      updateContent: '必要更新',
      downloadUrl: 'https://example.com/app.apk',
      forceUpdate: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ForcedUpdatePage(
          version: version,
          onUpdate: () async {},
          onRecheck: () async {},
          checking: false,
        ),
      ),
    );

    expect(find.text('需要更新后继续使用'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('需要更新后继续使用'), findsOneWidget);
  });

  testWidgets('forced update screen offers retry and update actions', (
    tester,
  ) async {
    var updatePressed = false;
    var recheckPressed = false;
    final version = AppVersionInfo(
      platform: 'android',
      versionName: '9.1',
      versionCode: 910,
      updateContent: '必要更新',
      downloadUrl: 'https://example.com/app.apk',
      forceUpdate: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ForcedUpdatePage(
          version: version,
          onUpdate: () async => updatePressed = true,
          onRecheck: () async => recheckPressed = true,
          checking: false,
        ),
      ),
    );

    await tester.tap(find.text('立即更新'));
    await tester.pump();
    expect(updatePressed, isTrue);

    await tester.tap(find.text('我已更新，重新检查'));
    await tester.pump();
    expect(recheckPressed, isTrue);
  });
}
