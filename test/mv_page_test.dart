import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/mv_service.dart';
import 'package:kgka_music_hl/ui/pages/mv_page.dart';

class _MvService extends MvService {
  _MvService() : super(ApiClient());
  final requests = <String>[];

  @override
  Future<MusicVideoPage> search(String keywords, {int page = 1}) async {
    requests.add(keywords);
    return const MusicVideoPage([], hasMore: false);
  }
}

void main() {
  testWidgets(
    'MV browse supports a small screen and searching another artist',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _MvService();
      await tester.pumpWidget(MaterialApp(home: MvPage(service: service)));
      await tester.pumpAndSettle();
      expect(service.requests, ['周杰伦']);
      expect(find.textContaining('在外部播放器或浏览器播放'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), '陈奕迅');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(service.requests.last, '陈奕迅');
      expect(find.textContaining('没有找到相关 MV'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
