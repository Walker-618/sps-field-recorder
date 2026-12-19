// Opt-in widget rendering for visual comparison. All people/data are synthetic.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sps_mobile/api.dart';
import 'package:sps_mobile/main.dart';

void main() {
  testWidgets('导出实际Flutter组件，用于逐屏核对已确认原型', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(414, 896);
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    final font = Platform.environment['ORBIS_VISUAL_FONT'];
    if (font != null) {
      final bytes = File(font).readAsBytesSync();
      for (final name in [
        '.SF Pro Text',
        'PingFang SC',
        'Roboto',
        'Noto Sans SC',
      ]) {
        await (FontLoader(
          name,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    }
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
          rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
        ))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    const day = '2026-12-18';
    const customer = {
      'id': 'client-a',
      'alias': '测试甲',
      'stage': '方案沟通',
      'grade': 'focus',
      'tags': ['香港身份', '子女教育'],
      'revision': 1,
      'profile_jsonb': {
        'goal': '希望孩子 2027 年 9 月衔接香港学校。',
        'concern': '先明确入学路径，再决定家庭居住安排。',
        'budget': '家庭年度预算尚待共同确认。',
        'family': '夫妻及两名孩子（6 / 10岁）',
        'decision': '客户与配偶共同决策',
        'source': '朋友转介绍',
      },
      'next_action': '电话确认入学时间窗口',
      'last_followup_at': '2026-12-16T14:20:00+08:00',
    };
    final customers = [
      customer,
      {
        ...customer,
        'id': 'client-b',
        'alias': '测试乙',
        'stage': '需求沟通',
        'tags': ['家庭规划', '身份安排'],
        'next_action': '核对家庭资料清单',
      },
      {
        ...customer,
        'id': 'client-c',
        'alias': '测试丙',
        'grade': null,
        'stage': '初次接触',
        'tags': ['教育规划', '初次咨询'],
        'next_action': '确认首次沟通的问题清单',
      },
    ];
    final tasks = [
      for (var i = 0; i < 3; i++)
        {
          'id': 'task-$i',
          'customer_id': customers[i]['id'],
          'customer_name': customers[i]['alias'],
          'content': ['电话确认入学时间窗口', '核对家庭资料清单', '确认首次沟通的问题清单'][i],
          'due_date': day,
          'due_time': ['14:30', '16:00', '18:00'][i],
          'status': 'open',
          'revision': 1,
          'source_followup_id': 'followup-$i',
          'source_created_at': '2026-12-${16 - i}T14:20:00+08:00',
          'source_channel': i == 2 ? '微信' : '电话',
        },
    ];
    final meetings = [
      {
        'id': 'meeting-a',
        'customer_id': 'client-a',
        'alias': '测试甲',
        'created_at': '2026-12-15T16:40:00+08:00',
        'status': 'ready',
        'duration_seconds': 2435,
        'summary': '子女入学衔接 · 家庭居住安排 · 预算与决策时间',
        'revision': 2,
        'mime_type': 'audio/mp4',
        'slots_jsonb': {
          '核心目标': '子女入学衔接 · 家庭居住安排 · 预算与决策时间',
          '__client_actions': '确认教育阶段与入学时间，邀请共同决策人参与。',
          '__advisor_notes': '区分客户口述与已核实资料。',
          '__report_blocks': {
            'client': {
              'priorities': [
                {'title': '优先明确家庭时间安排', 'detail': '先讨论实际安排，再比较路径。'},
              ],
            },
            'advisor': {
              'coaching_keep': [
                {'title': '做得好的一面', 'detail': '围绕客户关心的时间安排提问。'},
              ],
              'coaching_improve': [
                {'title': '待改进的一面', 'detail': '进一步确认预算与共同决策人。'},
              ],
              'follow_questions': [
                {'title': '下次应该谈什么', 'detail': '确认阶段、时间和所缺资料。'},
              ],
            },
          },
        },
        'transcript_jsonb': [
          {'speaker': '合成顾问', 'text': '我们先确认孩子目前的教育阶段。', 'start_ms': 0},
          {'speaker': '测试甲', 'text': '希望先了解入学时间。', 'start_ms': 44000},
        ],
      },
    ];
    final api = FieldApi(
      serverOrigin('example.invalid'),
      MockClient((r) async {
        dynamic value;
        final p = r.url.path;
        if (p.endsWith('/me')) {
          value = {
            'id': 'synthetic-employee',
            'name': '销售顾问',
            'login': 'staff-test',
            'role': 'advisor',
            'permissions': [],
          };
        } else if (p.endsWith('/stats')) {
          value = {
            'customers': 3,
            'meetings': 3,
            'total_bytes': 82000000,
            'audio_bytes': 56000000,
            'document_bytes': 26000000,
            'storage_complete': true,
          };
        } else if (p.endsWith('/tasks/today')) {
          value = {'date': day, 'items': tasks};
        } else if (p.endsWith('/timeline')) {
          value = {'sessions': meetings, 'proposals': [], 'documents': []};
        } else if (p.endsWith('/followups')) {
          value = [
            {
              'id': 'followup-a',
              'body': '已讨论教育与家庭居住安排，约定再次确认时间窗口。',
              'channel': '电话',
              'author': '合成顾问',
              'created_at': '2026-12-16T14:20:00+08:00',
              'next_action': '电话确认入学时间窗口',
            },
          ];
        } else if (p.endsWith('/documents')) {
          value = [];
        } else if (p.endsWith('/customers')) {
          value = customers;
        } else if (p.endsWith('/client-a')) {
          value = customer;
        } else if (p.endsWith('/sessions')) {
          value = meetings;
        } else if (p.endsWith('/meeting-a')) {
          value = meetings.first;
        } else if (p.endsWith('/tasks')) {
          value = r.url.queryParameters['status'] == 'done'
              ? []
              : r.url.queryParameters.containsKey('cid')
              ? [tasks.first]
              : tasks;
        } else {
          throw StateError('Unexpected synthetic request $p');
        }
        return http.Response(
          jsonEncode(value),
          200,
          headers: {'content-type': 'application/json;charset=utf-8'},
        );
      }),
      initialToken: 'synthetic-token',
      advisorName: '销售顾问',
    );
    const boundary = ValueKey('actual-flutter-screen');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: FieldApp(autoRestore: false, initialApi: api),
      ),
    );
    await tester.pumpAndSettle();
    final directory = Directory(
      const String.fromEnvironment(
        'ORBIS_VISUAL_OUT',
        defaultValue: 'build/ui-captures',
      ),
    )..createSync(recursive: true);
    Future<void> shot(String name) async {
      await tester.pump();
      final frame = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundary),
      );
      await tester.runAsync(() async {
        final image = await frame.toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${directory.path}/$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    await shot('home');
    await tester.tap(find.text('电话确认入学时间窗口').first);
    await tester.pumpAndSettle();
    await shot('task');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始会谈'));
    await tester.pumpAndSettle();
    await shot('customer-picker');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-customers')));
    await tester.pumpAndSettle();
    await shot('customers');
    await tester.tap(find.text('测试甲').first);
    await tester.pumpAndSettle();
    await shot('customer');
    await tester.tap(find.text('安排'));
    await tester.pumpAndSettle();
    await shot('arrangement');
    await tester.tap(find.text('暂存并关闭'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('记录跟进'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('记录跟进'));
    await tester.pumpAndSettle();
    await shot('followup');
    await tester.tap(find.byKey(const ValueKey('沟通内容')));
    await tester.pumpAndSettle();
    await shot('dictation');
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('开始会谈'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('开始会谈'));
    await tester.pumpAndSettle();
    await shot('prepare');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-reports')));
    await tester.pumpAndSettle();
    await shot('meetings');
    await tester.tap(find.text('测试甲').first);
    await tester.pumpAndSettle();
    await shot('meeting');
    await tester.tap(find.text('原音文本'));
    await tester.pumpAndSettle();
    await shot('transcript');
    await tester.tap(find.byKey(const ValueKey('book-client')));
    await tester.pumpAndSettle();
    await shot('documents');
    Navigator.of(tester.element(find.byType(FieldShell))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-home')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('员工账号'));
    await tester.pumpAndSettle();
    await shot('account');
    final dynamic state = tester.state(find.byType(FieldShell));
    state.change(() {
      state.page = 'record';
      state.recording = true;
      state.clipCustomer = 'client-a';
      state.seconds = 98;
      state.recordLevel = .55;
      state.clipMarks = <int>[24, 70];
    });
    await tester.pumpAndSettle();
    await shot('recording');
    state.change(() {
      state.recording = false;
      state.page = 'home';
    });

    await tester.pumpWidget(const SizedBox());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
  }, skip: !const bool.fromEnvironment('ORBIS_VISUAL_EXPORT'));
}
