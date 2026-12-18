import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sps_mobile/api.dart';
import 'package:sps_mobile/main.dart';

void main() {
  test('生成与下载使用原生 App 令牌，顾问和客户 PDF 分开', () async {
    final api = FieldApi(
      serverOrigin('example.org'),
      MockClient((r) async {
        const utf8Json = {'content-type': 'application/json; charset=utf-8'};
        if (r.url.path.endsWith('/login')) {
          return http.Response(
            '{"token":"sample","max_bytes":1000,"advisor":"测试顾问"}',
            200,
            headers: utf8Json,
          );
        }
        expect(r.headers['Authorization'], 'Bearer sample');
        if (r.url.path.endsWith('/me')) {
          return http.Response(
            '{"advisor":"测试顾问","max_bytes":1000}',
            200,
            headers: utf8Json,
          );
        }
        if (r.method == 'POST') {
          expect(r.url.path, '/mobile/api/customers/cid/proposals');
          expect(r.headers['Idempotency-Key'], 'retry-key');
          expect(jsonDecode(r.body)['client_summary'], '已核对回顾');
          return http.Response('{"id":"pid","version":1}', 200);
        }
        expect(r.url.path, '/mobile/api/proposals/pid/advisor-pdf');
        return http.Response('%PDF-test', 200);
      }),
    );
    await api.login('advisor', 'test-password');
    await api.verifySession();
    expect(api.advisorName, '测试顾问');
    expect(
      (await api.generate(
        'cid',
        'sid',
        '测试客户',
        '已核对回顾',
        '下一步',
        'retry-key',
      ))['version'],
      1,
    );
    expect(utf8.decode(await api.pdf('pid', true)), '%PDF-test');
  });

  testWidgets('未登录时展示简洁登录入口，无配对码', (tester) async {
    await tester.pumpWidget(const FieldApp(autoRestore: false));
    expect(find.text('登录并进入工作台'), findsOneWidget);
    expect(find.text('10 位配对码'), findsNothing);
    expect(find.text('开始现场录音'), findsNothing);
  });

  test('公网强制 HTTPS，本机与内网允许 HTTP 联调', () {
    expect(serverOrigin('example.org').toString(), 'https://example.org/');
    expect(
      serverOrigin('http://127.0.0.1:18765').toString(),
      'http://127.0.0.1:18765/',
    );
    for (final s in [
      'http://example.org',
      'https://user@example.org',
      'https://example.org/path',
    ]) {
      expect(() => serverOrigin(s), throwsFormatException);
    }
  });

  test('登录和归档携带客户、授权及重试号', () async {
    final dir = await Directory.systemTemp.createTemp();
    final file = File('${dir.path}/sample.wav');
    await file.writeAsString('sample');
    addTearDown(() async {
      await file.delete();
      await dir.delete();
    });
    final api = FieldApi(
      serverOrigin('example.org'),
      MockClient((r) async {
        if (r.url.path.endsWith('/login')) {
          expect(jsonDecode(r.body), {
            'login': 'advisor',
            'password': 'test-password',
          });
          return http.Response('{"token":"sample","max_bytes":1000}', 200);
        }
        expect(r.headers['Authorization'], 'Bearer sample');
        if (r.url.path.endsWith('/customers')) {
          return http.Response('[{"id":"cid","alias":"demo"}]', 200);
        }
        expect(r.url.path, '/mobile/api/v2/sessions/upload');
        for (final v in ['cid', 'true', 'import', 'retry-id', 'sample.wav']) {
          expect(utf8.decode(r.bodyBytes), contains(v));
        }
        return http.Response('{"id":"sid","customer_id":"cid"}', 200);
      }),
    );
    await api.login('advisor', 'test-password');
    expect((await api.customers())['cid'], 'demo');
    await api.archive(file, 'cid', 'retry-id', 'import');
  });
}
