part of 'main.dart';

extension _OrbisViews on _FieldShellState {
  String get customerName =>
      people[selected] ?? currentCustomer['alias']?.toString() ?? '客户';
  bool get customerPinned => currentCustomer['pinned_at'] != null;
  String bytesLabel(num bytes) => bytes < 1048576
      ? '${(bytes / 1024).toStringAsFixed(0)} KB'
      : '${(bytes / 1048576).toStringAsFixed(1)} MB';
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
    if (mounted) change(() => message = pinned ? '客户已置顶。' : '已取消置顶。');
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
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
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
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  Navigator.pop(ctx);
                                  await pDeleteCustomer();
                                },
                          icon: const Icon(
                            CupertinoIcons.trash,
                            size: 16,
                            color: Color(0xffb5472a),
                          ),
                          label: const Text(
                            '删除客户',
                            style: TextStyle(color: Color(0xffb5472a)),
                          ),
                        ),
                      ],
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
      Align(
        alignment: Alignment.centerLeft,
        child: pBadge(t['status'] == 'done' ? '已完成' : '待处理'),
      ),
      const SizedBox(height: 24),
      pTitle(t['content'].toString()),
      const SizedBox(height: 24),
      pBox([
        Row(
          children: [
            pAvatar(
              t['customer_name']?.toString() ??
                  people[t['customer_id']] ??
                  '客户',
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  pText(
                    t['customer_name']?.toString() ??
                        people[t['customer_id']] ??
                        '客户',
                    size: 19,
                    weight: FontWeight.w600,
                  ),
                  pText(
                    '${t['due_date']} · ${t['due_time'] ?? '未指定时间'}',
                    size: 12,
                    color: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ]),
      const SizedBox(height: 24),
      pText('安排来源', size: 19, weight: FontWeight.w600),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: raised,
          border: const Border(left: BorderSide(color: gold, width: 3)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: pText(
          t['source_deleted'] == true
              ? '原跟进已删除，此安排保留。'
              : t['source_body']?.toString() ?? '客户档案内的主动安排',
          size: 13,
          height: 1.8,
        ),
      ),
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

  String _styleLabel(dynamic raw) {
    switch (raw?.toString()) {
      case 'harbour':
        return '维港典藏';
      case 'bontop':
      case 'action':
        return '邦拓国际';
      case 'cycapital':
      case 'warm':
        return '宸曜资本';
      default:
        return '私人银行';
    }
  }

  ({
    Color bg,
    Color bgBottom,
    Color spine,
    Color accent,
    Color titleColor,
    Color subColor,
  })
  _bookPalette(String audience, dynamic styleRaw, bool ready) {
    if (!ready) {
      return (
        bg: const Color(0xfff4f2ed),
        bgBottom: const Color(0xffebe7df),
        spine: const Color(0xffd7d0c3),
        accent: const Color(0xff9a8f7c),
        titleColor: const Color(0xff525d6b),
        subColor: const Color(0xff7d8794),
      );
    }
    if (audience == 'advisor') {
      return (
        bg: const Color(0xff253244),
        bgBottom: const Color(0xff192331),
        spine: const Color(0xff151e2b),
        accent: const Color(0xffd4b57e),
        titleColor: Colors.white,
        subColor: const Color(0xffbcc6d4),
      );
    }
    switch (styleRaw?.toString()) {
      case 'bontop':
      case 'action':
        return (
          bg: const Color(0xff262622),
          bgBottom: const Color(0xff1b1b18),
          spine: const Color(0xffcf4c32),
          accent: const Color(0xffffa88b),
          titleColor: Colors.white,
          subColor: const Color(0xffd5cfc8),
        );
      case 'cycapital':
      case 'warm':
        return (
          bg: const Color(0xfffcf9f1),
          bgBottom: const Color(0xfff1ead9),
          spine: const Color(0xffc9a65d),
          accent: const Color(0xff9b7530),
          titleColor: const Color(0xff242a33),
          subColor: const Color(0xff726d61),
        );
      case 'private':
        return (
          bg: const Color(0xff173e52),
          bgBottom: const Color(0xff102c3b),
          spine: const Color(0xff0d2330),
          accent: const Color(0xffd9c293),
          titleColor: Colors.white,
          subColor: const Color(0xffbdd0d8),
        );
      default:
        // 维港典藏（08 版私行黑金象牙质感）
        return (
          bg: const Color(0xff1c2430),
          bgBottom: const Color(0xff111722),
          spine: const Color(0xffc29b53),
          accent: const Color(0xffe2c892),
          titleColor: Colors.white,
          subColor: const Color(0xffccd2db),
        );
    }
  }

  /// 会谈详情顶部主角：客户建议书 & 销售顾问复盘 立体精装双书架
  Widget orbisBookShelf() {
    final st = sessionData?['status']?.toString() ?? 'archived';
    final isReady = st == 'ready';
    final isProcessing = [
      'transcribing',
      'organizing',
      'analyzing',
      'processing',
      'archived',
    ].contains(st);

    Widget buildBook(String audience) {
      final isClient = audience == 'client';
      final versions = documents
          .where((p) => p['audience'] == audience)
          .toList();
      final latest = versions.firstOrNull;
      final hasDoc = latest != null;
      final styleRaw = latest?['style'] ?? 'harbour';
      final pal = _bookPalette(audience, styleRaw, isReady && hasDoc);
      final hasShare =
          isClient &&
          latest?['published'] == true &&
          latest?['revoked'] != true &&
          (latest?['share_url']?.toString().isNotEmpty ?? false);
      final badgeText = hasDoc
          ? 'V${latest['version']} 已就绪'
          : isProcessing
          ? '生成中'
          : st == 'insufficient'
          ? '待补充'
          : '待生成';

      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('book-$audience'),
            borderRadius: BorderRadius.circular(14),
            onTap: busy
                ? null
                : () {
                    if (!isReady) {
                      change(
                        () => message = st == 'insufficient'
                            ? '本次有效信息不足，暂未生成文档，请先补充沟通。'
                            : '会谈正在自动整理中，完成后将自动呈上精装文档。',
                      );
                      return;
                    }
                    orbisOpenBookSheet(audience);
                  },
            child: Container(
              height: 176,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  bottomLeft: Radius.circular(6),
                  topRight: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [pal.bg, pal.bgBottom],
                ),
                border: Border.all(
                  color: hasDoc && isReady
                      ? pal.accent.withValues(alpha: .38)
                      : const Color(0xffd7d0c3),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xff1b2638).withValues(
                      alpha: hasDoc && isReady ? .18 : .06,
                    ),
                    blurRadius: 14,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 立体书脊压槽
                  Container(
                    width: 10,
                    decoration: BoxDecoration(
                      color: pal.spine,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(5),
                        bottomLeft: Radius.circular(5),
                      ),
                    ),
                  ),
                  Container(
                    width: 1.5,
                    color: Colors.white.withValues(alpha: .16),
                  ),
                  // 精装封面主区
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 11, 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isClient ? 'CLIENT EDITION' : 'INTERNAL',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9,
                                    letterSpacing: 1.1,
                                    fontWeight: FontWeight.w600,
                                    color: pal.accent,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: pal.accent.withValues(alpha: .18),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  badgeText,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: pal.accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: 24,
                            height: 1.5,
                            color: pal.accent.withValues(alpha: .85),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            isClient ? '客户建议书' : '销售顾问复盘',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: pal.titleColor,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            hasDoc
                                ? '${_styleLabel(styleRaw)} · $customerName'
                                : isProcessing
                                ? 'AI 正在精装排版…'
                                : '点击生成精装版',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.35,
                              color: pal.subColor,
                            ),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              if (hasShare) ...[
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xff4cd3a5),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                              ],
                              Expanded(
                                child: Text(
                                  hasDoc
                                      ? (hasShare
                                            ? '已开启链接 · 点击翻阅'
                                            : isClient
                                            ? '点击翻阅 · 分享'
                                            : '点击内部翻阅')
                                      : isReady
                                      ? '点击立即生成'
                                      : '等待整理就绪',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: pal.accent,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Icon(
                                CupertinoIcons.book_fill,
                                size: 13,
                                color: pal.accent.withValues(alpha: .88),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(CupertinoIcons.collections, size: 15, color: gold),
            const SizedBox(width: 6),
            pText('本次会谈专属成果', size: 14, weight: FontWeight.w700),
            const Spacer(),
            pText(
              isReady ? '轻触书封即刻翻阅' : status(st),
              size: 11,
              color: muted,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            buildBook('client'),
            const SizedBox(width: 12),
            buildBook('advisor'),
          ],
        ),
      ],
    );
  }

  /// 点击精装书封弹出的翻阅、分享、换风格与历史版本抽屉
  Future<void> orbisOpenBookSheet(String audience) async {
    final isClient = audience == 'client';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setSheetState) {
          final versions = documents
              .where((p) => p['audience'] == audience)
              .toList();
          final latest = versions.firstOrNull;
          final shareUrl = latest?['share_url']?.toString() ?? '';
          final hasShare =
              isClient &&
              latest?['published'] == true &&
              latest?['revoked'] != true &&
              shareUrl.isNotEmpty;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 2, 22, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isClient ? '客户建议书' : '销售顾问复盘',
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: navy,
                          ),
                        ),
                      ),
                      if (latest != null)
                        pBadge(
                          'V${latest['version']} · ${_styleLabel(latest['style'])}',
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isClient
                        ? '支持 App 内直接预览 H5 / 精装 PDF、一键发给客户，或按需换风格微调。'
                        : '仅顾问内部专阅，绝不向客户公开，可随时查看或编辑出新版。',
                    style: const TextStyle(
                      color: muted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (latest != null) ...[
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      Navigator.pop(ctx);
                                      await run(
                                        () => previewSavedReport(
                                          api!,
                                          latest,
                                          pdf: false,
                                        ),
                                      );
                                    },
                              icon: const Icon(CupertinoIcons.globe, size: 17),
                              label: const Text('查看 H5'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      Navigator.pop(ctx);
                                      await run(
                                        () => previewSavedReport(api!, latest),
                                      );
                                    },
                              icon: const Icon(
                                CupertinoIcons.doc_text,
                                size: 17,
                              ),
                              label: const Text('查看 PDF'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (isClient) ...[
                      const SizedBox(height: 14),
                      if (hasShare) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cream,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: rule),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    CupertinoIcons.link,
                                    size: 15,
                                    color: gold,
                                  ),
                                  const SizedBox(width: 6),
                                  const Expanded(
                                    child: Text(
                                      '客户专属链接（7天有效）',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: navy,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            if (await confirm(
                                              '撤销此版本链接？',
                                              '客户将不能继续通过此链接查看；已下载文件无法远程撤回。',
                                            )) {
                                              await run(() async {
                                                await api!.post(
                                                  'v2/reports/${latest['id']}/revoke',
                                                  {},
                                                );
                                                await orbisLoadDocuments();
                                              });
                                              if (ctx.mounted) {
                                                setSheetState(() {});
                                              }
                                            }
                                          },
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(0, 26),
                                    ),
                                    child: const Text(
                                      '撤销',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Color(0xffb5472a),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () => openInAppShareUrl(shareUrl),
                                child: Text(
                                  shareUrl,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: gold,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () =>
                                          openInAppShareUrl(shareUrl),
                                      icon: const Icon(
                                        CupertinoIcons.eye,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        '打开看客户页',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton.tonalIcon(
                                      onPressed: () async {
                                        await copyReportLink(latest);
                                        if (mounted) {
                                          change(
                                            () =>
                                                message = '客户链接已复制，可直接发给客户。',
                                          );
                                        }
                                        if (ctx.mounted) Navigator.pop(ctx);
                                      },
                                      icon: const Icon(
                                        CupertinoIcons.doc_on_doc,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        '复制给客户',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ] else
                        SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: busy
                                ? null
                                : () async {
                                    if (await confirm(
                                      '生成客户访问链接？',
                                      '确认内容无误后生成 7 天受控分享链接并复制，顾问复盘不会公开。',
                                    )) {
                                      await run(() async {
                                        final shared = await api!.post(
                                          'v2/reports/${latest['id']}/share',
                                          {'confirmed': true, 'days': 7},
                                        );
                                        await Clipboard.setData(
                                          ClipboardData(
                                            text: shared['url'].toString(),
                                          ),
                                        );
                                        await orbisLoadDocuments();
                                        message = '客户链接已生成并复制，可发给客户。';
                                      });
                                      if (ctx.mounted) setSheetState(() {});
                                    }
                                  },
                            icon: const Icon(CupertinoIcons.share, size: 16),
                            label: const Text('生成客户分享链接并复制'),
                          ),
                        ),
                    ],
                    const Divider(height: 26),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton.icon(
                            onPressed: busy
                                ? null
                                : () async {
                                    Navigator.pop(ctx);
                                    await orbisEditReport(audience);
                                  },
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('换风格 / 编辑内容'),
                          ),
                        ),
                        if (isClient)
                          Expanded(
                            child: TextButton.icon(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      if (await confirm(
                                        '重新整理建议书？',
                                        '基于原音文本重新生成新版草稿，不覆盖已有旧版。',
                                      )) {
                                        if (ctx.mounted) Navigator.pop(ctx);
                                        await orbisEditReport(
                                          audience,
                                          regenerate: true,
                                        );
                                      }
                                    },
                              icon: const Icon(
                                CupertinoIcons.arrow_2_circlepath,
                                size: 15,
                              ),
                              label: const Text('AI 重新生成'),
                            ),
                          ),
                      ],
                    ),
                    if (versions.length > 1) ...[
                      const SizedBox(height: 8),
                      pText('历史版本', size: 12, color: muted),
                      const SizedBox(height: 6),
                      for (final v in versions.skip(1).take(4))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'V${v['version']} · ${_styleLabel(v['style'])}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            stamp(v['created_at']),
                            style: const TextStyle(fontSize: 11, color: muted),
                          ),
                          trailing: TextButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    Navigator.pop(ctx);
                                    await run(
                                      () => previewSavedReport(
                                        api!,
                                        v,
                                        pdf: false,
                                      ),
                                    );
                                  },
                            child: const Text('查看'),
                          ),
                        ),
                    ],
                  ] else ...[
                    const Text(
                      '当前会谈尚未保存正式版本，点击下方立即生成首版精装文档。',
                      style: TextStyle(color: muted, fontSize: 13, height: 1.6),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                Navigator.pop(ctx);
                                await orbisEditReport(audience);
                              },
                        icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                        label: const Text('立即生成首版精装文档'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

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
    await MeetingAudioPlayer.stop();
    await recordAmplitudes?.cancel();
    recordAmplitudes = null;
    if (clip != null && await clip!.exists()) await clip!.delete();
    clipMarks = [];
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

  Future<void> orbisRestartRecording() async {
    if (!await confirm('重新开始录制？', '当前已录制的音频与重点标记将被清除，并立即为当前客户重新开始录制。')) {
      return;
    }
    final targetCustomer = clipCustomer ?? selected;
    stopping = true;
    try {
      if (recording) await recorder?.cancel();
    } finally {
      stopping = false;
      recording = false;
      MeetingAudioPlayer.microphoneActive = false;
      paused = false;
      watch.stop();
      watch.reset();
      ticker?.cancel();
    }
    await MeetingAudioPlayer.stop();
    await recordAmplitudes?.cancel();
    recordAmplitudes = null;
    if (clip != null && await clip!.exists()) await clip!.delete();
    clipMarks = [];
    clip = null;
    clipId = null;
    seconds = 0;
    size = 0;
    selected = targetCustomer;
    consent = true;
    await saveWorkspace();
    await startRecording();
    message = '已清除旧录音，正在重新录制。';
  }
}
