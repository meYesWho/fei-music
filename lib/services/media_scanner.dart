import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 通知系统媒体库扫描新写入的音频文件。
///
/// 仅 Android 需要：写到公共 Music 目录的文件如果不主动通知媒体库，
/// 系统播放器、车机与其他应用要等到下一次全盘扫描才看得到。
class MediaScanner {
  const MediaScanner._();

  static const _channel = MethodChannel('kgka_music_hl/local_music');

  /// 扫描单个文件。失败只记录日志，不影响下载结果。
  static Future<void> scan(String path) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('scanFile', {'path': path});
    } catch (error) {
      debugPrint('[KA Music] Media scan failed: $error');
    }
  }
}
