import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sps_mobile/timed_notice.dart';

void main() {
  testWidgets('顶部提示十秒消失，新消息重新计时且可以手动关闭', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TimedNotice('消息一'))),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('消息一'), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TimedNotice('消息二'))),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('消息二'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭提示'));
    await tester.pump();
    expect(find.text('消息二'), findsNothing);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TimedNotice('消息三'))),
    );
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('消息三'), findsNothing);
  });
}
