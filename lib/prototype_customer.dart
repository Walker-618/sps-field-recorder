part of 'main.dart';

extension _PrototypeCustomer on _FieldShellState {
  Future<void> pUpdateCustomer({String? stage, bool? focus}) async {
    final c = currentCustomer;
    await api!.post('v2/customers/$selected', {
      'alias': c['alias'],
      'stage': stage ?? c['stage'],
      'focus': focus ?? c['grade'] == 'focus',
      'needs': c['tags'] ?? [],
      'profile': c['profile_jsonb'] ?? {},
      'revision': c['revision'],
    });
    await loadCustomer();
    await orbisLoadCustomers();
  }

  Future<void> pChangeStage() async {
    final value = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: pText('客户阶段', size: 19, weight: FontWeight.w600),
            ),
            for (final s in ['初次接触', '需求沟通', '方案沟通', '已成交'])
              ListTile(
                title: Text(s),
                trailing: currentCustomer['stage'] == s
                    ? const Icon(CupertinoIcons.check_mark, color: gold)
                    : null,
                onTap: () => Navigator.pop(ctx, s),
              ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
    if (value != null) await run(() => pUpdateCustomer(stage: value));
  }

  Future<void> pContact(String key) async {
    final profile = currentCustomer['profile_jsonb'] as Map? ?? {};
    final value = profile[key]?.toString().trim() ?? '';
    if (value.isEmpty) {
      change(
        () =>
            message = key == 'phone' ? '尚未记录联系电话，可在资料中补充。' : '尚未记录微信号，可在资料中补充。',
      );
      return;
    }
    final phone = value.replaceAll(RegExp(r'[\s\-()]'), '');
    if (key == 'phone' && RegExp(r'^\+?\d{5,20}$').hasMatch(phone)) {
      final opened = await LocalState.native.invokeMethod<bool>(
        'openURL',
        'tel:$phone',
      );
      if (opened == true) return;
    }
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      change(() => message = key == 'phone' ? '联系电话已复制。' : '微信号已复制。');
    }
  }

  Widget pBriefRow(String label, String value, {bool border = true}) =>
      Container(
        decoration: border
            ? const BoxDecoration(
                border: Border(bottom: BorderSide(color: rule)),
              )
            : null,
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 58, child: pText(label, size: 12, color: muted)),
            Expanded(child: pText(value, size: 13, height: 1.75)),
          ],
        ),
      );
  Widget prototypeCustomerActions() => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: busy ? null : () => begin('followup'),
              icon: const Icon(CupertinoIcons.plus, size: 20),
              label: const Text('记录跟进'),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: busy ? null : () => begin('meeting'),
              icon: const Icon(CupertinoIcons.mic, size: 20),
              label: const Text('开始会谈'),
              style: OutlinedButton.styleFrom(
                foregroundColor: navy,
                side: const BorderSide(color: rule),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget prototypeCustomer() {
    final profile = currentCustomer['profile_jsonb'] as Map? ?? {};
    final labels = ['概览', '动态', '资料', '会谈'];
    final active = labels.indexOf(filter);
    final stage = currentCustomer['stage']?.toString() ?? '初次接触';
    final stageIndex = ['初次接触', '需求沟通', '方案沟通', '已成交'].indexOf(stage);
    final pending = tasks.where((t) => t['status'] != 'done').toList();
    final events =
        <Map<String, dynamic>>[
          for (final f in followups) {...f, 'kind': 'followup'},
          for (final s in sessions)
            {...Map<String, dynamic>.from(s as Map), 'kind': 'meeting'},
          for (final d in customerDocuments)
            {...Map<String, dynamic>.from(d as Map), 'kind': 'report'},
          for (final d in reports)
            {...Map<String, dynamic>.from(d as Map), 'kind': 'legacy'},
        ]..sort(
          (a, b) => (b['created_at'] ?? '').toString().compareTo(
            (a['created_at'] ?? '').toString(),
          ),
        );
    return list([
      const SizedBox(height: 10),
      Row(
        children: [
          pAvatar(customerName, large: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                pTitle(customerName),
                pText(
                  (currentCustomer['tags'] as List? ?? []).join(' · '),
                  size: 12,
                  color: muted,
                ),
              ],
            ),
          ),
          pCircle(
            currentCustomer['grade'] == 'focus'
                ? CupertinoIcons.star_fill
                : CupertinoIcons.star,
            busy
                ? null
                : () => run(
                    () => pUpdateCustomer(
                      focus: currentCustomer['grade'] != 'focus',
                    ),
                  ),
            '重点客户',
          ),
        ],
      ),
      const SizedBox(height: 25),
      Row(
        children: [
          pPill(
            stage,
            compact: true,
            trailing: true,
            icon: CupertinoIcons.chevron_right,
            selected: true,
            onTap: busy ? null : pChangeStage,
          ),
          const Spacer(),
          pText(
            currentCustomer['last_followup_at'] == null
                ? '尚未跟进'
                : '上次跟进 ${pDay(currentCustomer['last_followup_at'])}',
            size: 11,
            color: muted,
          ),
        ],
      ),
      const SizedBox(height: 18),
      Row(
        children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                decoration: BoxDecoration(
                  color: i <= stageIndex ? gold : raised,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 15),
      Row(
        children: [
          for (final item in [
            (CupertinoIcons.phone, '电话', 'phone'),
            (CupertinoIcons.chat_bubble, '微信', 'wechat'),
            (CupertinoIcons.clock, '安排', 'task'),
          ])
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: item.$3 == 'task' ? 0 : 9),
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => item.$3 == 'task'
                            ? addTask()
                            : run(() => pContact(item.$3)),
                  icon: Icon(item.$1, size: 19),
                  label: Text(item.$2),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: navy,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    side: const BorderSide(color: rule),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      pTabs(
        labels,
        active < 0 ? 0 : active,
        (i) => change(() => filter = labels[i]),
      ),
      const SizedBox(height: 18),
      if (filter == '概览') ...[
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: const Border(left: BorderSide(color: gold, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pText(
                pending.isEmpty
                    ? '下一步 · 尚待安排'
                    : '下一步 · ${pending.first['due_date']}',
                size: 11,
                color: muted,
              ),
              const SizedBox(height: 7),
              pText(
                pending.isEmpty
                    ? '安排下一次联系'
                    : pending.first['content'].toString(),
                size: 17,
                weight: FontWeight.w600,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: busy
                      ? null
                      : pending.isEmpty
                      ? addTask
                      : () {
                          taskDetail = pending.first;
                          taskOrigin = 'client';
                          navigate('task');
                        },
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        pending.isEmpty ? '安排待办' : '查看事项',
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(width: 6),
                      const Icon(CupertinoIcons.chevron_right, size: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            pText('会前速览', size: 19, weight: FontWeight.w700),
            const Spacer(),
            pText('客户信息 · 待核对', size: 10, color: muted),
          ],
        ),
        const SizedBox(height: 8),
        pBriefRow(
          '目标',
          profile['goal']?.toString().isNotEmpty == true
              ? profile['goal'].toString()
              : '待了解客户本次主要目标。',
        ),
        pBriefRow(
          '顾虑',
          profile['concern']?.toString().isNotEmpty == true
              ? profile['concern'].toString()
              : '待了解客户顾虑。',
        ),
        pBriefRow(
          '待确认',
          profile['budget']?.toString().isNotEmpty == true
              ? profile['budget'].toString()
              : '预算、范围与决策安排待核对。',
          border: false,
        ),
        const SizedBox(height: 16),
        pBox([
          for (final entries in [
            [('家庭成员', 'family'), ('决策关系', 'decision')],
            [('预算范围', 'budget'), ('客户来源', 'source')],
          ])
            Padding(
              padding: EdgeInsets.only(
                top: entries.first.$2 == 'family' ? 0 : 18,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in entries)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            pText(entry.$1, size: 11, color: muted),
                            const SizedBox(height: 5),
                            pText(
                              profile[entry.$2]?.toString().isNotEmpty == true
                                  ? profile[entry.$2].toString()
                                  : '待补充',
                              size: 13,
                              height: 1.7,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ]),
      ],
      if (filter == '动态') ...[
        if (events.isEmpty) pEmpty('还没有客户动态', '跟进、会谈和文档会按时间保留在这里。'),
        for (final e in events)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Container(
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: rule)),
              ),
              padding: const EdgeInsets.fromLTRB(22, 0, 0, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  pText(stamp(e['created_at']), size: 11, color: muted),
                  const SizedBox(height: 7),
                  if (e['kind'] == 'meeting')
                    InkWell(
                      onTap: busy
                          ? null
                          : () => run(() => openSession(e['id'].toString())),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          pText(
                            '会谈 · ${status(e['status'])}',
                            weight: FontWeight.w600,
                          ),
                          const SizedBox(height: 5),
                          pText('查看本次主要议题、原音与AI文档', size: 13, color: muted),
                        ],
                      ),
                    ),
                  if (e['kind'] == 'report')
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              await openSession(e['session_id'].toString());
                              sessionTab = 1;
                            }),
                      style: TextButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        padding: EdgeInsets.zero,
                      ),
                      child: Text(
                        '${e['audience'] == 'client' ? '客户建议书' : '顾问复盘'} V${e['version']}',
                      ),
                    ),
                  if (e['kind'] == 'legacy')
                    TextButton(
                      onPressed: () => navigate('legacy-reports'),
                      child: Text('历史建议书 V${e['version']}'),
                    ),
                  if (e['kind'] == 'followup') ...[
                    pText('${e['channel']}跟进', weight: FontWeight.w600),
                    const SizedBox(height: 6),
                    pText(
                      e['body'].toString(),
                      size: 13,
                      color: muted,
                      height: 1.75,
                    ),
                    if (e['next_action'] != null)
                      Container(
                        margin: const EdgeInsets.only(top: 9),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: pText('下一步 · ${e['next_action']}', size: 12),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (await confirm('删除这条跟进？', '已独立安排的待办保留。')) {
                                  await run(() async {
                                    await api!.post(
                                      'v2/followups/${e['id']}/delete',
                                      {},
                                    );
                                    await loadCustomer();
                                    await refresh();
                                  });
                                }
                              },
                        child: const Text(
                          '删除跟进',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xffa64722),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
      if (filter == '资料') ...[
        pBox([
          for (final entry in customerFields.entries)
            pBriefRow(
              entry.value,
              profile[entry.key]?.toString().isNotEmpty == true
                  ? profile[entry.key].toString()
                  : '待补充',
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: busy ? null : orbisEditCustomer,
            icon: const Icon(CupertinoIcons.pencil, size: 17),
            label: const Text('编辑客户资料'),
          ),
        ]),
      ],
      if (filter == '会谈') ...[
        if (clipCustomer == selected && clip != null)
          pPill(
            recording ? '会谈录音中 · ${time(seconds)}' : '会谈待上传',
            selected: true,
            icon: CupertinoIcons.mic,
            onTap: () => navigate('record'),
          ),
        if (sessions.isEmpty) pEmpty('暂无已归档会谈', '开始会谈会直接带入当前客户。'),
        for (final s in sessions)
          InkWell(
            onTap: busy
                ? null
                : () => run(() => openSession(s['id'].toString())),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: rule)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        pText(
                          '会谈 · ${status(s['status'])}',
                          weight: FontWeight.w600,
                        ),
                        const SizedBox(height: 6),
                        pText(stamp(s['created_at']), size: 12, color: muted),
                      ],
                    ),
                  ),
                  const Icon(
                    CupertinoIcons.chevron_right,
                    size: 18,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
      ],
      prototypeCustomerActions(),
    ]);
  }

  Widget prototypePrepare() {
    final profile = currentCustomer['profile_jsonb'] as Map? ?? {};
    return list([
      const SizedBox(height: 10),
      pTitle('准备开始'),
      const SizedBox(height: 22),
      pBox([
        Row(
          children: [
            pAvatar(customerName, large: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  pText(customerName, size: 19, weight: FontWeight.w700),
                  pText(
                    (currentCustomer['tags'] as List? ?? []).join(' · '),
                    size: 12,
                    color: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ]),
      const SizedBox(height: 22),
      pText('这次沟通重点', size: 19, weight: FontWeight.w700),
      const SizedBox(height: 8),
      pBriefRow(
        '目标',
        profile['goal']?.toString().isNotEmpty == true
            ? profile['goal'].toString()
            : '待与客户确认本次议题。',
      ),
      pBriefRow(
        '待确认',
        profile['budget']?.toString().isNotEmpty == true
            ? profile['budget'].toString()
            : '预算、范围与下一步安排待核实。',
        border: false,
      ),
      const SizedBox(height: 20),
      Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(left: BorderSide(color: gold, width: 3)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: pText(
          '录音期间可收起页面或锁屏。来电等中断仍需核对；请勿强制划掉 App。',
          size: 12,
          color: muted,
          height: 1.7,
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Checkbox(
            value: consent,
            onChanged: busy ? null : (v) => change(() => consent = v ?? false),
          ),
          Expanded(child: pText('已取得本次录音与存档同意', size: 13)),
        ],
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 52,
        child: FilledButton.icon(
          onPressed: busy ? null : () => run(startRecording),
          icon: const Icon(CupertinoIcons.mic, size: 21),
          label: const Text('开始录音'),
        ),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: busy ? null : () => run(importAudio),
        child: const Text(
          '导入已有录音',
          style: TextStyle(fontSize: 12, color: muted),
        ),
      ),
      if (!meetingFromCustomer)
        TextButton(
          onPressed: busy ? null : () => begin('meeting'),
          child: const Text('更换客户', style: TextStyle(fontSize: 12)),
        ),
    ]);
  }
}
