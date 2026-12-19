part of 'main.dart';

/// 逐屏采用已确认的21版原型尺寸和层级；业务操作继续使用真实接口。
extension _PrototypeViews on _FieldShellState {
  Widget pCircle(IconData icon, VoidCallback? onTap, String label) => SizedBox(
    width: 44,
    height: 44,
    child: IconButton(
      onPressed: onTap,
      tooltip: label,
      icon: Icon(icon, size: 21, color: navy),
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        side: const BorderSide(color: rule),
        shape: const CircleBorder(),
      ),
    ),
  );
  Widget pText(
    String text, {
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color color = navy,
    double height = 1.5,
  }) => Text(
    text,
    style: TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    ),
  );
  Widget pTitle(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 33,
      fontWeight: FontWeight.w700,
      letterSpacing: -1,
      height: 1.25,
    ),
  );
  Widget pBox(
    List<Widget> children, {
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
    EdgeInsetsGeometry? margin,
  }) => Container(
    padding: padding,
    margin: margin,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget pPill(
    String text, {
    VoidCallback? onTap,
    bool selected = false,
    IconData? icon,
    bool border = false,
    bool compact = false,
    bool trailing = false,
  }) => Material(
    color: selected ? raised : Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: border ? const BorderSide(color: rule) : BorderSide.none,
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 13,
          vertical: compact ? 6 : 12,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null && !trailing) ...[
              Icon(icon, size: compact ? 13 : 18, color: navy),
              const SizedBox(width: 7),
            ],
            pText(
              text,
              size: compact ? 11 : 12,
              weight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? gold : muted,
            ),
            if (icon != null && trailing) ...[
              const SizedBox(width: 5),
              Icon(icon, size: compact ? 13 : 18, color: gold),
            ],
          ],
        ),
      ),
    ),
  );
  Widget pBadge(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: raised,
      borderRadius: BorderRadius.circular(12),
    ),
    child: pText(text, size: 10, color: gold, weight: FontWeight.w600),
  );
  String pDay(dynamic value, {bool at = false}) {
    final day = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (day == null) return '';
    return '${day.month}月${day.day}日${at ? ' ${day.hour.toString().padLeft(2, '0')}:${day.minute.toString().padLeft(2, '0')}' : ''}';
  }

  Widget pAvatar(String name, {bool large = false}) => Container(
    width: large ? 66 : 45,
    height: large ? 66 : 45,
    decoration: BoxDecoration(
      color: large ? gold : raised,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: pText(
      name.isEmpty ? '客' : name.characters.first,
      size: large ? 26 : 18,
      weight: FontWeight.w700,
      color: large ? Colors.white : navy,
    ),
  );
  Widget pRootTitle(String title, String count, {Widget? action}) => SizedBox(
    height: 64,
    child: Row(
      children: [
        pTitle(title),
        if (count.isNotEmpty) ...[
          const SizedBox(width: 7),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: pText(
              count,
              size: 11,
              color: muted,
              weight: FontWeight.w600,
            ),
          ),
        ],
        const Spacer(),
        ?action,
      ],
    ),
  );
  Widget pSearch(
    TextEditingController controller,
    String hint,
    Future<void> Function() action,
  ) => SizedBox(
    height: 48,
    child: TextField(
      controller: controller,
      style: const TextStyle(fontSize: 14),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: muted),
        prefixIcon: const Icon(CupertinoIcons.search, size: 20),
        contentPadding: const EdgeInsets.symmetric(
          vertical: 12,
          horizontal: 14,
        ),
      ),
      onSubmitted: (_) => run(action),
      onChanged: (_) {
        searchDelay?.cancel();
        searchDelay = Timer(
          const Duration(milliseconds: 350),
          () => run(action),
        );
      },
    ),
  );
  Widget pEmpty(String title, String note) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 15),
    child: Column(
      children: [
        pText(title, size: 19, weight: FontWeight.w600),
        const SizedBox(height: 8),
        pText(note, size: 12, color: muted),
      ],
    ),
  );
  Widget pTabs(
    List<String> labels,
    int active,
    void Function(int) changeTab, {
    bool strip = false,
  }) => Container(
    padding: strip ? const EdgeInsets.all(4) : EdgeInsets.zero,
    decoration: strip
        ? BoxDecoration(color: raised, borderRadius: BorderRadius.circular(16))
        : const BoxDecoration(
            border: Border(bottom: BorderSide(color: rule)),
          ),
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Material(
              color: strip && active == i ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: () => changeTab(i),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: !strip && active == i
                      ? const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: gold, width: 3),
                          ),
                        )
                      : null,
                  child: pText(
                    labels[i],
                    size: 12,
                    color: active == i ? navy : muted,
                    weight: active == i ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget prototypeNavigation(int tab) => Container(
    key: const ValueKey('orbis-navigation'),
    decoration: const BoxDecoration(
      color: cream,
      border: Border(top: BorderSide(color: rule)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Material(
                    color: tab == i ? raised : Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      key: ValueKey(
                        'nav-${['customers', 'home', 'reports'][i]}',
                      ),
                      onTap: busy
                          ? null
                          : () => navigate(['customers', 'home', 'reports'][i]),
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              [
                                CupertinoIcons.person_2,
                                CupertinoIcons.house,
                                CupertinoIcons.chat_bubble_text,
                              ][i],
                              size: 22,
                              color: tab == i ? gold : muted,
                            ),
                            const SizedBox(height: 4),
                            pText(
                              ['客户', '工作台', '会谈'][i],
                              size: 11,
                              color: tab == i ? gold : muted,
                              weight: tab == i
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget prototypeHome() => list([
    Padding(
      padding: const EdgeInsets.only(top: 17, bottom: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            openTaskCount.toString().padLeft(2, '0'),
            style: const TextStyle(
              color: gold,
              fontSize: 68,
              fontWeight: FontWeight.w600,
              letterSpacing: -4,
              height: 1,
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                pTitle('工作台'),
                const SizedBox(height: 6),
                pText(
                  '${pDay(today)} · $openTaskCount 项待处理',
                  size: 12,
                  color: muted,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    Material(
      color: raised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: rule),
      ),
      child: InkWell(
        onTap: busy ? null : () => begin('meeting'),
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    pText('开始会谈', size: 24, weight: FontWeight.w700),
                    const SizedBox(height: 5),
                    pText('选择客户，专注这次沟通', size: 11, color: muted),
                  ],
                ),
              ),
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: gold,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  CupertinoIcons.mic,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    const SizedBox(height: 22),
    Row(
      children: [
        for (final done in [false, true])
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Material(
              color: tasksDone == done ? navy : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: busy
                    ? null
                    : () {
                        change(() => tasksDone = done);
                        run(refresh);
                      },
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: pText(
                    done ? '已完成' : '待处理',
                    size: 12,
                    color: tasksDone == done ? Colors.white : muted,
                    weight: tasksDone == done
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
        const Spacer(),
        pText('${todayTasks.length} 项', size: 11, color: muted),
      ],
    ),
    const SizedBox(height: 12),
    if (todayTasks.isEmpty)
      pEmpty(
        tasksDone ? '还没有完成的事项' : '安排都处理好了',
        tasksDone ? '完成的安排会留在这里，可以重新调整时间。' : '客户里的明确安排，会显示在这里。',
      ),
    for (final task in todayTasks) prototypeTaskCard(task, 'home'),
    if (clip != null)
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: pPill(
          recording ? '会谈录音中 · ${time(seconds)}' : '有一段录音待上传',
          icon: CupertinoIcons.mic,
          onTap: () => navigate('record'),
          selected: true,
        ),
      ),
  ]);

  Widget prototypeTaskCard(
    Map<String, dynamic> task,
    String origin,
  ) => Container(
    constraints: const BoxConstraints(minHeight: 112),
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: task['status'] == 'done' ? '恢复并调整时间' : '标记已完成',
              onPressed: busy
                  ? null
                  : () async {
                      taskOrigin = origin;
                      if (task['status'] == 'done') {
                        await orbisReschedule(task);
                      } else {
                        await run(() => orbisUpdateTask(task, done: true));
                      }
                    },
              icon: Icon(
                task['status'] == 'done'
                    ? CupertinoIcons.check_mark_circled_solid
                    : CupertinoIcons.circle,
                size: 24,
                color: task['status'] == 'done' ? gold : muted,
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: InkWell(
              onTap: busy
                  ? null
                  : () {
                      taskDetail = task;
                      taskOrigin = origin;
                      navigate('task');
                    },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  pText(task['content'].toString(), weight: FontWeight.w600),
                  const SizedBox(height: 6),
                  pText(
                    '${task['customer_name'] ?? people[task['customer_id']] ?? '客户'} · ${task['source_deleted'] == true
                        ? '原跟进已删除'
                        : task['source_followup_id'] != null
                        ? '${pDay(task['source_created_at'])} · ${task['source_channel'] ?? '跟进'}'
                        : '客户内安排'}',
                    size: 11,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Column(
            children: [
              pText(
                task['due_time']?.toString().substring(0, 5) ?? '',
                size: 10,
                color: muted,
              ),
              InkWell(
                onTap: busy
                    ? null
                    : () {
                        taskDetail = task;
                        taskOrigin = origin;
                        navigate('task');
                      },
                child: const Icon(
                  CupertinoIcons.chevron_right,
                  size: 18,
                  color: muted,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> pCreateCustomer() async {
    final name = TextEditingController();
    String error = '';
    bool saving = false;
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (c, update) => Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            10,
            22,
            MediaQuery.viewInsetsOf(c).bottom + 28,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pTitle('新建客户'),
              const SizedBox(height: 20),
              TextField(
                controller: name,
                autofocus: true,
                maxLength: 24,
                decoration: const InputDecoration(labelText: '客户称呼'),
              ),
              if (error.isNotEmpty)
                pText(error, size: 12, color: const Color(0xff9b5050)),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (name.text.trim().isEmpty) {
                          update(() => error = '请填写客户称呼');
                          return;
                        }
                        update(() => saving = true);
                        try {
                          final created = await api!.create(name.text.trim());
                          if (c.mounted) Navigator.pop(c, created);
                        } on Failure catch (e) {
                          update(() {
                            saving = false;
                            error = e.message;
                          });
                        }
                      },
                child: const Text('建立客户档案'),
              ),
            ],
          ),
        ),
      ),
    );
    name.dispose();
    if (id != null && mounted) {
      await run(() async {
        await refresh();
        await openCustomer(id);
      });
    }
  }

  Future<void> pCustomerFilters() async {
    var stage = clientStage, need = clientNeed;
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (c, update) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pTitle('筛选客户'),
                const SizedBox(height: 22),
                DropdownButtonFormField<String>(
                  initialValue: stage,
                  decoration: const InputDecoration(labelText: '客户阶段'),
                  items: [
                    for (final v in ['', '初次接触', '需求沟通', '方案沟通', '已成交'])
                      DropdownMenuItem(
                        value: v,
                        child: Text(v.isEmpty ? '全部阶段' : v),
                      ),
                  ],
                  onChanged: (v) => update(() => stage = v ?? ''),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: need,
                  decoration: const InputDecoration(labelText: '客户需求类型'),
                  items: [
                    for (final v in [
                      '',
                      '身份规划',
                      '香港身份',
                      '子女教育',
                      '家庭规划',
                      '资产规划',
                    ])
                      DropdownMenuItem(
                        value: v,
                        child: Text(v.isEmpty ? '全部需求' : v),
                      ),
                  ],
                  onChanged: (v) => update(() => need = v ?? ''),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('应用筛选'),
                ),
                TextButton(
                  onPressed: () {
                    stage = '';
                    need = '';
                    Navigator.pop(c, true);
                  },
                  child: const Text('清除筛选'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result == true) {
      change(() {
        clientStage = stage;
        clientNeed = need;
      });
      await run(orbisLoadCustomers);
    }
  }

  Widget prototypeCustomers() => list([
    pRootTitle(
      '客户',
      '${customerRows.length}',
      action: pCircle(
        CupertinoIcons.plus,
        busy ? null : pCreateCustomer,
        '新建客户',
      ),
    ),
    pSearch(customerSearch, '搜索姓名、需求关键词', orbisLoadCustomers),
    const SizedBox(height: 12),
    Row(
      children: [
        for (final entry in {
          'all': '全部',
          'focus': '重点客户',
          'recent': '最近跟进',
        }.entries)
          Expanded(
            child: pPill(
              entry.value,
              selected: clientMode == entry.key,
              onTap: busy
                  ? null
                  : () {
                      change(() => clientMode = entry.key);
                      run(orbisLoadCustomers);
                    },
            ),
          ),
        pPill(
          '筛选',
          icon: CupertinoIcons.line_horizontal_3_decrease,
          border: clientStage.isNotEmpty || clientNeed.isNotEmpty,
          onTap: busy ? null : pCustomerFilters,
        ),
      ],
    ),
    const SizedBox(height: 12),
    Row(
      children: [
        pText('${customerRows.length} 位客户', size: 11, color: muted),
        const Spacer(),
        pText('置顶优先', size: 11, color: muted),
      ],
    ),
    const SizedBox(height: 12),
    if (customerRows.isEmpty) pEmpty('没有匹配的客户', '调整筛选条件，或新建一位客户。'),
    for (final c in customerRows)
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              pAvatar(c['alias'].toString()),
              const SizedBox(width: 13),
              Expanded(
                child: InkWell(
                  onTap: busy
                      ? null
                      : () => run(() => openCustomer(c['id'].toString())),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      pText(
                        c['alias'].toString(),
                        size: 19,
                        weight: FontWeight.w700,
                      ),
                      const SizedBox(height: 2),
                      pText(
                        (c['tags'] as List? ?? []).join(' · '),
                        size: 12,
                        color: muted,
                      ),
                      const SizedBox(height: 7),
                      pBadge(c['stage']?.toString() ?? '初次接触'),
                      const SizedBox(height: 10),
                      Container(
                        decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: rule)),
                        ),
                        padding: const EdgeInsets.only(top: 10),
                        child: pText(
                          '下一步 · ${c['next_action'] ?? '尚待安排'}',
                          size: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      pText(
                        '最近跟进 ${c['last_followup_at'] == null ? '尚无记录' : pDay(c['last_followup_at'], at: true)}${c['grade'] == 'focus' ? ' · ★ 重点' : ''}',
                        size: 10,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 30,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: c['pinned_at'] == null ? '置顶客户' : '取消置顶',
                  onPressed: busy
                      ? null
                      : () => run(
                          () => orbisPin(
                            c['id'].toString(),
                            c['pinned_at'] == null,
                          ),
                        ),
                  icon: Icon(
                    c['pinned_at'] == null
                        ? CupertinoIcons.pin
                        : CupertinoIcons.pin_fill,
                    size: 20,
                    color: c['pinned_at'] == null ? muted : gold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    if (customerMore)
      TextButton(
        onPressed: busy
            ? null
            : () => run(() => orbisLoadCustomers(more: true)),
        child: const Text('加载更多客户'),
      ),
  ]);

  Future<void> pMeetingFilter() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in {
              'all': '全部时间',
              'week': '最近7天',
              'month': '本月',
              'custom': '自选时间范围',
            }.entries)
              ListTile(
                title: Text(entry.value),
                trailing: meetingPeriod == entry.key
                    ? const Icon(CupertinoIcons.check_mark, color: gold)
                    : null,
                onTap: () => Navigator.pop(ctx, entry.key),
              ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    DateTimeRange? range;
    if (selected == 'custom') {
      range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100),
        initialDateRange: meetingRange,
      );
      if (range == null) return;
    }
    change(() {
      meetingPeriod = selected;
      if (range != null) meetingRange = range;
    });
    await run(orbisLoadMeetings);
  }

  Widget prototypeMeetings() => list([
    pRootTitle(
      '会谈',
      '',
      action: pText('${meetingRows.length} 场', size: 11, color: muted),
    ),
    pSearch(meetingSearch, '搜索客户、主要议题', orbisLoadMeetings),
    const SizedBox(height: 12),
    Row(
      children: [
        pPill(
          meetingPeriod == 'custom' && meetingRange != null
              ? '${pDay(meetingRange!.start)} – ${pDay(meetingRange!.end)}'
              : {'all': '全部时间', 'week': '最近7天', 'month': '本月'}[meetingPeriod] ??
                    '选择时间',
          icon: CupertinoIcons.clock,
          border: true,
          onTap: busy ? null : pMeetingFilter,
        ),
        const Spacer(),
        pText('按会谈时间倒序', size: 11, color: muted),
      ],
    ),
    const SizedBox(height: 20),
    if (meetingRows.isEmpty) pEmpty('还没有会谈记录', '从工作台或客户档案开始一次会谈。'),
    for (final s in meetingRows)
      InkWell(
        onTap: busy ? null : () => run(() => openSession(s['id'].toString())),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: rule)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    pText(s['alias'].toString(), weight: FontWeight.w600),
                    const SizedBox(height: 5),
                    pText(
                      '${stamp(s['created_at'])}${s['duration_seconds'] == null ? '' : ' · ${time((s['duration_seconds'] as num).toInt())}'}',
                      size: 12,
                      color: muted,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s['summary']?.toString().isNotEmpty == true
                          ? s['summary'].toString()
                          : '主要议题待整理',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              pBadge(status(s['status'])),
              const SizedBox(width: 9),
              const Icon(CupertinoIcons.plus, size: 15, color: muted),
            ],
          ),
        ),
      ),
    if (meetingMore)
      TextButton(
        onPressed: busy ? null : () => run(() => orbisLoadMeetings(more: true)),
        child: const Text('加载更多会谈'),
      ),
  ]);
}
