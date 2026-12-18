part of 'main.dart';

extension _OrbisViews on _FieldShellState {
  String get customerName =>
      people[selected] ?? currentCustomer['alias']?.toString() ?? '客户';
  bool get customerPinned => currentCustomer['pinned_at'] != null;
  String bytesLabel(num bytes) => bytes < 1048576
      ? '${(bytes / 1024).toStringAsFixed(0)} KB'
      : '${(bytes / 1048576).toStringAsFixed(1)} MB';
  Widget badge(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xffe8eef9),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label, style: const TextStyle(color: gold, fontSize: 11)),
  );
  Widget surface(List<Widget> children, {EdgeInsetsGeometry? margin}) =>
      Container(
        margin: margin ?? const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
  Widget rootSearch(
    TextEditingController controller,
    String hint,
    Future<void> Function() search,
  ) => TextField(
    controller: controller,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: IconButton(
        onPressed: busy ? null : () => run(search),
        icon: const Icon(Icons.arrow_forward),
      ),
    ),
    onSubmitted: (_) => run(search),
  );

  Future<void> orbisLoadCustomers({bool more = false}) async {
    final found = await api!.rows('v2/customers', {
      'q': customerSearch.text.trim(),
      'mode': clientMode,
      'stage': clientStage,
      'need': clientNeed,
      'limit': '100',
      'offset': more ? customerRows.length.toString() : '0',
    });
    customerMore = found.length == 100;
    customerRows = more ? [...customerRows, ...found] : found;
    for (final c in customerRows) {
      people[c['id'].toString()] = c['alias'].toString();
    }
  }

  Future<void> orbisLoadMeetings({bool more = false}) async {
    final query = <String, String>{
      'q': meetingSearch.text.trim(),
      'limit': '100',
      'offset': more ? meetingRows.length.toString() : '0',
    };
    final now = DateTime.parse(today);
    if (meetingPeriod == 'week') {
      query['start'] = now
          .subtract(const Duration(days: 6))
          .toIso8601String()
          .substring(0, 10);
    }
    if (meetingPeriod == 'month') {
      query['start'] = DateTime(
        now.year,
        now.month,
      ).toIso8601String().substring(0, 10);
    }
    if (meetingPeriod == 'custom' && meetingRange != null) {
      query['start'] = meetingRange!.start.toIso8601String().substring(0, 10);
      query['end'] = meetingRange!.end.toIso8601String().substring(0, 10);
    }
    final found = await api!.rows('v2/sessions', query);
    meetingMore = found.length == 100;
    meetingRows = more ? [...meetingRows, ...found] : found;
  }

  Future<void> orbisLoadDocuments() async {
    if (sessionId == null) return;
    documents = await api!.rows('v2/sessions/$sessionId/documents');
  }

  Future<void> orbisOpenMe() async {
    page = 'me';
    myInfo = await api!.profile();
    myStats = Map<String, dynamic>.from(await api!.get('v2/me/stats') as Map);
  }

  void orbisBack() {
    if (page == 'session') {
      navigate(sessionOrigin);
      return;
    }
    if (page == 'prep') {
      navigate(meetingFromCustomer ? 'client' : 'home');
      return;
    }
    if (page == 'task') {
      navigate(taskOrigin);
      return;
    }
    if (page == 'legacy-reports') {
      navigate('client');
      return;
    }
    if (page == 'client') {
      navigate('customers');
      return;
    }
    navigate('home');
  }

  Future<void> orbisPin(String id, bool pinned) async {
    await api!.post('v2/customers/$id/pin', {'pinned': pinned});
    await orbisLoadCustomers();
    if (selected == id) {
      currentCustomer = Map<String, dynamic>.from(
        await api!.get('v2/customers/$id') as Map,
      );
    }
  }

  Widget orbisHome() => list([
    heading('工作台', subtitle: '$today · ${api!.advisorName}'),
    surface([
      const Text(
        '留出精力，好好沟通。',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 9),
      const Text(
        '选择客户，开始一场有准备的会谈。',
        style: TextStyle(color: muted, fontSize: 13),
      ),
      const SizedBox(height: 22),
      button('开始会谈', Icons.graphic_eq, busy ? null : () => begin('meeting')),
    ]),
    const SizedBox(height: 26),
    Row(
      children: [
        TextButton(
          onPressed: busy
              ? null
              : () {
                  change(() => tasksDone = false);
                  run(refresh);
                },
          child: Text(
            '待处理',
            style: TextStyle(
              color: tasksDone ? muted : navy,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          onPressed: busy
              ? null
              : () {
                  change(() => tasksDone = true);
                  run(refresh);
                },
          child: Text(
            '已完成',
            style: TextStyle(
              color: tasksDone ? navy : muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Spacer(),
        Text(
          '${todayTasks.length} 项',
          style: const TextStyle(color: muted, fontSize: 12),
        ),
      ],
    ),
    if (todayTasks.isEmpty)
      empty(
        tasksDone ? '还没有已完成事项' : '今天暂无待处理',
        tasksDone ? '完成的事项会留在这里，可恢复并重新安排。' : '在客户档案中安排今天要做的事。',
      ),
    for (final t in todayTasks) orbisTaskTile(t, 'home'),
    if (clip != null)
      surface([
        row(
          recording ? '会谈仍在录音' : '有一段录音待上传',
          '${people[clipCustomer] ?? '原客户'} · ${time(seconds)}',
          () => navigate('record'),
        ),
      ]),
  ]);

  Widget orbisTaskTile(Map<String, dynamic> t, String origin) => surface([
    InkWell(
      onTap: busy
          ? null
          : () {
              taskDetail = t;
              taskOrigin = origin;
              navigate('task');
            },
      child: Row(
        children: [
          Container(
            width: 7,
            height: 40,
            decoration: BoxDecoration(
              color: t['status'] == 'done' ? const Color(0xffb9c8df) : gold,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['content'].toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${t['customer_name'] ?? people[t['customer_id']] ?? ''} · ${t['due_date']} ${t['due_time']?.toString().substring(0, 5) ?? ''}',
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: muted),
        ],
      ),
    ),
  ]);

  Widget orbisCustomers() => list([
    heading('客户', subtitle: '让每一次跟进，都接得上'),
    rootSearch(customerSearch, '搜索客户与资料', orbisLoadCustomers),
    const SizedBox(height: 14),
    Wrap(
      spacing: 8,
      children: [
        for (final item in {
          'all': '全部客户',
          'focus': '重点客户',
          'recent': '最近跟进',
        }.entries)
          ChoiceChip(
            label: Text(item.value),
            selected: clientMode == item.key,
            onSelected: busy
                ? null
                : (_) {
                    change(() => clientMode = item.key);
                    run(orbisLoadCustomers);
                  },
          ),
      ],
    ),
    const SizedBox(height: 14),
    Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: clientStage,
            key: ValueKey('stage-$clientStage'),
            isExpanded: true,
            decoration: const InputDecoration(labelText: '客户阶段'),
            items: [
              for (final s in ['', '初次接触', '需求沟通', '方案沟通', '已成交'])
                DropdownMenuItem(
                  value: s,
                  child: Text(
                    s.isEmpty ? '全部阶段' : s,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
            onChanged: busy
                ? null
                : (v) {
                    change(() => clientStage = v ?? '');
                    run(orbisLoadCustomers);
                  },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: clientNeed,
            key: ValueKey('need-$clientNeed'),
            isExpanded: true,
            decoration: const InputDecoration(labelText: '需求类型'),
            items: [
              for (final s in ['', '身份规划', '子女教育', '家庭规划', '资产规划'])
                DropdownMenuItem(
                  value: s,
                  child: Text(
                    s.isEmpty ? '全部需求' : s,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
            onChanged: busy
                ? null
                : (v) {
                    change(() => clientNeed = v ?? '');
                    run(orbisLoadCustomers);
                  },
          ),
        ),
      ],
    ),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: busy
            ? null
            : () async {
                final id = await chooseCustomer('meeting');
                if (id != null) await run(() => openCustomer(id));
              },
        icon: const Icon(Icons.person_add_alt, size: 18),
        label: const Text('查找 / 新建客户'),
      ),
    ),
    if (customerRows.isEmpty) empty('没有匹配的客户', '可调整搜索、阶段或需求类型。'),
    for (final c in customerRows)
      surface([
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xffe9eff9),
              child: Text(
                c['alias'].toString().substring(0, 1),
                style: const TextStyle(color: gold),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: InkWell(
                onTap: busy
                    ? null
                    : () => run(() => openCustomer(c['id'].toString())),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c['alias'].toString(),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        badge(c['stage'].toString()),
                        if (c['grade'] == 'focus') badge('重点'),
                        for (final n in c['tags'] as List? ?? [])
                          badge(n.toString()),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      c['last_followup_at'] == null
                          ? '尚未跟进'
                          : '最近跟进 ${stamp(c['last_followup_at'])}',
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: busy
                  ? null
                  : () => run(
                      () =>
                          orbisPin(c['id'].toString(), c['pinned_at'] == null),
                    ),
              tooltip: c['pinned_at'] == null ? '置顶客户' : '取消置顶',
              icon: Icon(
                c['pinned_at'] == null
                    ? Icons.push_pin_outlined
                    : Icons.push_pin,
                color: c['pinned_at'] == null ? muted : gold,
                size: 20,
              ),
            ),
          ],
        ),
      ]),
    if (customerMore)
      TextButton(
        onPressed: busy
            ? null
            : () => run(() => orbisLoadCustomers(more: true)),
        child: const Text('加载更多客户'),
      ),
  ]);

  Widget orbisCustomer() {
    final profile = currentCustomer['profile_jsonb'] as Map? ?? {};
    final events =
        <Map<String, dynamic>>[
          for (final f in followups)
            {...f, '_kind': 'followup', '_time': f['created_at']},
          for (final s in sessions)
            {
              ...Map<String, dynamic>.from(s as Map),
              '_kind': 'meeting',
              '_time': s['created_at'],
            },
          for (final p in customerDocuments)
            {
              ...Map<String, dynamic>.from(p as Map),
              '_kind': 'report',
              '_time': p['created_at'],
            },
          for (final p in reports)
            {
              ...Map<String, dynamic>.from(p as Map),
              '_kind': 'document',
              '_time': p['created_at'],
            },
        ]..sort(
          (a, b) => (b['_time'] ?? '').toString().compareTo(
            (a['_time'] ?? '').toString(),
          ),
        );
    return list([
      heading(customerName, subtitle: currentCustomer['stage']?.toString()),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (currentCustomer['grade'] == 'focus') badge('重点客户'),
          for (final n in currentCustomer['tags'] as List? ?? [])
            badge(n.toString()),
        ],
      ),
      const SizedBox(height: 20),
      pair(
        button('开始会谈', Icons.mic_none, busy ? null : () => begin('meeting')),
        button(
          '记录跟进',
          Icons.edit_outlined,
          busy ? null : () => begin('followup'),
          secondary: true,
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: busy ? null : addTask,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('安排待办'),
        ),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final s in ['概览', '动态', '资料', '会谈'])
            ChoiceChip(
              label: Text(s),
              selected: filter == s,
              onSelected: (_) => change(() => filter = s),
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (filter == '概览') ...[
        surface([
          const Text(
            '客户关注',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          Text(
            profile['goal']?.toString().isNotEmpty == true
                ? profile['goal'].toString()
                : '目标待了解',
            style: const TextStyle(height: 1.9),
          ),
          const SizedBox(height: 8),
          Text(
            profile['concern']?.toString() ?? '顾虑待了解',
            style: const TextStyle(color: muted, height: 1.9),
          ),
        ]),
        for (final t in tasks.where((t) => t['status'] != 'done'))
          orbisTaskTile(t, 'client'),
        if (tasks.where((t) => t['status'] != 'done').isEmpty)
          empty('下一步尚待安排', '记录跟进或安排待办，让下一次联系更明确。'),
      ],
      if (filter == '动态') ...[
        if (events.isEmpty) empty('还没有客户动态', '跟进、会谈和文档会按发生时间留在这里。'),
        for (final e in events)
          surface([
            Text(
              stamp(e['_time']),
              style: const TextStyle(color: muted, fontSize: 11),
            ),
            const SizedBox(height: 8),
            if (e['_kind'] == 'meeting')
              row(
                '会谈 · ${status(e['status'])}',
                e['summary']?.toString() ?? '查看会谈详情',
                () => run(() => openSession(e['id'].toString())),
              ),
            if (e['_kind'] == 'report')
              row(
                '${e['audience'] == 'client' ? '客户建议书' : '顾问复盘'} V${e['version']}',
                '查看对应会谈与文档',
                () => run(() async {
                  await openSession(e['session_id'].toString());
                  sessionTab = 1;
                }),
              ),
            if (e['_kind'] == 'document')
              row(
                '历史方案 V${e['version']}',
                '客户件与顾问件',
                () => navigate('legacy-reports'),
              ),
            if (e['_kind'] == 'followup') ...[
              Text(
                '${e['channel']}跟进 · ${e['author']}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Text(e['body'].toString(), style: const TextStyle(height: 1.9)),
              if (e['next_action'] != null)
                Text(
                  '下一步 · ${e['next_action']}',
                  style: const TextStyle(color: gold, fontSize: 12),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (await confirm(
                            '删除这条跟进？',
                            '仅删除此跟进，已安排的待办、会谈及客户资料保留。',
                          )) {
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
                    style: TextStyle(color: Color(0xff9b5050)),
                  ),
                ),
              ),
            ],
          ]),
      ],
      if (filter == '资料') ...[
        surface([
          for (final field in customerFields.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    field.value,
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    profile[field.key]?.toString().isNotEmpty == true
                        ? profile[field.key].toString()
                        : '待补充',
                    style: const TextStyle(height: 1.8),
                  ),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: busy ? null : orbisEditCustomer,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('编辑客户资料'),
          ),
        ]),
      ],
      if (filter == '会谈') ...[
        if (clipCustomer == selected && clip != null)
          surface([
            row(
              recording ? '会谈录音中' : '会谈待上传',
              time(seconds),
              () => navigate('record'),
            ),
          ]),
        for (final s in sessions)
          surface([
            row(
              '会谈 · ${status(s['status'])}',
              stamp(s['created_at']),
              () => run(() => openSession(s['id'].toString())),
            ),
          ]),
        if (sessions.isEmpty) empty('暂无已归档会谈', '可直接为当前客户开始会谈。'),
        if (reports.isNotEmpty)
          TextButton(
            onPressed: () => navigate('legacy-reports'),
            child: const Text('查看历史建议书与顾问简报'),
          ),
      ],
      if (filter == '概览')
        for (final t in tasks.where((t) => t['status'] == 'done'))
          orbisTaskTile(t, 'client'),
    ]);
  }

  Future<void> orbisEditCustomer() async {
    final current = currentCustomer;
    final profile = Map<String, dynamic>.from(
      current['profile_jsonb'] as Map? ?? {},
    );
    final fields = {
      for (final key in customerFields.keys)
        key: TextEditingController(text: profile[key]?.toString() ?? ''),
    };
    final name = TextEditingController(text: customerName),
        needs = TextEditingController(
          text: (current['tags'] as List? ?? []).join('、'),
        );
    var stage = ['初次接触', '需求沟通', '方案沟通', '已成交'].contains(current['stage'])
        ? current['stage'].toString()
        : '初次接触';
    var focus = current['grade'] == 'focus', saving = false;
    String error = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (ctx, update) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * .8,
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      '客户资料',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      children: [
                        TextField(
                          controller: name,
                          decoration: const InputDecoration(labelText: '客户称呼'),
                          maxLength: 60,
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: stage,
                          decoration: const InputDecoration(labelText: '客户阶段'),
                          items: [
                            for (final s in ['初次接触', '需求沟通', '方案沟通', '已成交'])
                              DropdownMenuItem(value: s, child: Text(s)),
                          ],
                          onChanged: (v) => stage = v ?? stage,
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: focus,
                          onChanged: (v) => update(() => focus = v ?? false),
                          title: const Text('重点客户'),
                        ),
                        TextField(
                          controller: needs,
                          decoration: const InputDecoration(
                            labelText: '需求类型（用顿号分隔）',
                          ),
                        ),
                        for (final field in fields.entries)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: TextField(
                              controller: field.value,
                              minLines: 1,
                              maxLines: 5,
                              maxLength: 3000,
                              decoration: InputDecoration(
                                labelText: customerFields[field.key],
                              ),
                            ),
                          ),
                        if (error.isNotEmpty)
                          Text(
                            error,
                            style: const TextStyle(color: Colors.red),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                update(() {
                                  saving = true;
                                  error = '';
                                });
                                try {
                                  await api!.post('v2/customers/$selected', {
                                    'alias': name.text.trim(),
                                    'stage': stage,
                                    'focus': focus,
                                    'needs': needs.text
                                        .split(RegExp('[,，、]'))
                                        .map((s) => s.trim())
                                        .where((s) => s.isNotEmpty)
                                        .toList(),
                                    'profile': {
                                      ...profile,
                                      for (final f in fields.entries)
                                        f.key: f.value.text.trim(),
                                    },
                                    'revision': current['revision'],
                                  });
                                  if (ctx.mounted) Navigator.pop(ctx);
                                } on Failure catch (e) {
                                  update(() {
                                    saving = false;
                                    error = e.message;
                                  });
                                } catch (_) {
                                  update(() {
                                    saving = false;
                                    error = '未保存，当前内容保留，请重试。';
                                  });
                                }
                              },
                        child: Text(saving ? '正在保存…' : '保存资料'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    for (final c in [...fields.values, name, needs]) {
      c.dispose();
    }
    await run(() async {
      await loadCustomer();
      await refresh();
    });
  }

  Widget orbisTask() {
    final t = taskDetail!;
    return list([
      heading(
        t['content'].toString(),
        subtitle: t['customer_name']?.toString() ?? people[t['customer_id']],
      ),
      badge(t['status'] == 'done' ? '已完成' : '待处理'),
      surface([
        Text('处理时间 · ${t['due_date']} ${t['due_time'] ?? ''}'),
        const SizedBox(height: 18),
        const Text('安排来源', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 9),
        Text(
          t['source_deleted'] == true
              ? '原跟进已删除，此安排保留。'
              : t['source_body']?.toString() ?? '客户档案内的主动安排',
          style: const TextStyle(height: 1.9),
        ),
      ]),
      const SizedBox(height: 24),
      button(
        '查看客户档案',
        Icons.person_outline,
        busy
            ? null
            : () => run(() => openCustomer(t['customer_id'].toString())),
        secondary: true,
      ),
      const SizedBox(height: 12),
      if (t['status'] != 'done')
        button(
          '标记已完成',
          Icons.check,
          busy ? null : () => run(() => orbisUpdateTask(t, done: true)),
        ),
      const SizedBox(height: 10),
      button(
        t['status'] == 'done' ? '恢复未完成并调整时间' : '调整处理时间',
        Icons.schedule,
        busy ? null : () => orbisReschedule(t),
        secondary: true,
      ),
      const SizedBox(height: 20),
      TextButton(
        onPressed: busy
            ? null
            : () async {
                if (await confirm('删除这个待办？', '工作台和客户页同步移除此安排，原始跟进与会谈保留。')) {
                  await run(() async {
                    await api!.post('v2/tasks/${t['id']}/delete', {});
                    await refresh();
                    if (selected != null) await loadCustomer();
                    page = taskOrigin;
                  });
                }
              },
        child: const Text('删除此待办', style: TextStyle(color: Color(0xff9b5050))),
      ),
    ]);
  }

  Future<void> orbisUpdateTask(
    Map<String, dynamic> t, {
    bool done = false,
    String? day,
    String? at,
  }) async {
    await api!.post('v2/tasks/${t['id']}', {
      'status': done ? 'done' : 'open',
      'due_date': day ?? t['due_date'],
      'due_time': at ?? t['due_time']?.toString().substring(0, 5),
      'revision': t['revision'] ?? 1,
    });
    await refresh();
    if (selected != null) await loadCustomer();
    page = taskOrigin;
  }

  Future<void> orbisReschedule(Map<String, dynamic> t) async {
    final date = await showDatePicker(
      context: context,
      initialDate:
          DateTime.tryParse(t['due_date'].toString()) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final at = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (at == null || !mounted) return;
    await run(
      () => orbisUpdateTask(
        t,
        day: date.toIso8601String().substring(0, 10),
        at: '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
      ),
    );
  }

  Widget orbisMeetings() => list([
    heading('会谈', subtitle: '每一次沟通，都留下清晰的下一步'),
    rootSearch(meetingSearch, '搜索客户或主要议题', orbisLoadMeetings),
    const SizedBox(height: 14),
    Wrap(
      spacing: 6,
      children: [
        for (final p in {
          'all': '全部时间',
          'week': '近7天',
          'month': '本月',
          'custom': '自定义',
        }.entries)
          ChoiceChip(
            label: Text(p.value),
            selected: meetingPeriod == p.key,
            onSelected: busy
                ? null
                : (_) async {
                    if (p.key == 'custom') {
                      final range = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                        initialDateRange: meetingRange,
                      );
                      if (range == null) return;
                      meetingRange = range;
                    }
                    change(() => meetingPeriod = p.key);
                    await run(orbisLoadMeetings);
                  },
          ),
      ],
    ),
    if (clip != null)
      surface([
        row(
          recording ? '会谈录音中' : '待上传会谈',
          '${people[clipCustomer]} · ${time(seconds)}',
          () => navigate('record'),
        ),
      ]),
    if (meetingRows.isEmpty) empty('暂未找到会谈', '可以调整关键词或时间范围。'),
    for (final s in meetingRows)
      surface([
        InkWell(
          onTap: busy ? null : () => run(() => openSession(s['id'].toString())),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s['alias'].toString(),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  badge(status(s['status'])),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                stamp(s['created_at']),
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              const SizedBox(height: 12),
              Text(
                s['summary']?.toString().isNotEmpty == true
                    ? s['summary'].toString()
                    : '主要议题待整理',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(height: 1.8, fontSize: 13),
              ),
            ],
          ),
        ),
      ]),
    if (meetingMore)
      TextButton(
        onPressed: busy ? null : () => run(() => orbisLoadMeetings(more: true)),
        child: const Text('加载更多会谈'),
      ),
  ]);

  Widget orbisSession() {
    final s = sessionData!, slots = s['slots_jsonb'] as Map? ?? {};
    final blocks = slots['__report_blocks'] as Map? ?? {},
        client = blocks['client'] as Map? ?? {},
        advisor = blocks['advisor'] as Map? ?? {};
    return list([
      heading(
        customerName,
        subtitle:
            '${stamp(s['created_at'])}${s['duration_seconds'] == null ? '' : ' · ${time((s['duration_seconds'] as num).toInt())}'}',
      ),
      Row(
        children: [
          const Expanded(
            child: Text(
              '主要议题',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          badge(status(s['status'])),
        ],
      ),
      const SizedBox(height: 12),
      Text(
        slots['核心目标']?.toString() ?? '待整理本次主要议题',
        style: const TextStyle(height: 1.8),
      ),
      MeetingAudioPlayer(
        key: ValueKey(sessionId),
        api: api!,
        sessionId: sessionId!,
        mime: s['mime_type']?.toString() ?? 'audio/mp4',
        recording: recording,
        controller: audioController,
      ),
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 0, label: Text('AI详情')),
          ButtonSegment(value: 1, label: Text('AI文档')),
          ButtonSegment(value: 2, label: Text('原音文本')),
        ],
        selected: {sessionTab},
        onSelectionChanged: (v) => change(() => sessionTab = v.first),
      ),
      if (sessionTab == 0) ...[
        if (s['status'] != 'ready')
          surface([
            Text(
              s['summary']?.toString() ?? '原音已保存，正在整理。',
              style: const TextStyle(height: 1.9),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await api!.analyze(sessionId!);
                      await openSession(sessionId!);
                    }),
              child: const Text('重新整理 / 查看进度'),
            ),
          ]),
        if (s['status'] == 'ready') ...[
          surface([
            const Text(
              '沟通主题总结',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
            ),
            const SizedBox(height: 12),
            Text(
              s['summary']?.toString() ?? '',
              style: const TextStyle(height: 1.9),
            ),
          ]),
          if ((client['priorities'] as List? ?? []).isNotEmpty)
            surface([
              const Text(
                '本次关注与沟通亮点',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
              ),
              for (final item in client['priorities'] as List)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '${item['title']}\n${item['detail']}',
                    style: const TextStyle(height: 1.9),
                  ),
                ),
            ]),
          for (final section in {
            'coaching_keep': '做得好的一面',
            'coaching_improve': '待改进的一面',
            'follow_questions': '下次可以怎么问',
          }.entries)
            surface([
              Text(
                section.value,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 17,
                ),
              ),
              if ((advisor[section.key] as List? ?? []).isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    '尚无结构化内容，请结合原音核对。',
                    style: TextStyle(color: muted),
                  ),
                ),
              for (final item in advisor[section.key] as List? ?? [])
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '${item['title'] ?? ''}\n${item['detail'] ?? item['words'] ?? ''}${item['record'] == null ? '' : '\n${item['record']}'}',
                    style: const TextStyle(height: 1.9),
                  ),
                ),
            ]),
          surface([
            const Text(
              '下一次与注意事项',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
            ),
            const SizedBox(height: 10),
            Text(
              '${slots['__client_actions'] ?? slots['下次联系'] ?? '待确认下次讨论事项。'}\n${slots['__advisor_notes'] ?? ''}',
              style: const TextStyle(height: 1.9),
            ),
          ]),
        ],
      ],
      if (sessionTab == 1) ...orbisDocumentCards(),
      if (sessionTab == 2) ...[
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Text(
                '对话阅读版',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton.icon(
              onPressed: (s['transcript_jsonb'] as List? ?? []).isEmpty
                  ? null
                  : () async {
                      final text = (s['transcript_jsonb'] as List)
                          .map(
                            (t) =>
                                '[${time(((t['start_ms'] as num? ?? 0) / 1000).floor())}] ${t['speaker']?.toString().isNotEmpty == true ? t['speaker'] : '未区分说话人'}：\n${t['text']}',
                          )
                          .join('\n\n');
                      await Clipboard.setData(
                        ClipboardData(
                          text:
                              '$customerName · ${stamp(s['created_at'])}\n\n$text',
                        ),
                      );
                      change(() => message = '原音文本已复制。');
                    },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('一键复制'),
            ),
          ],
        ),
        if ((s['transcript_jsonb'] as List? ?? []).isEmpty)
          empty('暂未提供原音文本', '转写完成后会按原始说话人和时间点展示。'),
        for (final t in s['transcript_jsonb'] as List? ?? [])
          surface([
            Row(
              children: [
                Expanded(
                  child: Text(
                    t['speaker']?.toString().isNotEmpty == true
                        ? t['speaker'].toString()
                        : '未区分说话人',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: recording
                      ? null
                      : () => audioController.seek(
                          ((t['start_ms'] as num? ?? 0) / 1000).toDouble(),
                        ),
                  child: Text(
                    time(((t['start_ms'] as num? ?? 0) / 1000).floor()),
                  ),
                ),
              ],
            ),
            Text(
              t['text'].toString(),
              style: const TextStyle(fontSize: 15, height: 2),
            ),
          ]),
      ],
      const SizedBox(height: 28),
      const Divider(),
      TextButton(
        onPressed: busy
            ? null
            : () async {
                if (await confirm(
                  '删除本次会谈？',
                  '将删除关联原音、原音文本、AI整理、客户建议书和顾问复盘，相关访问链接失效。客户与独立跟进/待办保留。',
                )) {
                  await run(() async {
                    await MeetingAudioPlayer.stop();
                    await api!.post('v2/sessions/$sessionId/delete', {});
                    sessionData = null;
                    sessionId = null;
                    documents = [];
                    if (sessionOrigin == 'client') {
                      await loadCustomer();
                      page = 'client';
                    } else {
                      await orbisLoadMeetings();
                      page = 'reports';
                    }
                  });
                }
              },
        child: const Text('删除本次会谈', style: TextStyle(color: Color(0xff9b5050))),
      ),
    ]);
  }

  List<Widget> orbisDocumentCards() => [
    if (sessionData!['status'] != 'ready')
      empty('文档内容尚未整理完成', '原音转写和AI分析完成后，再核对文档。'),
    if (sessionData!['status'] == 'ready')
      for (final audience in ['client', 'advisor'])
        surface([
          Text(
            audience == 'client' ? '客户建议书' : '销售顾问复盘',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            '${audience == 'client' ? '完整9页' : '完整7页 · 仅内部'} · 逐页文字、表格与素材可编辑',
            style: const TextStyle(color: muted, fontSize: 11),
          ),
          const SizedBox(height: 16),
          button(
            '编辑全部${audience == 'client' ? 9 : 7}页',
            Icons.edit_outlined,
            busy ? null : () => orbisEditReport(audience),
            secondary: true,
          ),
          if (audience == 'client')
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (await confirm(
                        '重新生成内容草稿？',
                        '使用本次会谈原音文本重新整理客户件，不重新转写，也不覆盖已保存版本或顾问复盘。',
                      )) {
                        await orbisEditReport(audience, regenerate: true);
                      }
                    },
              child: const Text('手动重新生成建议书'),
            ),
          for (final p
              in documents.where((p) => p['audience'] == audience).take(1)) ...[
            const SizedBox(height: 10),
            Text(
              'V${p['version']} · ${p['revoked'] == true ? '链接已撤销' : '已保存'}',
              style: const TextStyle(color: gold, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => run(() => previewSavedReport(api!, p)),
                  child: const Text('查看 PDF'),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () =>
                            run(() => previewSavedReport(api!, p, pdf: false)),
                  child: const Text('打开 H5'),
                ),
                TextButton.icon(
                  onPressed: () => copyReportLink(p),
                  icon: const Icon(Icons.link, size: 16),
                  label: const Text('复制 H5 链接'),
                ),
              ],
            ),
            if (audience == 'client' && p['revoked'] != true)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm(
                          '生成客户访问链接？',
                          '请先核对本版本内容。链接7天有效，旧版内容保持，顾问复盘不会公开。',
                        )) {
                          await run(() async {
                            final shared = await api!.post(
                              'v2/reports/${p['id']}/share',
                              {'confirmed': true, 'days': 7},
                            );
                            await Clipboard.setData(
                              ClipboardData(text: shared['url'].toString()),
                            );
                            await orbisLoadDocuments();
                            message = '本版本客户链接已复制。';
                          });
                        }
                      },
                child: const Text('确认并生成客户链接'),
              ),
            if (p['published'] == true && p['revoked'] != true)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm(
                          '撤销此版本链接？',
                          '客户将不能继续通过此链接查看；已下载文件无法远程撤回。',
                        )) {
                          await run(() async {
                            await api!.post('v2/reports/${p['id']}/revoke', {});
                            await orbisLoadDocuments();
                          });
                        }
                      },
                child: const Text('撤销客户链接'),
              ),
          ],
          if (documents.where((p) => p['audience'] == audience).isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'AI内容已形成草稿，核对后保存为首个文档版本。',
                style: TextStyle(color: muted, fontSize: 12, height: 1.8),
              ),
            ),
        ]),
  ];
  Future<void> orbisEditReport(
    String audience, {
    bool regenerate = false,
  }) async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => ReportEditor(
          api: api!,
          sessionId: sessionId!,
          audience: audience,
          regenerate: regenerate,
        ),
      ),
    );
    if (result != null && mounted) {
      await run(() async {
        await orbisLoadDocuments();
        message = '已保存新版本，旧版内容与链接保留。';
      });
    }
  }

  Widget orbisMine() => list([
    heading(
      myInfo['name']?.toString() ?? api!.advisorName,
      subtitle: myInfo['login']?.toString() ?? account.text.trim(),
    ),
    surface([
      const Text('员工账号', style: TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 7),
      Text(
        myInfo['login']?.toString() ?? account.text.trim(),
        style: const TextStyle(fontSize: 18),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: recording || busy ? null : orbisPassword,
        icon: const Icon(Icons.password),
        label: const Text('修改密码'),
      ),
    ]),
    surface([
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [const Text('客户数量'), Text('${myStats['customers'] ?? '—'}')],
      ),
      const Divider(height: 30),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [const Text('会谈次数'), Text('${myStats['meetings'] ?? '—'}')],
      ),
      const Divider(height: 30),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('本人资料存储'),
          Text(
            myStats['total_bytes'] == null
                ? '—'
                : bytesLabel(myStats['total_bytes'] as num),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        myStats['storage_complete'] == false
            ? '部分历史文件暂未汇总，可刷新重试。'
            : '统计本人名下客户原音与文档的存储占用。',
        style: const TextStyle(color: muted, fontSize: 11),
      ),
    ]),
    row(
      '版本',
      'Orbis 1.3.0 (5)',
      () => showAboutDialog(
        context: context,
        applicationName: 'Orbis',
        applicationVersion: '1.3.0 (5)',
      ),
    ),
    const SizedBox(height: 20),
    button(
      '退出登录',
      Icons.logout,
      busy
          ? null
          : () async {
              if (recording) {
                navigate('record');
                return;
              }
              if (await confirm('退出员工账号？', '本机未上传资料保留，原账号登录后继续。')) {
                await run(() async {
                  await saveWorkspace();
                  await api!.logout();
                  await LocalState.clearSession(host.text, account.text.trim());
                  api = null;
                  people = {};
                  workspace = {'drafts': <String, dynamic>{}};
                  clip = null;
                  clipCustomer = null;
                  selected = null;
                  page = 'home';
                });
              }
            },
      secondary: true,
    ),
  ]);

  Future<void> orbisPassword() async {
    final current = TextEditingController(),
        next = TextEditingController(),
        confirmNext = TextEditingController();
    String error = '';
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('修改密码'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in {
                  current: '当前密码',
                  next: '新密码（8–64位）',
                  confirmNext: '再次输入新密码',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      controller: item.key,
                      obscureText: true,
                      decoration: InputDecoration(labelText: item.value),
                    ),
                  ),
                if (error.isNotEmpty)
                  Text(error, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (next.text != confirmNext.text ||
                          next.text.length < 8 ||
                          next.text.length > 64) {
                        update(() => error = '请填写8–64位一致的新密码。');
                        return;
                      }
                      update(() => saving = true);
                      try {
                        await saveWorkspace();
                        await api!.post('v2/me/password', {
                          'current': current.text,
                          'password': next.text,
                        });
                        await LocalState.clearSession(
                          host.text,
                          account.text.trim(),
                        );
                        change(() {
                          api = null;
                          page = 'home';
                          message = '密码已修改，请重新登录。';
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                      } on Failure catch (e) {
                        update(() {
                          saving = false;
                          error = e.message;
                        });
                      } catch (_) {
                        update(() {
                          saving = false;
                          error = '修改未完成，请重试。';
                        });
                      }
                    },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    for (final c in [current, next, confirmNext]) {
      c.dispose();
    }
  }

  Future<void> orbisCancelRecording() async {
    if (!await confirm('取消本次会谈记录？', '本次未保存原音和重点标记将被放弃，无法恢复。客户档案与已归档会谈保留。')) {
      return;
    }
    stopping = true;
    try {
      if (recording) await recorder?.cancel();
    } finally {
      stopping = false;
      recording = false;
      MeetingAudioPlayer.microphoneActive = false;
      paused = false;
      watch.stop();
      ticker?.cancel();
    }
    if (clip != null && await clip!.exists()) await clip!.delete();
    clip = null;
    clipCustomer = null;
    clipId = null;
    seconds = 0;
    size = 0;
    consent = false;
    await saveWorkspace();
    page = meetingFromCustomer ? 'client' : 'home';
    message = '本次未保存记录已取消。';
  }
}
