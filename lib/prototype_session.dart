part of 'main.dart';

extension _PrototypeSession on _FieldShellState {
  Future<void> pDeleteSession() async {
    if (!await confirm(
      '删除本次会谈？',
      '将删除关联原音、原音文本、AI整理、客户建议书和顾问复盘，相关链接失效。客户与独立跟进、待办保留。',
    )) {
      return;
    }
    await run(() async {
      await MeetingAudioPlayer.stop();
      await api!.post('v2/sessions/$sessionId/delete', {});
      sessionData = null;
      sessionId = null;
      documents = [];
      sessionPoll?.cancel();
      if (sessionOrigin == 'client') {
        await loadCustomer();
        page = 'client';
      } else {
        await orbisLoadMeetings();
        page = 'reports';
      }
    });
  }

  /// 清洗说话人标签：彻底去掉历史数据里的“（AI判定，待核对）”等工程后缀
  String pCleanSpeaker(Map turn) {
    final raw = (turn['speaker']?.toString() ?? '').trim();
    final cleaned = raw
        .replaceAll(RegExp(r'[（(][^）)]*(?:AI判定|待核对|AI辅助)[^）)]*[）)]'), '')
        .trim();
    if (cleaned.isNotEmpty && cleaned != '未确认说话人') return cleaned;
    switch (turn['role']?.toString()) {
      case 'client':
        return '客户';
      case 'advisor':
        return '顾问';
      case 'other':
        return '参与者';
      default:
        return '说话人';
    }
  }

  /// 仅在有真实时间戳时返回格式化的时间，否则返回 null（不显示“时间未提供”）
  String? pTurnTimeOrNull(Map turn) => turn['start_ms'] is num
      ? time(((turn['start_ms'] as num) / 1000).floor())
      : null;

  Future<void> pCopyTranscript() async {
    final s = sessionData!;
    final content =
        (((s['slots_jsonb'] as Map?)?['__dialogue'] as List?) ??
                s['transcript_jsonb'] as List? ??
                [])
            .map((t) {
              final turn = t as Map;
              final spk = pCleanSpeaker(turn);
              final ts = pTurnTimeOrNull(turn);
              final prefix = ts != null ? '[$spk] $ts' : '[$spk]';
              return '$prefix\n${turn['text']}';
            })
            .join('\n\n');
    await Clipboard.setData(
      ClipboardData(
        text: '$customerName · ${stamp(s['created_at'])}\n\n$content',
      ),
    );
    if (mounted) change(() => message = '原音文本已复制。');
  }

