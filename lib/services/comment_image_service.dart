import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';

import 'cover_service.dart';

/// 仅移除网易云的缩略图参数，其它来源的签名参数保持原样。
String originalImageUrl(String url) {
  if (!CoverService.isNeteaseImage(url)) return url;
  var uri = Uri.parse(url);
  final parts = uri.query
      .split('&')
      .where((part) => part.isNotEmpty && part.split('=').first != 'param');
  uri = uri.replace(scheme: 'https', query: parts.join('&'));
  return uri.toString();
}

class CommentImageSaveException implements Exception {
  const CommentImageSaveException(this.message);
  final String message;
}

class CommentImageService {
  static Future<bool> save(String url) async {
    final useGallery = !Platform.isLinux;
    if (useGallery && !await Gal.requestAccess()) {
      throw const CommentImageSaveException('请在系统设置中允许保存图片到相册');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      final resolved = originalImageUrl(url);
      final request = await client
          .getUrl(Uri.parse(resolved))
          .timeout(const Duration(seconds: 30));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        CoverService.imageUserAgent,
      );
      request.headers.set(HttpHeaders.acceptHeader, 'image/*,*/*;q=0.8');
      if (CoverService.isNeteaseImage(resolved)) {
        request.headers.set(
          HttpHeaders.refererHeader,
          'https://music.163.com/',
        );
      }
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw const CommentImageSaveException('图片下载失败，请稍后重试');
      }
      final bytes = await consolidateHttpClientResponseBytes(
        response,
      ).timeout(const Duration(seconds: 60));
      if (bytes.isEmpty) {
        throw const CommentImageSaveException('图片内容为空，请稍后重试');
      }
      final name = '慧声飞扬_${DateTime.now().millisecondsSinceEpoch}';
      if (useGallery) {
        await Gal.putImageBytes(bytes, name: name);
      } else {
        final extension = switch (response.headers.contentType?.mimeType) {
          'image/png' => 'png',
          'image/gif' => 'gif',
          'image/webp' => 'webp',
          _ => 'jpg',
        };
        final path = await FilePicker.saveFile(
          dialogTitle: '保存图片',
          fileName: '$name.$extension',
          bytes: bytes,
          mimeType: response.headers.contentType?.mimeType ?? 'image/jpeg',
        );
        if (path == null) return false;
      }
      return true;
    } finally {
      client.close(force: true);
    }
  }
}
