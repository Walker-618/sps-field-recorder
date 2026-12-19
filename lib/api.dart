import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// 构建时可通过 --dart-define=DEFAULT_SERVER_URL=https://... 注入企业默认服务地址。
/// 公开源码仓库中保持为空，不硬编码任何私有地址。
const String kDefaultServerUrl = String.fromEnvironment('DEFAULT_SERVER_URL');

bool _isLocalHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h == '127.0.0.1' || h.endsWith('.local')) {
    return true;
  }
  final parsed = InternetAddress.tryParse(h);
  if (parsed == null) return false;
  if (parsed.isLoopback) return true;
  final raw = parsed.rawAddress;
  if (raw.length == 4) {
    return raw[0] == 10 ||
        (raw[0] == 172 && raw[1] >= 16 && raw[1] <= 31) ||
        (raw[0] == 192 && raw[1] == 168);
  }
  return false;
}

Uri serverOrigin(String input) {
  final text = input.trim();
  final url = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  final okScheme =
      url != null &&
      (url.scheme == 'https' ||
          (url.scheme == 'http' && _isLocalHost(url.host)));
  if (url == null ||
      !okScheme ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      url.hasQuery ||
      url.hasFragment ||
      !['', '/'].contains(url.path)) {
    throw const FormatException('请填写正确的企业服务器地址（公网需使用 HTTPS）');
  }
  return url.resolve('/');
}

class Failure implements Exception {
  final String message;
  final int status;
  const Failure(this.message, [this.status = 0]);
}

/// 原生 App 业务接口客户端。令牌支持安全持久化恢复，不跟随跨站重定向。
class FieldApi {
  final Uri server;
  final http.Client client;
  String _token;
  int maxBytes;
  String advisorName;
  String userId = '';

  FieldApi(
    this.server,
    this.client, {
    String initialToken = '',
    this.maxBytes = 24 * 1024 * 1024,
    this.advisorName = '',
  }) : _token = initialToken;

  String get token => _token;

  Uri endpoint(String path) => server.resolve('/mobile/api/$path');

  Future<dynamic> get(String path, [Map<String, String>? query]) =>
      send(http.Request('GET', endpoint(path).replace(queryParameters: query)));

  Future<List<Map<String, dynamic>>> rows(
    String path, [
    Map<String, String>? query,
  ]) async => (await get(path, query) as List)
      .map((v) => Map<String, dynamic>.from(v as Map))
      .toList();

  Future<Map<String, dynamic>> profile() async {
    final result = Map<String, dynamic>.from(await get('v2/me') as Map);
    userId = result['id'].toString();
    return result;
  }

  Future<List<int>> file(String path) async {
    final request = http.Request('GET', endpoint(path))
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer $_token';
    final response = await client
        .send(request)
        .timeout(const Duration(minutes: 3));
    if (response.statusCode != 200) {
      throw Failure('文件读取失败，请核对登录状态后重试', response.statusCode);
    }
    return response.stream.toBytes().timeout(const Duration(minutes: 3));
  }

  Future<dynamic> send(http.BaseRequest request) async {
    request.followRedirects = false;
    if (_token.isNotEmpty) request.headers['Authorization'] = 'Bearer $_token';
    final response = await client
        .send(request)
        .timeout(const Duration(minutes: 7));
    final raw = await response.stream.bytesToString().timeout(
      const Duration(seconds: 30),
    );
    if (response.statusCode == 413) throw const Failure('文件过大，请缩短录音或分段导入', 413);
    if (response.statusCode == 429) throw const Failure('尝试过多，请稍后再试', 429);
    if (response.statusCode >= 300) {
      String message = '服务暂不可用，请稍后重试';
      try {
        message = jsonDecode(raw)['detail'] as String;
      } catch (_) {
        /* 代理可能返回纯文本 */
      }
      throw Failure(message, response.statusCode);
    }
    return jsonDecode(raw);
  }

  Future<dynamic> post(String path, Map<String, dynamic> data, [String? key]) {
    return send(
      http.Request('POST', endpoint(path))
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..headers.addAll(key == null ? {} : {'Idempotency-Key': key})
        ..body = jsonEncode(data),
    );
  }

  Future<void> login(String login, String password) async {
    final data = await post('login', {'login': login, 'password': password});
    _token = data['token'] as String;
    maxBytes = (data['max_bytes'] as int?) ?? maxBytes;
    advisorName = (data['advisor'] as String?) ?? login;
  }

