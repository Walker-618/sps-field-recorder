import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

Uri serverOrigin(String input) {
  final text = input.trim();
  final url = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      url.hasQuery ||
      url.hasFragment ||
      !['', '/', '/mobile/'].contains(url.path)) {
    throw const FormatException('请填写工作台提供的 HTTPS 服务器地址');
  }
  return url.resolve('/');
}

class Failure implements Exception {
  final String message;
  final int status;
  const Failure(this.message, [this.status = 0]);
}

/// 手机只能使用一次性配对码。不要持久化令牌或跟随跨站重定向。
class FieldApi {
  final Uri server;
  final http.Client client;
  String _token = '';
  int maxBytes = 0;
  FieldApi(this.server, this.client);

  Uri endpoint(String path) => server.resolve('/mobile/api/$path');

  Future<dynamic> send(http.BaseRequest request) async {
    request.followRedirects = false;
    if (_token.isNotEmpty) request.headers['Authorization'] = 'Bearer $_token';
    final response = await client
        .send(request)
        .timeout(const Duration(minutes: 3));
    final raw = await response.stream.bytesToString().timeout(
      const Duration(seconds: 30),
    );
    if (response.statusCode == 413) throw const Failure('文件过大，请缩短录音或分段导入');
    if (response.statusCode == 429) throw const Failure('尝试过多，请稍后再试');
    if (response.statusCode >= 300) {
      String message = '服务暂不可用，请稍后重试';
      try {
        message = jsonDecode(raw)['detail'] as String;
      } on FormatException {
        /* 代理可能返回纯文本 */
      }
      throw Failure(message, response.statusCode);
    }
    return jsonDecode(raw);
  }

  Future<dynamic> post(String path, Map<String, String> data) {
    return send(
      http.Request('POST', endpoint(path))
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..body = jsonEncode(data),
    );
  }

  Future<void> pair(String code) async {
    final data = await post('pair', {'code': code});
    _token = data['token'] as String;
    maxBytes = data['max_bytes'] as int;
  }

  Future<Map<String, String>> customers() async {
    final items =
        await send(http.Request('GET', endpoint('customers'))) as List;
    return {for (final c in items) c['id'] as String: c['alias'] as String};
  }

  Future<String> create(String alias) async {
    final data = await post('customers', {'alias': alias});
    return data['id'] as String;
  }

  Future<void> archive(
    File file,
    String customer,
    String id,
    String mode,
  ) async {
    final request = http.MultipartRequest('POST', endpoint('sessions'))
      ..fields.addAll({
        'customer_id': customer,
        'client_session_id': id,
        'consent': 'true',
        'mode': mode,
      })
      ..files.add(await http.MultipartFile.fromPath('audio', file.path));
    final receipt = await send(request);
    if (receipt['customer_id'] != customer || receipt['id'] == null) {
      throw const Failure('回执异常，请核对工作台后重试');
    }
  }
}
