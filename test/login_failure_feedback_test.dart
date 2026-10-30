import 'dart:convert';
import 'package:flutter/services.dart';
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
  for (final size in [
    const Size(393, 852),
    const Size(360, 780),
    const Size(393, 960),
  ]) {
    testWidgets(
      'phone login notice is fully visible without scrolling at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = ApiClient(
          client: MockClient((_) async => http.Response('{}', 200)),
        );
        final api = MusicApi(client);
        final auth = AuthController(api, CacheService());
        addTearDown(auth.dispose);
        addTearDown(client.close);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                padding: const EdgeInsets.only(top: 32, bottom: 24),
              ),
              child: LoginPage(auth: auth, api: api),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        final notice = tester.getRect(
          find.byKey(const ValueKey('registration-notice')),
        );
        expect(notice.bottom, lessThanOrEqualTo(size.height - 24));
        final card = tester.getRect(find.byKey(const ValueKey('login-card')));
        expect(notice.top - card.bottom, closeTo(16, 1));

        expect(find.text('前往酷狗注册').hitTestable(), findsOneWidget);
        expect(tester.getSize(find.byType(Image).first).width, 72);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  for (final openedWebsite in [true, false, null]) {
    testWidgets('registration opens official web page ($openedWebsite)', (
      tester,
    ) async {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      final webCalls = <MethodCall>[];
      String? copiedLink;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (
        call,
      ) async {
        webCalls.add(call);
        if (openedWebsite == null) throw PlatformException(code: 'unavailable');
        return openedWebsite;
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedLink = call.arguments['text'] as String;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          launcher,
          null,
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      final client = ApiClient(
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      final api = MusicApi(client);
      final auth = AuthController(api, CacheService());
      addTearDown(auth.dispose);
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: LoginPage(auth: auth, api: api),
        ),
      );
      final button = find.text('前往酷狗注册');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(webCalls, hasLength(1));
      expect(
        webCalls.single.arguments['url'],
        'https://www.kugou.com/reg/web/',
      );
      expect(webCalls.single.arguments['useWebView'], isFalse);
      if (openedWebsite != true) {
        expect(find.text('无法打开酷狗注册页面'), findsOneWidget);
        expect(find.text('https://www.kugou.com/reg/web/'), findsOneWidget);
        await tester.tap(find.text('复制链接'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(copiedLink, 'https://www.kugou.com/reg/web/');
      }
      expect(find.text('前往酷狗注册').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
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
