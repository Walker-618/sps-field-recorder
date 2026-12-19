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
  Widget pAnalysisSections(Map analysis) {
    final sections = analysis['sections'] as Map? ?? {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in const {
          'purpose': '本次主题与目标',
          'facts': '已知情况与条件',
          'needs': '需求与优先级',
          'questions': '客户问题与回应',
          'options': '可选方向与取舍',
          'risks': '限制、风险与待核实',
          'actions': '下一步行动',
          'review': '顾问复盘与改进',
        }.entries)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pText(entry.value, size: 17, weight: FontWeight.w700),
                const SizedBox(height: 10),
                if ((sections[entry.key] as List? ?? []).isEmpty)
                  pText('本次尚无足够依据，待补充确认。', size: 13, color: muted),
                for (final item in sections[entry.key] as List? ?? []) ...[
                  pText(item['text'].toString(), size: 14, height: 1.9),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final i in item['source_indices'] as List? ?? [])
                        TextButton(
                          onPressed: () {
                            change(() => sessionTab = 2);
                          },
                          child: Text(
                            '原文第${(i as num).toInt() + 1}段',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
