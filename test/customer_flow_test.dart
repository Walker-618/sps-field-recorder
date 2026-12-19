import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sps_mobile/api.dart';
import 'package:sps_mobile/main.dart';

void main() {
  FieldApi fake({List<Map<String, dynamic>> tasks = const []}) {
    var pinned = false;
    Map<String, dynamic> customer(String id) => {
      'id': id,
      'alias': id == 'client-a' ? '测试甲' : '测试乙',
      'stage': '需求沟通',
      'profile_jsonb': {'goal': '核对家庭安排'},
      'tags': ['家庭规划'],
      'revision': 1,
      'pinned_at': id == 'client-a' && pinned ? '2026-12-18T12:00:00Z' : null,
    };
    return FieldApi(
      serverOrigin('example.org'),
      MockClient((r) async {
        dynamic result;
        if (r.url.path.endsWith('/pin')) {
          pinned = jsonDecode(r.body)['pinned'] == true;
          result = {'ok': true};
        } else if (r.url.path.endsWith('/me')) {
          result = {
            'id': 'employee-a',
            'login': 'staff-test',
            'name': '合成顾问',
            'role': 'advisor',
            'permissions': [],
          };
        } else if (r.url.path.endsWith('/customers')) {
          result = [customer('client-a'), customer('client-b')];
        } else if (r.url.path.endsWith('/client-a') ||
            r.url.path.endsWith('/client-b')) {
          result = customer(r.url.path.split('/').last);
        } else if (r.url.path.endsWith('/tasks/today')) {
          result = {'date': '2026-12-18', 'items': tasks};
        } else if (r.url.path.endsWith('/timeline')) {
          result = {'sessions': [], 'proposals': []};
        } else if (r.url.path.endsWith('/tasks')) {
          result =
              r.url.queryParameters.containsKey('cid') ||
                  r.url.queryParameters['status'] == 'done'
              ? []
              : tasks;
        } else if (r.url.path.endsWith('/followups') ||
            r.url.path.endsWith('/sessions')) {
          result = [];
        } else {
          throw StateError('Unexpected request ${r.url}');
        }
        return http.Response(
          jsonEncode(result),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
      initialToken: 'synthetic',
    );
  }

  Future<void> nav(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('orbis-navigation')),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('工作台仅待处理和开始会谈，三栏顺序与选客约束正确', (tester) async {
    await tester.pumpWidget(FieldApp(autoRestore: false, initialApi: fake()));
    await tester.pumpAndSettle();
    final navigation = find.byKey(const ValueKey('orbis-navigation'));
    expect(
      find.descendant(of: navigation, matching: find.text('客户')),
      findsOneWidget,
    );
    expect(
      tester.getCenter(find.byKey(const ValueKey('nav-customers'))).dx,
      lessThan(tester.getCenter(find.byKey(const ValueKey('nav-home'))).dx),
    );
    expect(
      tester.getCenter(find.byKey(const ValueKey('nav-home'))).dx,
      lessThan(tester.getCenter(find.byKey(const ValueKey('nav-reports'))).dx),
    );
    expect(find.text('安排都处理好了'), findsOneWidget);
    expect(find.text('记录跟进'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('开始会谈'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('开始会谈'));
    await tester.pumpAndSettle();
    expect(find.text('选择客户'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '确认客户，进入准备'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('测试乙'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认客户，进入准备'));
    await tester.pumpAndSettle();
    expect(find.text('测试乙'), findsOneWidget);
    expect(find.byKey(const ValueKey('orbis-navigation')), findsNothing);
    expect(find.text('已取得本次录音与存档同意'), findsOneWidget);
  });
  testWidgets('客户内跟进直接带当前客户且空白草稿不串客', (tester) async {
    await tester.pumpWidget(FieldApp(autoRestore: false, initialApi: fake()));
    await tester.pumpAndSettle();
    await nav(tester, '客户');
    await tester.tap(find.text('测试甲'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('orbis-navigation')), findsNothing);
    await tester.scrollUntilVisible(
      find.text('记录跟进'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('记录跟进'));
    await tester.pumpAndSettle();
    expect(find.text('选择跟进客户'), findsNothing);
    expect(find.text('客户跟进'), findsOneWidget);
    expect(find.text('测试甲'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('沟通内容')))
          .controller!
          .text,
      isEmpty,
    );
  });
  testWidgets('客户开始会谈直达准备，置顶在顶部并与列表同步', (tester) async {
    await tester.pumpWidget(FieldApp(autoRestore: false, initialApi: fake()));
    await tester.pumpAndSettle();
    await nav(tester, '客户');
    await tester.tap(find.text('测试甲'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('置顶客户'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消置顶'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('开始会谈'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('开始会谈'));
    await tester.pumpAndSettle();
    expect(find.text('测试甲'), findsOneWidget);
    expect(find.text('选择客户'), findsNothing);
    expect(find.text('更换客户'), findsNothing);
    expect(find.byKey(const ValueKey('orbis-navigation')), findsNothing);
  });
  testWidgets('工作台事项显示真实来源，进入不自动完成', (tester) async {
    await tester.pumpWidget(
      FieldApp(
        autoRestore: false,
        initialApi: fake(
          tasks: [
            {
              'id': 'task-1',
              'customer_id': 'client-b',
              'customer_name': '测试乙',
              'content': '今天核对资料',
              'due_date': '2026-12-18',
              'status': 'open',
              'source_body': '上次沟通约好今天核对',
              'revision': 1,
            },
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('今天核对资料'));
    await tester.tap(find.text('今天核对资料'));
    await tester.pumpAndSettle();
    expect(find.text('上次沟通约好今天核对'), findsOneWidget);
    expect(find.text('标记已完成'), findsOneWidget);
    expect(find.byKey(const ValueKey('orbis-navigation')), findsNothing);
  });
  testWidgets('客户详情操作常驻底部，空电话提示与跟进快速返回草稿恢复', (tester) async {
    tester.view.physicalSize = const Size(414, 896);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(FieldApp(autoRestore: false, initialApi: fake()));
    await tester.pumpAndSettle();
    await nav(tester, '客户');
    await tester.tap(find.text('测试甲'));
    await tester.pumpAndSettle();
    final before = tester.getCenter(find.text('记录跟进')).dy;
    await tester.drag(find.byType(ListView).first, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('记录跟进')).dy, before);
    await tester.drag(find.byType(ListView).first, const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('电话'));
    await tester.pumpAndSettle();
    expect(find.text('尚未填写电话号码'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录跟进'));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('沟通内容')), '本客户未提交的跟进内容');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('草稿已自动保存'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('提交跟进记录')).dy, lessThan(596));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    final submitBefore = tester.getCenter(find.text('提交跟进记录')).dy;
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('提交跟进记录')).dy, submitBefore);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录跟进'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('沟通内容')))
          .controller!
          .text,
      '本客户未提交的跟进内容',
    );
    await tester.pumpWidget(const SizedBox());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