  Widget _pSpeakerBracket(String speaker) {
    final isAdvisor = speaker.contains('顾问');
    final isClient = speaker.contains('客户');
    final accent = isAdvisor
        ? const Color(0xff2c5d8a)
        : isClient
        ? const Color(0xff966d2a)
        : const Color(0xff64748b);
    final bg = isAdvisor
        ? const Color(0xffeef4fa)
        : isClient
        ? const Color(0xfffaf5ea)
        : const Color(0xfff3f5f8);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: accent.withValues(alpha: .55), width: 1),
      ),
      child: Text(
        '[ $speaker ]',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: accent,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget prototypeSession() {
    final s = sessionData!, slots = s['slots_jsonb'] as Map? ?? {};
    final blocks = slots['__report_blocks'] as Map? ?? {},
        client = blocks['client'] as Map? ?? {},
        advisor = blocks['advisor'] as Map? ?? {};
    final turns =
        slots['__dialogue'] as List? ?? s['transcript_jsonb'] as List? ?? [];
    final analysis = slots['__analysis'] as Map? ?? {};
    final activeTab = sessionTab > 1 ? 0 : sessionTab;

    return list([
      const SizedBox(height: 6),
      // 紧凑头部：客户名 + 状态徽章 + 时间时长
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: pTitle(customerName)),
          const SizedBox(width: 8),
          pStateBadge(s['status']),
        ],
      ),
      const SizedBox(height: 5),
      pText(
        '${stamp(s['created_at'])}${s['duration_seconds'] == null ? '' : ' · ${time((s['duration_seconds'] as num).toInt())}'}',
        size: 12,
        color: muted,
      ),

      // 纤薄单行原音胶囊条（不再宽大占空间）
      MeetingAudioPlayer(
        key: ValueKey(sessionId),
        api: api!,
        sessionId: sessionId!,
        mime: s['mime_type']?.toString() ?? 'audio/mp4',
        durationSeconds: (s['duration_seconds'] as num?)?.toDouble() ?? 0,
        recording: recording,
        compact: true,
        controller: audioController,
      ),
      if ((slots['__manual_marks'] as List? ?? []).isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final at in slots['__manual_marks'] as List)
                if (at is num)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '重点 ${time(at.toInt())}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: recording
                        ? null
                        : () => audioController.seek(at.toDouble()),
                  ),
            ],
          ),
        ),

      // 处理中 / 失败 / 信息不足提醒
      if ([
        'transcribing',
        'organizing',
        'analyzing',
        'processing',
        'archived',
      ].contains(s['status'])) ...[
        pBox([
          pText(status(s['status']), size: 15, weight: FontWeight.w600),
          const SizedBox(height: 8),
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 8),
          pText('语音转写 → 对话整理 → AI 分析 → 自动生成双书', size: 11.5, color: muted),
        ]),
        const SizedBox(height: 14),
      ],
      if (s['status'] == 'analysis_failed' && analysis.isNotEmpty) ...[
        TimedNotice(s['summary']?.toString() ?? '处理失败，原音保留。', error: true),
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  await api!.analyze(sessionId!);
                  await openSession(sessionId!);
                }),
          child: const Text('重试整理'),
        ),
      ],
      if (s['status'] == 'insufficient') ...[
        pBox([
          pText('本次有效信息不足', size: 17, weight: FontWeight.w600),
          const SizedBox(height: 6),
          pText(
            analysis['reason']?.toString() ?? '暂不能形成可靠的完整分析，原音和文本已保留。',
            size: 13,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: busy ? null : pDeleteSession,
            child: const Text('删除本次并重新记录'),
          ),
        ]),
        const SizedBox(height: 14),
      ],

      // 黄金首屏主角：客户建议书 & 销售顾问复盘 精装双书架
      orbisBookShelf(),
      const SizedBox(height: 18),

      // 精简双标签：AI总结 / 原音文本
      pTabs(
        ['AI总结', '原音文本'],
        activeTab,
        (i) => change(() => sessionTab = i),
        strip: true,
      ),

      if (activeTab == 0)
        pSummaryOutline(s, slots, client, advisor, analysis),

      if (activeTab == 1) ...[
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: pText('对话记录', size: 16, weight: FontWeight.w700)),
            TextButton.icon(
              onPressed: turns.isEmpty ? null : pCopyTranscript,
              icon: const Icon(CupertinoIcons.doc_on_doc, size: 16),
              label: const Text('一键复制', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (turns.isEmpty) pEmpty('暂未提供原音文本', '转写完成后会按说话人顺序清晰展示。'),
        for (final raw in turns)
          (() {
            final turn = raw as Map;
            final speaker = pCleanSpeaker(turn);
            final ts = pTurnTimeOrNull(turn);
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: rule.withValues(alpha: .65)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _pSpeakerBracket(speaker),
                      const Spacer(),
                      if (ts != null)
                        InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: recording
                              ? null
                              : () => audioController.seek(
                                  ((turn['start_ms'] as num) / 1000).toDouble(),
                                ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  CupertinoIcons.play_circle,
                                  size: 13,
                                  color: gold,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  ts,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: gold,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  pText(turn['text'].toString(), size: 14.5, height: 1.75),
                ],
              ),
            );
          })(),
      ],
      const SizedBox(height: 20),
      TextButton(
        onPressed: busy ? null : pDeleteSession,
        child: const Text(
          '删除本次会谈',
          style: TextStyle(fontSize: 12, color: Color(0xffa64722)),
        ),
      ),
    ]);
  }
}
