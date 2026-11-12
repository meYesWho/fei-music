import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../core/api_client.dart';

/// Native Dart equivalent of the reference Rust longaudio request protocol.
/// Isolated from the user's configured music API and its authentication.
class KugouAudiobookClient {
  KugouAudiobookClient(this._client);
  final ApiClient _client;

  static String signature(
    Map<String, Object?> parameters, {
    String body = '',
    bool standard = true,
  }) {
    final salt = standard
        ? 'OIlwieks28dk2k092lksi2UIkp'
        : 'LnT6xpN3khm36zse0QzvmgTZ3waWdRSA';
    final keys = parameters.keys.toList()..sort();
    final joined = keys.map((key) => '$key=${parameters[key]}').join();
    return md5.convert(utf8.encode('$salt$joined$body$salt')).toString();
  }

  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, Object?> parameters = const {},
    Map<String, Object?>? body,
    String? router,
    String? scene,
    bool standard = true,
  }) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final query = <String, Object?>{
      'dfid': '-',
      'mid': '-',
      'uuid': '-',
      'appid': standard ? 1005 : 3116,
      'clientver': standard ? 20789 : 11440,
      'clienttime': timestamp,
      ...parameters,
    };
    final encodedBody = body == null ? '' : jsonEncode(body);
    query['signature'] = signature(
      query,
      body: encodedBody,
      standard: standard,
    );
    // Empty values must keep '=': the gateway drops bare query flags before
    // validating its signature (the tracker protocol includes module='').
    final encodedQuery = query.entries
        .map(
          (entry) =>
              '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value.toString())}',
        )
        .join('&');
    final uri = Uri.https(
      'gateway.kugou.com',
      path,
    ).replace(query: encodedQuery);
    final raw = await _client.sendExternal(
      uri,
      method: method,
      body: encodedBody,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'User-Agent': 'Android15-1070-11083-46-0-DiscoveryDRADProtocol-wifi',
        'dfid': '-',
        'mid': '-',
        'clienttime': '$timestamp',
        'kg-rc': '1',
        'kg-thash': '5d816a0',
        'kg-rec': '1',
        'kg-rf': 'B9EDA08A64250DEFFBCADDEE00F8F25F',
        'x-router': ?router,
        'KG-TID': ?scene,
      },
    );
    if (raw is! Map<String, dynamic>) throw ApiException('听书接口返回格式异常');
    final code = int.tryParse('${raw['error_code'] ?? raw['errcode'] ?? 0}');
    if ('${raw['status']}' == '0' || (code != null && code != 0)) {
      throw ApiException(
        '${raw['error_msg'] ?? raw['errmsg'] ?? raw['message'] ?? raw['error'] ?? '听书加载失败'}',
      );
    }
    return raw;
  }
}
