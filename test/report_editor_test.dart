import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sps_mobile/api.dart';
import 'package:sps_mobile/report_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final audience in ['client', 'advisor']) {
    testWidgets('$audience 完整逐页编辑保存保留所有页面与表格', (tester) async {
      final temp = Directory.systemTemp.createTempSync('orbis-editor-test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => temp.path,
          );
      final count = audience == 'client' ? 9 : 7;
      Map<String, dynamic>? submitted;
      final pages = List.generate(
        count,
        (i) => {
          'id': 'p$i',
          'title': '测试页面${i + 1}',
          'kicker': '页眉$i',
          'footer': '页脚$i',
          'blocks': [
            {
              'id': 'b$i',
              'type': 'table',
              'heading': '表格$i',
              'text': '',
              'columns': ['事项', '说明'],
              'rows': [
                ['原始$i', '待确认'],
              ],
              'refs': [],
            },
          ],
        },
      );
      final api = FieldApi(
        serverOrigin('example.org'),
        MockClient((r) async {
          dynamic data;
          if (r.url.path.endsWith('/report-styles')) {
            data = [];
          } else if (r.url.path.endsWith('/document-draft')) {
            data = {
              'audience': audience,
              'style': 'warm',
              'base_version': 3,
              'source_revision': 2,
              'pages': pages,
            };
          } else {
            submitted = jsonDecode(r.body) as Map<String, dynamic>;
            expect(r.headers['Idempotency-Key'], isNotEmpty);
            data = {'id': 'new-report', 'version': 4};
          }
          return http.Response(
            jsonEncode(data),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      api.userId = 'synthetic-employee';
      await tester.pumpWidget(
        MaterialApp(
          home: ReportEditor(
            api: api,
            sessionId: 'synthetic-session',
            audience: audience,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.text('1 / $count 页'), findsOneWidget);
      final title = find.byType(TextField).first;
      await tester.enterText(title, '核对后的第一页');
      for (var i = 1; i < count; i++) {
        await tester.tap(find.text('下一页'));
        await tester.pumpAndSettle();
      }
      expect(find.text('$count / $count 页'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '核对后的末页');
      await tester.tap(find.text('保存全部页面为新版本'));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        });
      }
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(submitted?['style'], 'warm');
      expect(submitted?['base_version'], 3);
      final saved = submitted!['pages'] as List;
      expect(saved.length, count);
      expect(saved.first['title'], '核对后的第一页');
      expect(saved.last['title'], '核对后的末页');
      expect(saved[1]['blocks'][0]['rows'][0][0], '原始1');
      await tester.pumpWidget(const SizedBox());
      temp.deleteSync(recursive: true);
    });
  }
}
