import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/api_client.dart';
import '../models/music_models.dart';

/// Playback failures contain a user-facing hint, never an upstream response body.
class PlaybackFailure implements Exception {
  const PlaybackFailure(this.message);

  static const unavailable = '这首歌暂时没有可播放地址，请稍后重试或尝试其他歌曲。';
  static const restricted = '该歌曲或当前音质受酷狗会员/购买权限限制，请检查账号权益或尝试其他歌曲。';

  final String message;

  factory PlaybackFailure.fromResponse(dynamic response, {int? statusCode}) {
    if (statusCode == 401) {
      return const PlaybackFailure('登录状态已失效，请重新登录酷狗账号后重试。');
    }
    if (statusCode != null && statusCode >= 500) {
      return const PlaybackFailure('播放服务暂时不可用，请稍后重试。');
    }
    if (response is String) {
      try {
        response = jsonDecode(response);
      } on FormatException {
        return const PlaybackFailure(unavailable);
      }
    }
    final json = asMap(unwrapData(response));
    final transParam = asMap(json['trans_param']);
    if (asList(json['fail_process']).contains('buy') ||
        asInt(transParam['abvip_only_tag']) == 1) {
      return const PlaybackFailure(restricted);
    }
    return const PlaybackFailure(unavailable);
  }

  static String messageFor(Object error) {
    if (error is PlaybackFailure) return error.message;
    if (error is ApiException) {
      return PlaybackFailure.fromResponse(
        error.message,
        statusCode: error.statusCode,
      ).message;
    }
    if (error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException) {
      return '网络连接失败，请检查网络后重试。';
    }
    return '播放失败，请稍后重试或尝试其他歌曲。';
  }

  @override
  String toString() => message;
}
