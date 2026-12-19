part of 'main.dart';

extension _ExperienceViews on _FieldShellState {
  Widget pStateBadge(dynamic raw) {
    final name = raw?.toString() ?? 'archived';
    final active = [
      'processing',
      'transcribing',
      'organizing',
      'analyzing',
    ].contains(name);
    final warning = [
      'insufficient',
      'analysis_failed',
      'awaiting_services',
    ].contains(name);
    final color = name == 'ready'
        ? const Color(0xff227965)
        : warning
        ? const Color(0xffa16b28)
        : gold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active
                ? CupertinoIcons.arrow_2_circlepath
                : name == 'ready'
                ? CupertinoIcons.checkmark_seal
                : warning
                ? CupertinoIcons.exclamationmark_circle
                : CupertinoIcons.clock,
            color: color,
            size: 14,
          ),
          const SizedBox(width: 5),
          Text(
            status(name),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget pCustomerCard(dynamic c) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(
        color: c['pinned_at'] != null
            ? gold.withValues(alpha: .3)
            : rule.withValues(alpha: .5),
      ),
      borderRadius: BorderRadius.circular(22),
    ),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pAvatar(c['alias'].toString()),
          const SizedBox(width: 13),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: busy
                  ? null
                  : () => run(() => openCustomer(c['id'].toString())),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: pText(
                          c['alias'].toString(),
                          size: 20,
                          weight: FontWeight.w700,
                        ),
                      ),
                      if (c['grade'] == 'focus')
                        const Icon(
                          CupertinoIcons.bookmark_fill,
                          size: 17,
                          color: gold,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  pBadge(c['stage']?.toString() ?? '初次接触'),
                  const SizedBox(height: 9),
                  if ((c['tags'] as List? ?? []).isNotEmpty)
                    pText(
                      (c['tags'] as List).join(' · '),
                      size: 12,
                      color: muted,
                    ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: cream,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          CupertinoIcons.arrow_right_circle,
                          size: 16,
                          color: gold,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            c['next_action']?.toString().isNotEmpty == true
                                ? c['next_action'].toString()
                                : '下一步尚待安排',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  pText(
                    c['last_followup_at'] == null
                        ? '暂无跟进记录'
                        : '最近跟进 · ${pDay(c['last_followup_at'], at: true)}',
                    size: 11,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: c['pinned_at'] == null ? '置顶客户' : '取消置顶',
            onPressed: busy
                ? null
                : () => run(
                    () => orbisPin(c['id'].toString(), c['pinned_at'] == null),
                  ),
            style: IconButton.styleFrom(
              backgroundColor: c['pinned_at'] != null ? raised : cream,
            ),
            icon: Icon(
              c['pinned_at'] == null
                  ? Icons.vertical_align_top_rounded
                  : Icons.vertical_align_top_rounded,
              size: 19,
              color: c['pinned_at'] == null ? muted : gold,
            ),
          ),
        ],
      ),
    ),
  );
  Widget pMeetingCard(dynamic s) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: rule.withValues(alpha: .6)),
      borderRadius: BorderRadius.circular(22),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: busy ? null : () => run(() => openSession(s['id'].toString())),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 46,
                  decoration: BoxDecoration(
                    color: raised,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    CupertinoIcons.waveform,
                    color: gold,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      pText(
                        s['alias'].toString(),
                        size: 18,
                        weight: FontWeight.w700,
                      ),
                      const SizedBox(height: 3),
                      pText(
                        pDay(s['created_at'], at: true),
                        size: 11,
                        color: muted,
                      ),
                    ],
                  ),
                ),
                pStateBadge(s['status']),
              ],
            ),
            const SizedBox(height: 15),
            Text(
              s['summary']?.toString().isNotEmpty == true
                  ? s['summary'].toString()
                  : '原音已归档，等待整理本次主要议题。',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, height: 1.7, color: navy),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(CupertinoIcons.clock, size: 13, color: muted),
                const SizedBox(width: 5),
                pText(
                  s['duration_seconds'] == null
                      ? '时长待识别'
                      : time((s['duration_seconds'] as num).toInt()),
                  size: 11,
                  color: muted,
                ),
                const Spacer(),
                pText(
                  s['status'] == 'insufficient' ? '核对后补充或删除重录' : '查看会谈详情',
                  size: 11,
                  color: s['status'] == 'insufficient'
                      ? const Color(0xffa16b28)
                      : gold,
                ),
                const SizedBox(width: 5),
                const Icon(CupertinoIcons.chevron_right, size: 13, color: gold),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  Widget pSummaryOutline(
    Map s,
    Map slots,
    Map client,
    Map advisor,
    Map analysis,
  ) {
    final sections = analysis['sections'] as Map? ?? {};
    List<String> takeTexts(String key, {int limit = 3}) =>
        (sections[key] as List? ?? [])
            .map((e) => (e as Map?)?['text']?.toString().trim() ?? '')
            .where((t) => t.isNotEmpty)
            .take(limit)
            .toList();

    // 1. 本次沟通摘要
    final summaryText = (s['summary']?.toString().trim().isNotEmpty == true)
        ? s['summary'].toString().trim()
        : takeTexts('purpose', limit: 2).join('\n');

    // 2. 客户情况与核心诉求
    final profileLines = <String>[];
    for (final k in ['家庭结构', '职业背景', '核心目标', '资金安排', '时间窗口']) {
      final v = slots[k]?.toString().trim() ?? '';
      if (v.isNotEmpty && v != '待确认' && v != '待核实') {
        profileLines.add('$k：$v');
      }
    }
    if (profileLines.isEmpty) {
      profileLines.addAll(takeTexts('facts', limit: 2));
      profileLines.addAll(takeTexts('needs', limit: 2));
    }

    // 3. 关键结论与客户关切
    final conclusionLines = <String>[];
    for (final item in (client['priorities'] as List? ?? []).take(3)) {
      final t = item['title']?.toString().trim() ?? '';
      final d = item['detail']?.toString().trim() ?? '';
      if (t.isNotEmpty || d.isNotEmpty) {
        conclusionLines.add(t.isNotEmpty && d.isNotEmpty ? '$t：$d' : '$t$d');
      }
    }
    if (conclusionLines.isEmpty) {
      conclusionLines.addAll(takeTexts('questions', limit: 2));
      conclusionLines.addAll(takeTexts('options', limit: 2));
    }

    // 4. 销售行动提醒
    final reminderLines = <String>[];
    final verdict = advisor['director_verdict'] as Map?;
    if (verdict?['headline']?.toString().trim().isNotEmpty == true) {
      reminderLines.add('核心定调：${verdict!['headline']}');
    }
    final actions = slots['__client_actions']?.toString().trim() ?? '';
    if (actions.isNotEmpty) {
      reminderLines.add(actions);
    } else {
      reminderLines.addAll(takeTexts('actions', limit: 3));
    }
    final risks = takeTexts('risks', limit: 2);
    if (risks.isNotEmpty) {
      reminderLines.add('风险与核实：${risks.join('；')}');
    }

    // 5. 顾问复盘提示
    final reviewLines = <String>[];
    for (final item in (advisor['coaching_keep'] as List? ?? []).take(2)) {
      final t = item['title']?.toString().trim() ?? '';
      final d = item['detail']?.toString().trim() ?? '';
      if (t.isNotEmpty) reviewLines.add('亮点 · $t${d.isNotEmpty ? '：$d' : ''}');
    }
    for (final item in (advisor['coaching_improve'] as List? ?? []).take(2)) {
      final t = item['title']?.toString().trim() ?? '';
      final d = item['detail']?.toString().trim() ?? '';
      if (t.isNotEmpty) reviewLines.add('待补 · $t${d.isNotEmpty ? '：$d' : ''}');
    }
    if (reviewLines.isEmpty) {
      reviewLines.addAll(takeTexts('review', limit: 3));
    }
    if (reviewLines.isEmpty &&
        slots['__advisor_notes']?.toString().trim().isNotEmpty == true) {
      reviewLines.add(slots['__advisor_notes'].toString().trim());
    }

    final blocks = [
      (
        '01',
        '核心摘要',
        summaryText.isEmpty ? '原音已归档，整理完成后将自动展示本次沟通核心摘要。' : summaryText,
        gold,
      ),
      (
        '02',
        '客户情况与核心诉求',
        profileLines.isEmpty ? '暂无明确客户画像与条件记录，可结合原音补充。' : profileLines.join('\n'),
        const Color(0xff2c5d8a),
      ),
      (
        '03',
        '关键结论与共识',
        conclusionLines.isEmpty ? '本次沟通关键结论待核对。' : conclusionLines.join('\n'),
        const Color(0xff227965),
      ),
      (
        '04',
        '销售行动提醒',
        reminderLines.isEmpty ? '下一步动作与待核实事项暂未生成。' : reminderLines.join('\n'),
        const Color(0xffc96b28),
      ),
      (
        '05',
        '顾问复盘提示',
        reviewLines.isEmpty ? '复盘提示暂未生成，可结合原音核对沟通亮点与待补问题。' : reviewLines.join('\n'),
        const Color(0xff6b5b95),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in blocks)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border(left: BorderSide(color: b.$4, width: 3.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: b.$4.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: pText(
                        b.$1,
                        size: 11,
                        color: b.$4,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: pText(b.$2, size: 16, weight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                pText(b.$3, size: 14, height: 1.8),
              ],
            ),
          ),
        if (s['status'] != 'ready')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: busy
                    ? null
                    : () => run(() async {
                        await api!.analyze(sessionId!);
                        await openSession(sessionId!);
                      }),
                child: const Text('重新整理 / 刷新状态'),
              ),
            ),
          ),
      ],
    );
  }
}