  Future<void> verifySession() async {
    final data = await send(http.Request('GET', endpoint('me')));
    maxBytes = (data['max_bytes'] as int?) ?? maxBytes;
    advisorName = (data['advisor'] as String?) ?? advisorName;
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

  Future<Map<String, dynamic>> archive(
    File file,
    String customer,
    String id,
    String mode, {
    List<int> marks = const [],
  }) async {
    final request =
        http.MultipartRequest('POST', endpoint('v2/sessions/upload'))
          ..fields.addAll({
            'customer_id': customer,
            'client_session_id': id,
            'consent': 'true',
            'mode': mode,
            'manual_marks': jsonEncode(marks),
          })
          ..files.add(await http.MultipartFile.fromPath('audio', file.path));
    final receipt = await send(request);
    if (receipt['customer_id'] != customer || receipt['id'] == null) {
      throw const Failure('回执异常，请核对客户档案后重试');
    }
    return Map<String, dynamic>.from(receipt);
  }

  Future<Map<String, dynamic>> timeline(String customer) async =>
      Map<String, dynamic>.from(
        await send(
          http.Request('GET', endpoint('customers/$customer/timeline')),
        ),
      );

  Future<List<Map<String, dynamic>>> followups(String customer) async =>
      (await send(
        http.Request('GET', endpoint('customers/$customer/followups')),
      ) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<List<Map<String, dynamic>>> tasks(String customer) async =>
      (await send(
        http.Request('GET', endpoint('customers/$customer/tasks')),
      ) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<Map<String, dynamic>> today() async => Map<String, dynamic>.from(
    await send(http.Request('GET', endpoint('tasks/today'))),
  );

  Future<void> saveFollowup(
    String customer,
    Map<String, dynamic> body,
    String key,
  ) async {
    await post('customers/$customer/followups', body, key);
  }

  Future<void> saveTask(
    String customer,
    String content,
    String day,
    String key,
  ) async {
    await post('customers/$customer/tasks', {
      'content': content,
      'due_date': day,
    }, key);
  }

  Future<void> completeTask(String task) async {
    await post('tasks/$task/complete', {});
  }

  Future<String> dictate(File file, String customer) async {
    final request =
        http.MultipartRequest('POST', endpoint('customers/$customer/dictation'))
          ..fields['consent'] = 'true'
          ..files.add(await http.MultipartFile.fromPath('audio', file.path));
    final response = await send(request);
    if (response['customer_id'] != customer || response['submitted'] != false) {
      throw const Failure('转写回执与客户不匹配，请保留草稿并重试');
    }
    return response['text'] as String;
  }

  Future<List<int>> audio(String id, {bool compatible = false}) async {
    final request =
        http.Request(
            'GET',
            endpoint('sessions/$id/audio').replace(
              queryParameters: compatible ? {'compatible': 'true'} : null,
            ),
          )
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer $_token';
    final response = await client
        .send(request)
        .timeout(const Duration(minutes: 2));
    if (response.statusCode != 200) {
      throw Failure('原音读取失败', response.statusCode);
    }
    return response.stream.toBytes();
  }

  Future<Map<String, dynamic>> session(String id) async =>
      Map<String, dynamic>.from(
        await send(http.Request('GET', endpoint('sessions/$id'))),
      );

  Future<void> analyze(String id) async {
    await post('sessions/$id/analyze', {});
  }

  Future<Map<String, dynamic>> generate(
    String customer,
    String session,
    String salutation,
    String summary,
    String actions,
    String key,
  ) async => Map<String, dynamic>.from(
    await post('customers/$customer/proposals', {
      'session_id': session,
      'salutation': salutation,
      'client_summary': summary,
      'client_actions': actions,
      'confirmed': true,
    }, key),
  );

  Future<void> logout() async {
    try {
      await post('logout', {});
    } finally {
      _token = '';
    }
  }

  Future<List<int>> pdf(String id, bool internal) async {
    final r =
        http.Request(
            'GET',
            endpoint('proposals/$id/${internal ? "advisor-pdf" : "pdf"}'),
          )
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer $_token';
    final response = await client.send(r).timeout(const Duration(minutes: 3));
    if (response.statusCode != 200) {
      throw Failure('报告下载失败，请重试或重新登录', response.statusCode);
    }
    final data = await response.stream.toBytes().timeout(
      const Duration(minutes: 2),
    );
    if (data.length < 5 || utf8.decode(data.take(5).toList()) != '%PDF-') {
      throw const Failure('报告格式异常');
    }
    return data;
  }
}
