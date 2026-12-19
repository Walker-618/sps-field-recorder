part of 'main.dart';

extension _OrbisViews on _FieldShellState {
  String get customerName =>
      people[selected] ?? currentCustomer['alias']?.toString() ?? '客户';
  bool get customerPinned => currentCustomer['pinned_at'] != null;
  String bytesLabel(num bytes) => bytes < 1048576
      ? '${(bytes / 1024).toStringAsFixed(0)} KB'
      : '${(bytes / 1048576).toStringAsFixed(1)} MB';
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

  List<Widget> orbisDocumentCards() => [
    if (sessionData!['status'] != 'ready')
      empty('文档内容尚未整理完成', '原音转写和 AI 总结完成后，会自动生成首版建议书与顾问复盘。'),
    if (sessionData!['status'] == 'ready')
      for (final audience in ['client', 'advisor'])
        (() {
          final latest = documents
              .where((p) => p['audience'] == audience)
              .firstOrNull;
          final isClient = audience == 'client';
          final shareUrl = latest?['share_url']?.toString() ?? '';
          final hasShare =
              isClient &&
              latest?['published'] == true &&
              latest?['revoked'] != true &&
              shareUrl.isNotEmpty;
          return surface([
            Row(
              children: [
                Expanded(
                  child: Text(
                    isClient ? '客户建议书' : '销售顾问复盘',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (latest != null)
                  pBadge('V${latest['version']} · ${_styleLabel(latest['style'])}'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              isClient
                  ? '整理完成自动生成，支持 App 内直接预览、发送给客户或按需微调风格与内容'
                  : '仅顾问内部专阅，不对外公开，可随时查看或按需微调',
              style: const TextStyle(color: muted, fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 16),
            if (latest != null) ...[
              // 第一层：查看（App 内直接查看 H5 和 PDF）
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () => run(
                                () => previewSavedReport(
                                  api!,
                                  latest,
                                  pdf: false,
                                ),
                              ),
                        icon: const Icon(CupertinoIcons.globe, size: 17),
                        label: const Text('查看 H5'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => run(() => previewSavedReport(api!, latest)),
                        icon: const Icon(CupertinoIcons.doc_text, size: 17),
                        label: const Text('查看 PDF'),
                      ),
                    ),
                  ),
                ],
              ),
              // 第二层：发给客户（仅客户建议书）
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
                                '客户专属访问链接（7天有效）',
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
                                      }
                                    },
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 28),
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
                                onPressed: () => openInAppShareUrl(shareUrl),
                                icon: const Icon(CupertinoIcons.eye, size: 15),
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
                                    change(() => message = '客户链接已复制，可直接发给客户。');
                                  }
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
                    width: double.infinity,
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
                                  message = '客户链接已生成并复制，可点击打开预览或发给客户。';
                                });
                              }
                            },
                      icon: const Icon(CupertinoIcons.share, size: 16),
                      label: const Text('生成客户分享链接并复制'),
                    ),
                  ),
              ],
              const Divider(height: 26),
              // 第三层：不满意再修改或重新整理
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: busy ? null : () => orbisEditReport(audience),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('修改内容 / 换风格'),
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
                                  '基于本次原音文本重新生成新版草稿并可编辑保存，不覆盖已有旧版。',
                                )) {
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
                        label: const Text('重新整理'),
                      ),
                    ),
                ],
              ),
            ] else ...[
              const Text(
                '当前会谈尚未保存正式版本（旧会谈或正在补建），可点击下方核对并生成首版文档。',
                style: TextStyle(color: muted, fontSize: 12, height: 1.7),
              ),
              const SizedBox(height: 12),
              button(
                '核对并生成首版文档',
                Icons.auto_awesome_outlined,
                busy ? null : () => orbisEditReport(audience),
              ),
            ],
          ]);
        })(),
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
