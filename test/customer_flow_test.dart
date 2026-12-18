import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sps_mobile/api.dart';
import 'package:sps_mobile/main.dart';

void main() {
  FieldApi fake({
    List<Map<String, dynamic>> tasks = const [],
    bool withReports = false,
  }) => FieldApi(
    serverOrigin('example.org'),
    MockClient((r) async {
      dynamic result;
      if (r.url.path.endsWith('/customers')) {
        result = [
          {'id': 'client-a', 'alias': '测试甲'},
          {'id': 'client-b', 'alias': '测试乙'},
        ];
      } else if (r.url.path.endsWith('/tasks/today')) {
        result = {'date': '2026-12-18', 'items': tasks};
      } else if (r.url.path.endsWith('/timeline')) {
        result = {
          'sessions': [],
          'proposals': withReports && r.url.path.contains('/client-a/')
              ? [
                  {'id': 'report-a', 'version': 1, 'theme': 'private-bank'},
                ]
              : [],
        };
      } else if (r.url.path.endsWith('/followups') ||
          r.url.path.endsWith('/tasks')) {
        result = [];
      } else {
        throw StateError('Unexpected request ${r.url.path}');
      }
      return http.Response(
        jsonEncode(result),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
    initialToken: 'synthetic',
  );

  testWidgets('今日没有安排时不混入客户记录，开始会谈必须明确选客', (tester) async {
    await tester.pumpWidget(FieldApp(autoRestore: false, initialApi: fake()));
    await tester.pumpAndSettle();
    expect(find.text('今天暂无待处理事项'), findsOneWidget);
    await tester.tap(find.text('开始会谈'));
    await tester.pumpAndSettle();
    expect(find.text('选择会谈客户'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '进入会谈准备'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('测试乙'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进入会谈准备'));
    await tester.pumpAndSettle();
    expect(find.text('测试乙'), findsOneWidget);
    expect(find.text('已取得录音与存档同意'), findsOneWidget);
  });

  testWidgets('记录跟进也先选客户并带入所选对象，不预填别的客户', (tester) async {
    await tester.pumpWidget(FieldApp(autoRestore: false, initialApi: fake()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录跟进'));
    await tester.pumpAndSettle();
    expect(find.text('选择跟进客户'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '记录这位客户的跟进'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('测试甲'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录这位客户的跟进'));
    await tester.pumpAndSettle();
    expect(find.text('新增跟进'), findsOneWidget);
    expect(find.text('测试甲'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, '跟进内容'))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('从甲客户切换到乙会谈后，方案页不会残留甲的文件', (tester) async {
    await tester.pumpWidget(
      FieldApp(autoRestore: false, initialApi: fake(withReports: true)),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('客户'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试甲'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客户方案'));
    await tester.pumpAndSettle();
    expect(find.text('测试甲 · V1'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('今日'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始会谈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试乙'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进入会谈准备'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('方案'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('测试甲 · V1'), findsNothing);
    expect(find.text('此客户暂无方案'), findsOneWidget);
  });

  testWidgets('今日事项显示接口给出的客户与来源，进入不会自动完成', (tester) async {
    await tester.pumpWidget(
      FieldApp(
        autoRestore: false,
        initialApi: fake(
          tasks: [
            {
              'id': 'task-1',
              'customer_id': 'client-b',
              'customer_name': '测试乙',
              'content': '今日核对资料',
              'due_date': '2026-12-18',
              'status': 'open',
              'source_body': '上次沟通约好今天核对',
            },
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('今日核对资料'), findsOneWidget);
    expect(find.text('今天暂无待处理事项'), findsNothing);
    await tester.tap(find.text('今日核对资料'));
    await tester.pumpAndSettle();
    expect(find.text('上次沟通约好今天核对'), findsOneWidget);
    expect(find.text('标记已完成'), findsOneWidget);
  });
}
