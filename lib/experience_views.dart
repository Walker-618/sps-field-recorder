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
  Widget pMeetingCard(dynamic s) {
    final st = s['status']?.toString() ?? 'archived';
    final clientDoc = s['client_doc'] as Map?;
    final advisorDoc = s['advisor_doc'] as Map?;
    final isProcessing = [
      'transcribing',
      'organizing',
      'analyzing',
      'processing',
      'archived',
    ].contains(st);

    Widget bookPill({
      required String title,
      required Map? doc,
      required bool isClient,
    }) {
      final ready = doc != null;
      final bg = ready
          ? (isClient ? const Color(0xff1c2430) : const Color(0xff2b394a))
          : const Color(0xfff4f5f7);
      final fg = ready ? const Color(0xffe2c892) : muted;
      final textColor = ready ? Colors.white : const Color(0xff6b7788);
      final sub = ready
          ? (isClient
                ? 'V${doc['version']} · ${_styleLabel(doc['style'])}'
                : 'V${doc['version']} 已就绪')
          : isProcessing
          ? '生成中…'
          : st == 'insufficient'
          ? '待补充'
          : '待生成';
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(11),
            border: ready ? null : Border.all(color: rule),
          ),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 24,
                decoration: BoxDecoration(
                  color: ready
                      ? (isClient
                            ? const Color(0xffc29b53)
                            : const Color(0xff7fa2c6))
                      : const Color(0xffcdd4de),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: fg,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                ready ? CupertinoIcons.book_fill : CupertinoIcons.book,
                size: 13,
                color: fg,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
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
                    width: 40,
                    height: 44,
                    decoration: BoxDecoration(
                      color: raised,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      CupertinoIcons.waveform,
                      color: gold,
                      size: 20,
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
                        const SizedBox(height: 2),
                        pText(
                          '${pDay(s['created_at'], at: true)}${s['duration_seconds'] == null ? '' : ' · ${time((s['duration_seconds'] as num).toInt())}'}',
                          size: 11,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                  pStateBadge(st),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                s['summary']?.toString().isNotEmpty == true
                    ? s['summary'].toString()
                    : '原音已归档，等待整理本次主要议题。',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5, height: 1.6, color: navy),
              ),
              const SizedBox(height: 13),
              // 双书成果一目了然：客户建议书 + 销售顾问复盘
              Row(
                children: [
                  bookPill(title: '客户建议书', doc: clientDoc, isClient: true),
                  const SizedBox(width: 8),
                  bookPill(title: '顾问复盘', doc: advisorDoc, isClient: false),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget pSummaryOutline(
    Map s,
    Map slots,
    Map client,
    Map advisor,
    Map analysis,
  ) {
    final sections = analysis['sections'] as Map? ?? {};
    String brief(String raw, {int max = 46}) {
      final clean = raw
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceFirst(RegExp(r'^[0-9]+[.、)\s]+'), '')
          .trim();
      if (clean.length <= max) return clean;
      return '${clean.substring(0, max)}…';
    }

    List<String> takeTexts(String key, {int limit = 2, int max = 48}) =>
        (sections[key] as List? ?? [])
            .map((e) => (e as Map?)?['text']?.toString().trim() ?? '')
            .where((t) => t.isNotEmpty)
            .map((t) => brief(t, max: max))
            .toSet()
            .take(limit)
            .toList();

    final goals = (slots['核心目标']?.toString() ?? '')
        .split(RegExp(r'\s*[·、；;]\s*'))
        .where((v) => v.isNotEmpty && v != '待确认')
        .take(4)
        .toList();

    // 1. 一句话核心定调
    final verdictHeadline =
        (advisor['director_verdict'] as Map?)?['headline']?.toString().trim() ??
        '';
    final rawSummary = s['summary']?.toString().trim() ?? '';
    final leadText = verdictHeadline.isNotEmpty
        ? brief(verdictHeadline, max: 66)
        : rawSummary.isNotEmpty
        ? brief(rawSummary, max: 66)
        : takeTexts('purpose', limit: 1, max: 66).firstOrNull ?? '';

    // 2. 客户画像与核心诉求（键值对胶囊，精炼不啰嗦）
    final profilePairs = <(String, String)>[];
    for (final k in ['核心目标', '家庭结构', '资金安排', '时间窗口', '职业背景']) {
      final v = slots[k]?.toString().trim() ?? '';
      if (v.isNotEmpty && v != '待确认' && v != '待核实') {
        profilePairs.add((k, brief(v, max: 36)));
      }
      if (profilePairs.length >= 3) break;
    }
    if (profilePairs.isEmpty) {
      for (final t in takeTexts('facts', limit: 2, max: 40)) {
        profilePairs.add(('现状', t));
      }
      for (final t in takeTexts('needs', limit: 2, max: 40)) {
        profilePairs.add(('诉求', t));
      }
    }

    // 3. 关键共识与客户顾虑（至多 3 条）
    final focusPoints = <String>[];
    for (final item in (client['priorities'] as List? ?? []).take(2)) {
      final t = item['title']?.toString().trim() ?? '';
      final d = item['detail']?.toString().trim() ?? '';
      if (t.isNotEmpty) {
        focusPoints.add(d.isNotEmpty ? '$t · ${brief(d, max: 28)}' : brief(t));
      }
    }
    if (focusPoints.length < 3) {
      focusPoints.addAll(
        takeTexts('questions', limit: 3 - focusPoints.length, max: 42),
      );
    }
    if (focusPoints.length < 3) {
      focusPoints.addAll(
        takeTexts('risks', limit: 3 - focusPoints.length, max: 42),
      );
    }

    // 4. 顾问跟进与动作提醒（至多 3 条，直击签单推进）
    final actionPoints = <String>[];
    final clientActions = slots['__client_actions']?.toString().trim() ?? '';
    if (clientActions.isNotEmpty) {
      for (final part in clientActions
          .split(RegExp(r'[\n；;]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .take(2)) {
        actionPoints.add(brief(part, max: 42));
      }
    }
    if (actionPoints.length < 2) {
      actionPoints.addAll(
        takeTexts('actions', limit: 2 - actionPoints.length, max: 42),
      );
    }
    for (final item in (advisor['coaching_improve'] as List? ?? []).take(1)) {
      final t = item['title']?.toString().trim() ?? '';
      if (t.isNotEmpty) actionPoints.add('补位 · ${brief(t, max: 36)}');
    }
    if (actionPoints.length < 3) {
      actionPoints.addAll(
        takeTexts('review', limit: 3 - actionPoints.length, max: 42),
      );
    }

    Widget sectionCard({
      required String title,
      required IconData icon,
      required Color accent,
      required Color bg,
      required List<Widget> children,
    }) => Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: .16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 14, color: accent),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: pText(
                  title,
                  size: 14.5,
                  weight: FontWeight.w700,
                  color: navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          ...children,
        ],
      ),
    );

    if (leadText.isEmpty &&
        profilePairs.isEmpty &&
        focusPoints.isEmpty &&
        actionPoints.isEmpty) {
      return pEmpty('AI 总结生成中', '会谈整理完成后，这里将呈现精炼版客户洞察与顾问行动提醒。');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 卡片 1：一句话定调 + 议题胶囊（暖象牙金高亮卡）
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          decoration: BoxDecoration(
            color: const Color(0xfffbf8f1),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xffe7dcc3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 3,
                    height: 14,
                    decoration: BoxDecoration(
                      color: const Color(0xff966d2a),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 7),
                  pText(
                    '核心定调',
                    size: 12,
                    color: const Color(0xff966d2a),
                    weight: FontWeight.w700,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              pText(
                leadText.isEmpty ? '本次会谈已完成初步整理，核心结论如下。' : leadText,
                size: 15,
                weight: FontWeight.w600,
                height: 1.55,
              ),
              if (goals.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final g in goals)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xffe2d6bc)),
                        ),
                        child: pText(
                          g,
                          size: 11,
                          color: const Color(0xff6b5224),
                          weight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        // 卡片 2：客户现状与核心诉求
        if (profilePairs.isNotEmpty)
          sectionCard(
            title: '客户现状与诉求',
            icon: CupertinoIcons.person_crop_rectangle,
            accent: const Color(0xff2c5d8a),
            bg: Colors.white,
            children: [
              for (var i = 0; i < profilePairs.length; i++) ...[
                if (i > 0)
                  const Divider(height: 14, color: Color(0xffedf1f6)),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xffeef4fa),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: pText(
                        profilePairs[i].$1,
                        size: 11,
                        color: const Color(0xff2c5d8a),
                        weight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: pText(
                        profilePairs[i].$2,
                        size: 13.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        // 卡片 3：关键焦点与顾虑
        if (focusPoints.isNotEmpty)
          sectionCard(
            title: '关键焦点与顾虑',
            icon: CupertinoIcons.chat_bubble_2,
            accent: const Color(0xff227965),
            bg: Colors.white,
            children: [
              for (var i = 0; i < focusPoints.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 7),
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Color(0xff227965),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: pText(focusPoints[i], size: 13.5, height: 1.55),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        // 卡片 4：顾问行动提醒
        if (actionPoints.isNotEmpty)
          sectionCard(
            title: '顾问行动提醒',
            icon: CupertinoIcons.checkmark_shield,
            accent: const Color(0xffb56224),
            bg: const Color(0xfffffaf5),
            children: [
              for (var i = 0; i < actionPoints.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          CupertinoIcons.arrow_right_circle_fill,
                          size: 15,
                          color: Color(0xffb56224),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: pText(
                          actionPoints[i],
                          size: 13.5,
                          height: 1.55,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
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
