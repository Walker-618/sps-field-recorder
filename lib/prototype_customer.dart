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
    if (focus != null && mounted) {
      change(() => message = focus ? '已标记为重点客户。' : '已取消重点客户。');
    }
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
    try {
      await pContactAction(key);
    } catch (_) {
      if (mounted) change(() => message = '操作未完成，请重试或在资料中手动复制。');
    }
  }

  Future<void> pContactAction(String key) async {
    final profile = currentCustomer['profile_jsonb'] as Map? ?? {};
    final value = profile[key]?.toString().trim() ?? '';
    if (value.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(key == 'phone' ? '尚未填写电话号码' : '尚未填写微信号'),
          content: const Text('请到客户资料中补充后再使用。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    if (key == 'wechat') {
      await Clipboard.setData(ClipboardData(text: value));
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (c) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pText('微信号已复制', size: 23, weight: FontWeight.w600),
              const SizedBox(height: 12),
              SelectableText(value, style: const TextStyle(fontSize: 20)),
              const SizedBox(height: 12),
              const TimedNotice('打开微信后，可在搜索或添加朋友中粘贴微信号。'),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () async {
                  final ok = await LocalState.native.invokeMethod<bool>(
                    'openWeChat',
                  );
                  if (ok != true && c.mounted) {
                    ScaffoldMessenger.of(c).showSnackBar(
                      const SnackBar(
                        content: Text('未能打开微信，请手动打开；微信号已复制。'),
                        showCloseIcon: true,
                      ),
                    );
                  }
                },
                child: const Text('打开微信'),
              ),
              TextButton(
                onPressed: () => Clipboard.setData(ClipboardData(text: value)),
                child: const Text('再次复制微信号'),
              ),
            ],
          ),
        ),
      );
      return;
    }
    final phone = value.replaceAll(RegExp(r'[\s\-()]'), '');
    if (RegExp(r'^\+?\d{5,20}$').hasMatch(phone)) {
      final opened = await LocalState.native.invokeMethod<bool>(
        'openURL',
        'tel:$phone',
      );
      if (opened == true) return;
    }
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) change(() => message = '无法直接拨号，联系电话已复制。');
  }

  Future<void> pDeleteCustomer() async {
    if (!await confirm(
      '删除这位客户？',
      '客户及其会谈、跟进、待办与文档将从工作台移除，已分享链接将失效。此操作不会删除其他客户。',
    )) {
      return;
    }
    await run(() async {
      final id = selected!;
      await api!.post('v2/customers/$id/delete', {});
      (workspace['drafts'] as Map?)?.remove(id);
      (workspace['plans'] as Map?)?.remove(id);
      await saveWorkspace();
      selected = null;
      currentCustomer = {};
      await refresh();
      page = 'customers';
      message = '客户已删除。';
    });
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
    final aiBrief = currentCustomer['ai_brief'] as Map? ?? {};
    final aiFields = aiBrief['fields'] as Map? ?? {};
    final profile = <String, dynamic>{
      for (final entry in aiFields.entries)
        entry.key.toString(): (entry.value as Map?)?['value'],
      for (final entry
          in (currentCustomer['profile_jsonb'] as Map? ?? {}).entries)
        if (entry.value?.toString().trim().isNotEmpty == true)
          entry.key.toString(): entry.value,
    };
    final labels = ['概览', '动态', '资料', '会谈'];
    final active = labels.indexOf(filter);
    final stage = currentCustomer['stage']?.toString() ?? '初次接触';
    final stageIndex = ['初次接触', '需求沟通', '方案沟通', '已成交'].indexOf(stage);
    final pending = tasks.where((t) => t['status'] != 'done').toList();
    // 动态包含：跟进、会谈（聚合其文档进度，不再拆散乱列）与日程安排
    final docsBySession = <String, List<Map<String, dynamic>>>{};
    for (final d in customerDocuments) {
      final map = Map<String, dynamic>.from(d as Map);
      final sid = map['session_id']?.toString() ?? '';
      if (sid.isNotEmpty) {
        docsBySession.putIfAbsent(sid, () => []).add(map);
      }
    }
    final events =
        <Map<String, dynamic>>[
          for (final f in followups) {...f, 'kind': 'followup'},
          for (final s in sessions)
            {
              ...Map<String, dynamic>.from(s as Map),
              'kind': 'meeting',
              'docs': docsBySession[s['id']?.toString() ?? ''] ?? [],
            },
          for (final t in tasks)
            {...Map<String, dynamic>.from(t), 'kind': 'task'},
        ]..sort(
          (a, b) => (b['created_at'] ?? b['due_date'] ?? '')
              .toString()
              .compareTo((a['created_at'] ?? a['due_date'] ?? '').toString()),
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
                ? CupertinoIcons.bookmark_fill
                : CupertinoIcons.bookmark,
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
                      : () => item.$3 == 'task' ? addTask() : pContact(item.$3),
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
        if (pending.isEmpty)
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
                pText('下一步 · 尚待安排', size: 11, color: muted),
                const SizedBox(height: 7),
                pText('安排下一次联系', size: 17, weight: FontWeight.w600),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: busy ? null : addTask,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('安排待办', style: TextStyle(fontSize: 12)),
                        SizedBox(width: 6),
                        Icon(CupertinoIcons.chevron_right, size: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          Row(
            children: [
              pText(
                pending.length == 1
                    ? '下一步安排'
                    : '待处理安排 · 共 ${pending.length} 项',
                size: 13,
                weight: FontWeight.w600,
                color: muted,
              ),
              const Spacer(),
              if (pending.length > 1)
                TextButton(
                  onPressed: () => pShowAllPendingTasks(pending),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('查看全部', style: TextStyle(fontSize: 12)),
                      SizedBox(width: 3),
                      Icon(CupertinoIcons.chevron_right, size: 14),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 146,
            child: PageView.builder(
              controller: PageController(
                viewportFraction: pending.length > 1 ? 0.92 : 1.0,
              ),
              padEnds: false,
              itemCount: pending.length,
              itemBuilder: (_, idx) {
                final item = pending[idx];
                return Padding(
                  padding: EdgeInsets.only(
                    right: idx < pending.length - 1 ? 10 : 0,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: busy
                        ? null
                        : () {
                            taskDetail = item;
                            taskOrigin = 'client';
                            navigate('task');
                          },
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: const Border(
                          left: BorderSide(color: gold, width: 3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              pText(
                                '截止 · ${item['due_date']}',
                                size: 11,
                                color: gold,
                                weight: FontWeight.w600,
                              ),
                              if (item['due_time']?.toString().isNotEmpty ==
                                  true)
                                pText(
                                  ' ${item['due_time']!.toString().substring(0, 5)}',
                                  size: 11,
                                  color: muted,
                                ),
                              const Spacer(),
                              if (pending.length > 1)
                                pBadge('${idx + 1} / ${pending.length}'),
                            ],
                          ),
                          Text(
                            item['content'].toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: navy,
                              height: 1.4,
                            ),
                          ),
                          Row(
                            children: [
                              pText(
                                pending.length > 1
                                    ? '左滑切换 · 点击查看详情'
                                    : '点击查看安排详情',
                                size: 11,
                                color: muted,
                              ),
                              const Spacer(),
                              const Icon(
                                CupertinoIcons.chevron_right,
                                size: 15,
                                color: gold,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            pText('信息速览', size: 19, weight: FontWeight.w700),
            const Spacer(),
            if ((currentCustomer['ai_brief'] as Map?)?['status'] == 'running')
              pText('整理更新中', size: 10, color: muted),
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
        if (events.isEmpty) pEmpty('还没有客户动态', '跟进、会谈和日程安排会按时间保留在这里。'),
        for (final e in events) pTimelineEventCard(e),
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

      const SizedBox(height: 16),
    ]);
  }

  Future<void> pShowAllPendingTasks(List<Map<String, dynamic>> items) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                pText(
                  '全部待处理安排 (${items.length})',
                  size: 19,
                  weight: FontWeight.w700,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    addTask();
                  },
                  icon: const Icon(CupertinoIcons.plus, size: 16),
                  label: const Text('新增安排'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.58,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final t = items[idx];
                  return Material(
                    color: cream,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.pop(ctx);
                        taskDetail = t;
                        taskOrigin = 'client';
                        navigate('task');
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  pText(
                                    t['content'].toString(),
                                    size: 15,
                                    weight: FontWeight.w600,
                                  ),
                                  const SizedBox(height: 6),
                                  pText(
                                    '截止 ${t['due_date']}${t['due_time'] == null ? '' : ' ${t['due_time'].toString().substring(0, 5)}'}',
                                    size: 12,
                                    color: gold,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              CupertinoIcons.chevron_right,
                              size: 16,
                              color: muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget pTimelineEventCard(Map<String, dynamic> e) {
    final kind = e['kind']?.toString() ?? '';
    final isMeeting = kind == 'meeting';
    final isTask = kind == 'task';
    final isFollowup = kind == 'followup';

    String badgeText = '动态';
    Color badgeColor = gold;
    IconData badgeIcon = CupertinoIcons.circle_fill;
    if (isMeeting) {
      badgeText = '会谈记录';
      badgeColor = const Color(0xff2c5d8a);
      badgeIcon = CupertinoIcons.mic_fill;
    } else if (isTask) {
      badgeText = e['status'] == 'done' ? '安排 · 已完成' : '安排 · 待处理';
      badgeColor = e['status'] == 'done'
          ? const Color(0xff227965)
          : const Color(0xffc96b28);
      badgeIcon = CupertinoIcons.calendar;
    } else if (isFollowup) {
      badgeText = '${e['channel'] ?? ''}跟进';
      badgeColor = gold;
      badgeIcon = CupertinoIcons.chat_bubble_text_fill;
    }

    final docs = (e['docs'] as List? ?? []).cast<Map<String, dynamic>>();
    final clientDoc = docs.where((d) => d['audience'] == 'client').firstOrNull;
    final advisorDoc = docs
        .where((d) => d['audience'] == 'advisor')
        .firstOrNull;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: rule.withValues(alpha: .7)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: busy
              ? null
              : isMeeting
              ? () => run(() => openSession(e['id'].toString()))
              : isTask
              ? () {
                  taskDetail = e;
                  taskOrigin = 'client';
                  navigate('task');
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: .11),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badgeIcon, size: 12, color: badgeColor),
                          const SizedBox(width: 5),
                          pText(
                            badgeText,
                            size: 11,
                            color: badgeColor,
                            weight: FontWeight.w600,
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    pText(
                      stamp(e['created_at'] ?? e['due_date']),
                      size: 11,
                      color: muted,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (isMeeting) ...[
                  Row(
                    children: [
                      Expanded(
                        child: pText(
                          e['summary']?.toString().isNotEmpty == true
                              ? e['summary'].toString()
                              : '已归档本次会谈，点击查看 AI 总结、原音与文档',
                          size: 14,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      pStateBadge(e['status']),
                      if (clientDoc != null)
                        pBadge('建议书 V${clientDoc['version']}'),
                      if (advisorDoc != null)
                        pBadge('复盘 V${advisorDoc['version']}'),
                    ],
                  ),
                ],
                if (isTask) ...[
                  pText(
                    e['content'].toString(),
                    size: 15,
                    weight: FontWeight.w600,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(CupertinoIcons.clock, size: 13, color: muted),
                      const SizedBox(width: 5),
                      pText(
                        '处理日期 ${e['due_date']}${e['due_time'] == null ? '' : ' ${e['due_time'].toString().substring(0, 5)}'}',
                        size: 12,
                        color: muted,
                      ),
                      const Spacer(),
                      const Icon(
                        CupertinoIcons.chevron_right,
                        size: 15,
                        color: muted,
                      ),
                    ],
                  ),
                ],
                if (isFollowup) ...[
                  pText(e['body'].toString(), size: 14, height: 1.7),
                  if (e['next_action']?.toString().isNotEmpty == true)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: cream,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            CupertinoIcons.arrow_right_circle,
                            size: 15,
                            color: gold,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: pText(
                              '下一步 · ${e['next_action']}${e['due_date'] == null ? '' : ' (${e['due_date']})'}',
                              size: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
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
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xffb5472a),
                        side: BorderSide(
                          color: const Color(0xffb5472a).withValues(alpha: .35),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 32),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(CupertinoIcons.trash, size: 13),
                      label: const Text('删除', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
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
