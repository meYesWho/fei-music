import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/services/login_failure.dart';
import 'package:kgka_music_hl/ui/pages/login_page.dart';

const guidance = '该账号尚未注册酷狗音乐。本软件基于酷狗音乐二次开发，请先前往酷狗音乐注册账号，再返回登录体验。';
const failure = {
  'userid': null,
  'token': null,
  't1': null,
  'data': '该账号不存在',
  'status': 0,
  'error_code': 34182,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('other login errors keep their specific guidance', () {
    for (final message in ['验证码错误，请重新输入', '网络连接失败，请重试']) {
      expect(LoginFailure.fromMessage(message).message, message);
      expect(LoginFailure.fromMessage(message).title, '登录失败');
    }
    expect(
      LoginFailure.fromMessage('{"status":0}').message,
      '登录服务暂时不可用，请稍后重试。',
    );
  });
  for (final key in ['error_code', 'errorCode']) {
    test('code-only $key 34182 survives successful HTTP envelope', () async {
      final client = ApiClient(
        client: MockClient(
          (_) async =>
              http.Response(jsonEncode({'status': 0, key: 34182}), 200),
        ),
      );
      final api = MusicApi(client);
      try {
        await api.loginWithPhone(mobile: '13800000000', code: '123456');
        fail('expected missing account');
      } on ApiException catch (error) {
        expect(LoginFailure.fromMessage(error.message).message, guidance);
      } finally {
        client.close();
      }
    });
  }

  for (final status in [200, 400]) {
    testWidgets(
      'account error HTTP $status has red guidance in dialog and form',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = ApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode(failure),
              status,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        );
        final api = MusicApi(client);
        final auth = AuthController(api, CacheService());
        await tester.pumpWidget(
          MaterialApp(
            home: LoginPage(auth: auth, api: api),
          ),
        );
        await tester.enterText(find.byType(TextField).at(0), '13800000000');
        await tester.enterText(find.byType(TextField).at(1), '123456');
        await tester.ensureVisible(find.text('登录'));
        await tester.tap(find.text('登录'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('账号尚未注册'), findsOneWidget);
        expect(find.text(guidance), findsNWidgets(2));
        expect(find.textContaining('userid'), findsNothing);
        expect(find.text('复制错误信息'), findsNothing);
        final dialogText = tester.widgetList<Text>(find.text(guidance)).last;
        expect(
          dialogText.style?.color,
          Theme.of(tester.element(find.byType(AlertDialog))).colorScheme.error,
        );
        await tester.tap(find.text('我知道了'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(guidance), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        auth.dispose();
        client.close();
      },
    );
  }
}
