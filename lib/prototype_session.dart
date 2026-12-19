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

  String pTurnTime(Map turn) => turn['start_ms'] is num
      ? time(((turn['start_ms'] as num) / 1000).floor())
      : '时间未提供';
  Future<void> pCopyTranscript() async {
    final s = sessionData!;
    final content =
        (((s['slots_jsonb'] as Map?)?['__dialogue'] as List?) ??
                s['transcript_jsonb'] as List? ??
                [])
            .map(
              (t) =>
                  '[${pTurnTime(t as Map)}] ${t['speaker']?.toString().isNotEmpty == true ? t['speaker'] : '未区分说话人'}：\n${t['text']}',
            )
            .join('\n\n');
    await Clipboard.setData(
      ClipboardData(
        text: '$customerName · ${stamp(s['created_at'])}\n\n$content',
      ),
    );
    if (mounted) change(() => message = '原音文本已复制。');
  }

  Widget pEvidence(dynamic value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return const SizedBox.shrink();
    final match = RegExp(r'(\d{1,2}):([0-5]\d)').firstMatch(text);
    final at = match == null
        ? null
        : int.parse(match[1]!) * 60 + int.parse(match[2]!);
    final max = sessionData?['duration_seconds'] as num?;
    if (at == null || max == null || at > max) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: pText(text, size: 11, color: muted),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: recording ? null : () => audioController.seek(at.toDouble()),
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 36),
        ),
        child: Text(
          '对应沟通片段 · ${time(at)}',
          style: const TextStyle(fontSize: 11),
        ),
      ),
    );
  }

  Widget prototypeSession() {
    final s = sessionData!, slots = s['slots_jsonb'] as Map? ?? {};
    final blocks = slots['__report_blocks'] as Map? ?? {},
        client = blocks['client'] as Map? ?? {},
        advisor = blocks['advisor'] as Map? ?? {};
    final goals = (slots['核心目标']?.toString() ?? '')
        .split(RegExp(r'\s*[·、；;]\s*'))
        .where((v) => v.isNotEmpty)
        .take(5)
        .toList();
    final turns =
        slots['__dialogue'] as List? ?? s['transcript_jsonb'] as List? ?? [];
    final analysis = slots['__analysis'] as Map? ?? {};
    return list([
      const SizedBox(height: 10),
      pTitle(customerName),
      const SizedBox(height: 8),
      pText(
        '${stamp(s['created_at'])}${s['duration_seconds'] == null ? '' : ' · ${time((s['duration_seconds'] as num).toInt())}'}',
        size: 12,
        color: muted,
      ),
      const SizedBox(height: 22),
      Row(
        children: [
          pText('主要议题', size: 19, weight: FontWeight.w700),
          const Spacer(),
          pStateBadge(s['status']),
        ],
      ),
      const SizedBox(height: 12),
      if (goals.isEmpty) pText('主要议题待整理', size: 12, color: muted),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final goal in goals)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: raised,
                borderRadius: BorderRadius.circular(12),
              ),
              child: pText(goal, size: 12),
            ),
        ],
      ),
      MeetingAudioPlayer(
        key: ValueKey(sessionId),
        api: api!,
        sessionId: sessionId!,
        mime: s['mime_type']?.toString() ?? 'audio/mp4',
        durationSeconds: (s['duration_seconds'] as num?)?.toDouble() ?? 0,
        recording: recording,
        controller: audioController,
      ),
      if ((slots['__manual_marks'] as List? ?? []).isNotEmpty)
        Wrap(
          spacing: 8,
          children: [
            for (final at in slots['__manual_marks'] as List)
              if (at is num)
                TextButton(
                  onPressed: recording
                      ? null
                      : () => audioController.seek(at.toDouble()),
                  child: Text(
                    '重点 ${time(at.toInt())}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
          ],
        ),
      pTabs(
        ['AI详情', 'AI文档', '原音文本'],
        sessionTab,
        (i) => change(() => sessionTab = i),
        strip: true,
      ),
      if ([
        'transcribing',
        'organizing',
        'analyzing',
        'processing',
        'archived',
      ].contains(s['status'])) ...[
        const SizedBox(height: 14),
        pBox([
          pText(status(s['status']), size: 17, weight: FontWeight.w600),
          const SizedBox(height: 10),
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 10),
          pText('语音转写 → 对话整理 → AI分析 → 文档准备', size: 12, color: muted),
        ]),
      ],
      if (s['status'] == 'analysis_failed' && analysis.isNotEmpty) ...[
        const SizedBox(height: 14),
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
        const SizedBox(height: 16),
        pBox([
          pText('本次有效信息不足', size: 19, weight: FontWeight.w600),
          const SizedBox(height: 8),
          pText(
            analysis['reason']?.toString() ?? '暂不能形成可靠的完整分析。原音和文本已保留。',
            size: 13,
          ),
          const SizedBox(height: 10),
          pText('可保留本次记录并补充一次会谈，或核对后删除重录。', size: 12, color: muted),
          TextButton(
            onPressed: busy ? null : pDeleteSession,
            child: const Text('删除本次并重新记录'),
          ),
        ]),
      ],
      if (sessionTab == 0 && analysis.isNotEmpty) pAnalysisSections(analysis),
      if (sessionTab == 0 && analysis.isEmpty) ...[
        if (s['status'] == 'ready')
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await api!.analyze(sessionId!);
                      await openSession(sessionId!);
                    }),
              icon: const Icon(CupertinoIcons.arrow_2_circlepath, size: 16),
              label: const Text('按新大纲更新分析'),
            ),
          ),
        const SizedBox(height: 22),
        pText('沟通主题总结', size: 19, weight: FontWeight.w700),
        const SizedBox(height: 10),
        pText(s['summary']?.toString() ?? '原音已保存，正在整理。', size: 13, height: 2),
        if (s['status'] != 'ready')
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await api!.analyze(sessionId!);
                      await openSession(sessionId!);
                    }),
              child: const Text('重新整理 / 查看进度'),
            ),
          ),
        if (s['status'] == 'ready') ...[
          const SizedBox(height: 26),
          pText('这次沟通的亮点', size: 19, weight: FontWeight.w700),
          const SizedBox(height: 12),
          if ((client['priorities'] as List? ?? []).isEmpty)
            pBox([pText('尚无结构化亮点，请结合原音核对。', size: 13, color: muted)]),
          for (final item in client['priorities'] as List? ?? [])
            pBox([
              pText(
                [
                  item['title'],
                  item['detail'],
                ].where((x) => x?.toString().isNotEmpty == true).join('\n'),
                size: 13,
                height: 2,
              ),
              pEvidence(item['record']),
            ], margin: const EdgeInsets.only(bottom: 10)),
          const SizedBox(height: 18),
          pText('销售顾问复盘', size: 19, weight: FontWeight.w700),
          const SizedBox(height: 7),
          pText('基于本次会谈内容 · 顾问可核对', size: 11, color: muted),
          for (final entry in {
            'coaching_keep': '做得好的一面',
            'coaching_improve': '待改进的一面',
            'follow_questions': '下次应该谈什么',
          }.entries)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: rule)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  pText(entry.value, weight: FontWeight.w600),
                  const SizedBox(height: 9),
                  if ((advisor[entry.key] as List? ?? []).isEmpty)
                    pText(
                      '尚无此部分内容，请结合原音核对。',
                      size: 13,
                      color: muted,
                      height: 2,
                    ),
                  for (final item in advisor[entry.key] as List? ?? []) ...[
                    pText(
                      [item['title'], item['detail'] ?? item['words']]
                          .where((x) => x?.toString().isNotEmpty == true)
                          .join('\n'),
                      size: 13,
                      height: 2,
                    ),
                    pEvidence(item['record']),
                  ],
                  if (entry.key == 'follow_questions' &&
                      (advisor[entry.key] as List? ?? []).isEmpty)
                    pText(
                      slots['__client_actions']?.toString() ?? '下一步事项待确认。',
                      size: 13,
                      height: 2,
                    ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: rule)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pText('需要注意什么', weight: FontWeight.w600),
                const SizedBox(height: 9),
                pText(
                  slots['__advisor_notes']?.toString().isNotEmpty == true
                      ? slots['__advisor_notes'].toString()
                      : '区分客户口述与已核实资料；条件、时效和费用未确认前，不作保证。',
                  size: 13,
                  height: 2,
                ),
              ],
            ),
          ),
        ],
      ],
      if (sessionTab == 1 && s['status'] == 'ready') ...orbisDocumentCards(),
      if (sessionTab == 1 && s['status'] != 'ready')
        pEmpty(
          '文档暂未就绪',
          s['status'] == 'insufficient'
              ? '有效信息不足时不生成看似完整的建议书，请先补充沟通内容。'
              : '完成转写与分析后，可查看和编辑AI文档。',
        ),
      if (sessionTab == 2) ...[
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: pText('对话阅读版', size: 17, weight: FontWeight.w600)),
            TextButton.icon(
              onPressed: turns.isEmpty ? null : pCopyTranscript,
              icon: const Icon(CupertinoIcons.doc_on_doc, size: 17),
              label: const Text('一键复制', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const TimedNotice('原始转写保留；角色标注为AI辅助判断，无法确认时明确标注，未提供的时间不补猜。'),
        const SizedBox(height: 16),
        if (turns.isEmpty) pEmpty('暂未提供原音文本', '转写完成后会按实际说话人和时间点展示。'),
        for (final raw in turns) ...[
          Row(
            children: [
              Expanded(
                child: pText(
                  '${raw['speaker']?.toString().isNotEmpty == true ? raw['speaker'] : '未区分说话人'}：',
                  weight: FontWeight.w600,
                ),
              ),
              TextButton(
                onPressed: recording || raw['start_ms'] is! num
                    ? null
                    : () => audioController.seek(
                        ((raw['start_ms'] as num) / 1000).toDouble(),
                      ),
                child: Text(
                  pTurnTime(raw as Map),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          pText(raw['text'].toString(), size: 15, height: 2),
          const SizedBox(height: 20),
        ],
      ],
      const SizedBox(height: 22),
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
