import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../models/app_version.dart';

class AppUpdateService {
  AppUpdateService({http.Client? client}) : _client = client;

  final http.Client? _client;

  static const _requiredUpdateKey = 'updates.required_version';

  Future<AppVersionInfo?> loadRequiredUpdate({int? currentVersionCode}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_requiredUpdateKey);
    if (raw == null) return null;
    final version = AppVersionInfo.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    final installed =
        currentVersionCode ?? normalizedVersionCode(AppConfig.appVersionCode);
    if (version.versionCode <= installed) {
      await prefs.remove(_requiredUpdateKey);
      return null;
    }
    return version;
  }

  Future<void> rememberRequiredUpdate(AppVersionInfo version) async {
    if (!version.forceUpdate || !version.isNewerThanCurrent) return;
    final existing = await loadRequiredUpdate();
    if (existing != null && existing.versionCode > version.versionCode) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _requiredUpdateKey,
      jsonEncode({
        'platform': version.platform,
        'versionName': version.versionName,
        'versionCode': version.versionCode,
        'updateContent': version.updateContent,
        'downloadUrl': version.downloadUrl,
        'forceUpdate': true,
      }),
    );
  }

  static bool get isSupportedPlatform {
    return !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  }

  Future<AppVersionInfo?> checkForUpdate() async {
    if (!AppConfig.updatesEnabled || !isSupportedPlatform) {
      return null;
    }

    try {
      final latest = await _readFirstAvailableManifest();
      return latest.isNewerThanCurrent ? latest : null;
    } catch (error) {
      // An unavailable update source is treated as no update for every caller,
      // including manual checks. Previously confirmed required updates stay saved.
      debugPrint('Update source unavailable; treating as no update: $error');
      return null;
    }
  }

  // Give the direct download a short head start. A slow redirect must not
  // prevent the official asset API from reaching the startup update gate.
  Future<AppVersionInfo> _readFirstAvailableManifest() async {
    final result = Completer<AppVersionInfo>();
    Timer? backupTimer;
    var backupStarted = false;
    var failures = 0;

    Future<void> accept(Future<AppVersionInfo> Function() read) async {
      try {
        final manifest = await read();
        if (!result.isCompleted) result.complete(manifest);
      } catch (error, stack) {
        failures++;
        if (failures == 2 && !result.isCompleted) {
          result.completeError(error, stack);
        }
      }
    }

    void startBackup() {
      if (backupStarted || result.isCompleted) return;
      backupStarted = true;
      unawaited(accept(_readManifestFromReleaseApi));
    }

    backupTimer = Timer(const Duration(milliseconds: 250), startBackup);
    unawaited(
      accept(() async {
        try {
          return _parseManifest(
            await _get(Uri.parse(AppConfig.updateManifestUrl)),
          );
        } catch (_) {
          startBackup();
          rethrow;
        }
      }),
    );
    try {
      return await result.future;
    } finally {
      backupTimer.cancel();
    }
  }

  Future<http.Response> _get(
    Uri uri, {
    Duration timeout = const Duration(seconds: 4),
    String accept = 'application/json',
  }) async {
    final client = _client ?? http.Client();
    try {
      return await client
          .get(
            uri,
            headers: {'Accept': accept, 'User-Agent': 'fei-music-update'},
          )
          .timeout(timeout);
    } finally {
      // Future.timeout alone leaves the socket open after a failed check.
      if (_client == null) client.close();
    }
  }

  void _checkResponse(http.Response response) {
    if (response.statusCode != 200) {
      throw AppUpdateException(
        response.statusCode == 403 || response.statusCode == 429
            ? 'GitHub 暂时限制了更新检查，请稍后重试'
            : '暂时无法获取 GitHub 更新信息，请稍后重试（${response.statusCode}）',
      );
    }
  }

  Future<AppVersionInfo> _readManifestFromReleaseApi() async {
    final response = await _get(Uri.parse(AppConfig.updateReleaseApiUrl));
    _checkResponse(response);
    final release = jsonDecode(utf8.decode(response.bodyBytes));
    if (release is! Map<String, dynamic> || release['assets'] is! List) {
      throw const FormatException('发布信息格式无效');
    }
    for (final asset in release['assets'] as List) {
      if (asset is! Map<String, dynamic> ||
          asset['name'] != 'update.json' ||
          asset['state'] != 'uploaded' ||
          asset['url'] is! String) {
        continue;
      }
      final uri = Uri.tryParse(asset['url'] as String);
      final prefix = '/repos/${AppConfig.releasesRepository}/releases/assets/';
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host != 'api.github.com' ||
          uri.userInfo.isNotEmpty ||
          uri.port != 443 ||
          !uri.path.startsWith(prefix) ||
          uri.path.length == prefix.length ||
          !uri.path
              .substring(prefix.length)
              .codeUnits
              .every((unit) => unit >= 48 && unit <= 57) ||
          uri.hasQuery ||
          uri.hasFragment) {
        throw const FormatException('更新信息附件地址无效');
      }
      return _parseManifest(
        await _get(uri, accept: 'application/octet-stream'),
      );
    }
    throw const FormatException('发布版本尚未提供更新信息');
  }

  AppVersionInfo _parseManifest(http.Response response) {
    _checkResponse(response);
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is! Map<String, dynamic> ||
        json['platform'] != 'android' ||
        json['versionCode'] is! int ||
        (json['versionCode'] as int) <= 0 ||
        json['versionName'] is! String ||
        (json['versionName'] as String).trim().isEmpty ||
        json['downloadUrl'] is! String) {
      throw const FormatException('更新信息格式无效');
    }
    final latest = AppVersionInfo.fromJson(json);
    _validateDownloadUrl(latest.downloadUrl);
    return latest;
  }

  Future<void> downloadAndInstall(AppVersionInfo version) async {
    if (!version.hasDownloadUrl) {
      throw StateError('更新包下载地址为空');
    }

    final uri = _validateDownloadUrl(version.downloadUrl);

    final success = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!success) {
      throw StateError('无法在浏览器中打开下载链接');
    }
  }

  /// 打开快速更新直链（CDN 等更快的下载渠道，不限于 GitHub Releases）。
  Future<void> openUpdateUrl(String url) async {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (trimmed.isEmpty ||
        uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      throw const FormatException('快速更新地址无效');
    }

    final success = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!success) {
      throw StateError('无法在浏览器中打开下载链接');
    }
  }

  Uri _validateDownloadUrl(String url) {
    final uri = Uri.tryParse(url);
    final prefix = '/${AppConfig.releasesRepository}/releases/download/';
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        !uri.path.startsWith(prefix) ||
        !uri.path.endsWith('/app-release.apk')) {
      throw const FormatException('更新包地址不属于当前应用的发布仓库');
    }
    return uri;
  }
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}
