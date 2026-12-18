import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sps_mobile/api.dart';
import 'package:sps_mobile/main.dart';

void main() {
  testWidgets('连接前不可录音', (tester) async {
    await tester.pumpWidget(const FieldApp());
    expect(find.text('配对并继续'), findsOneWidget);
    expect(find.text('开始录音'), findsNothing);
  });
  test('仅允许 HTTPS 工作台地址', () {
    expect(
      serverOrigin('example.org/mobile/').toString(),
      'https://example.org/',
    );
    for (final s in [
      'http://example.org',
      'https://user@example.org',
      'https://example.org/path',
    ]) {
      expect(() => serverOrigin(s), throwsFormatException);
    }
  });
  test('配对和归档携带客户、授权及重试号', () async {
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
        if (r.url.path.endsWith('/pair')) {
          return http.Response('{"token":"sample","max_bytes":1000}', 200);
        }
        expect(r.headers['Authorization'], 'Bearer sample');
        if (r.url.path.endsWith('/customers')) {
          return http.Response('[{"id":"cid","alias":"demo"}]', 200);
        }
        expect(r.url.path, '/mobile/api/sessions');
        for (final v in ['cid', 'true', 'import', 'retry-id', 'sample.wav']) {
          expect(utf8.decode(r.bodyBytes), contains(v));
        }
        return http.Response('{"id":"sid","customer_id":"cid"}', 200);
      }),
    );
    await api.pair('0000000000');
    expect((await api.customers())['cid'], 'demo');
    await api.archive(file, 'cid', 'retry-id', 'import');
  });
}
