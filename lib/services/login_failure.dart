import 'dart:convert';

/// Presents login failures consistently without exposing raw response bodies.
class LoginFailure {
  const LoginFailure(this.title, this.message);

  static const registrationGuidance =
      '该账号尚未注册酷狗音乐。本软件基于酷狗音乐二次开发，请先前往酷狗音乐注册账号，再返回登录体验。';

  final String title;
  final String message;

  factory LoginFailure.fromMessage(String raw) {
    var text = raw.trim();
    // AuthController may receive either an API message or an HTTP error body.
    if (text.contains('账号不存在') ||
        text.contains('账户不存在') ||
        RegExp(
          r'"error_?code"\s*:\s*"?34182\b',
          caseSensitive: false,
        ).hasMatch(text)) {
      return const LoginFailure('账号尚未注册', registrationGuidance);
    }
    final start = text.indexOf('{');
    if (start >= 0) {
      try {
        final decoded = jsonDecode(text.substring(start));
        if (decoded is Map) {
          for (final key in ['message', 'msg', 'data']) {
            final value = decoded[key];
            if (value is String && value.trim().isNotEmpty) {
              return LoginFailure.fromMessage(value);
            }
          }
        }
      } on FormatException {
        // Unrecognized server output gets a readable retry hint below.
      }
      return const LoginFailure('暂时无法登录', '登录服务暂时不可用，请稍后重试。');
    }
    text = text.replaceFirst(RegExp(r'^ApiException\([^)]*\):\s*'), '');
    return LoginFailure('登录失败', text.isEmpty ? '登录未成功，请稍后重试。' : text);
  }
}
