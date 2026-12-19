import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'dictation_sheet.dart';
import 'timed_notice.dart';

/// 按客户/账号保存草稿；退出、后台、语音输入与快速返回均保留文本。
class FollowupPage extends StatefulWidget {
  final FieldApi api;
  final String customerId, customerName, today;
  final Map<String, dynamic> draft;
  final Future<void> Function() saveDraft;
  final Future<Directory> Function() draftDirectory;
  final bool meetingActive;
  const FollowupPage({
    super.key,
    required this.api,
    required this.customerId,
    required this.customerName,
    required this.today,
    required this.draft,
    required this.saveDraft,
    required this.draftDirectory,
    required this.meetingActive,
  });
  @override
  State<FollowupPage> createState() => _FollowupPageState();
}

class _FollowupPageState extends State<FollowupPage>
    with WidgetsBindingObserver {
  late final text = TextEditingController(
    text: widget.draft['body'] as String? ?? '',
  );
  late final next = TextEditingController(
    text: widget.draft['next_action'] as String? ?? '',
  );
  late String channel = widget.draft['channel'] as String? ?? '电话';
  late String? day = widget.draft['due_date'] as String?;
  bool busy = false, dirty = false, clearing = false, submitted = false;
  String error = '', draftStatus = '';
  int revision = 0;
  Timer? saver;
  Future<void> writes = Future.value();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    dirty =
        text.text.isNotEmpty ||
        next.text.isNotEmpty ||
        day != null ||
        widget.draft['audio_path'] != null;
    draftStatus = dirty ? '已恢复上次草稿' : '';
    text.addListener(changed);
    next.addListener(changed);
  }

  void changed() {
    if (clearing || submitted) return;
    revision++;
    widget.draft.addAll({
      'body': text.text,
      'next_action': next.text,
      'channel': channel,
      'due_date': day,
    });
    widget.draft.remove('request_id');
    dirty = true;
    draftStatus = '正在存入草稿…';
    saver?.cancel();
    saver = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(saveSafely()),
    );
    if (mounted) setState(() {});
  }

  Future<void> saveSafely() async {
    final version = revision;
    final operation = writes.catchError((_) {}).then((_) => widget.saveDraft());
    writes = operation;
    try {
      await operation;
      if (mounted && version == revision && !submitted) {
        setState(() => draftStatus = dirty ? '草稿已自动保存' : '');
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = '本机草稿保存未完成，请检查存储空间。';
          draftStatus = '草稿保存失败';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      saver?.cancel();
      unawaited(saveSafely());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    saver?.cancel();
    text.dispose();
    next.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await fn();
    } on Failure catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = '操作未完成，草稿保留，请稍后重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> clearDraft() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('清空本客户的未提交草稿？'),
        content: const Text('正式跟进记录不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('保留'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('清空草稿'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    saver?.cancel();
    await writes.catchError((_) {});
    final path = widget.draft['audio_path'] as String?;
    clearing = true;
    text.clear();
    next.clear();
    channel = '电话';
    day = null;
    widget.draft.clear();
    dirty = false;
    revision++;
    clearing = false;
    await widget.saveDraft();
    if (path != null && await File(path).exists()) await File(path).delete();
    if (mounted) {
      setState(() {
        draftStatus = '';
        error = '';
      });
    }
  }

  Future<void> recoverVoice() async {
    final path = widget.draft['audio_path'] as String?;
    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) throw const Failure('旧口述文件不存在，请清空该草稿后重试。');
    final value = await widget.api.dictate(file, widget.customerId);
    text.text = text.text.isEmpty ? value : '${text.text}\n$value';
    widget.draft.remove('audio_path');
    widget.draft['source'] = 'voice';
    await saveSafely();
    await file.delete();
  }

  Future<void> voice(
    TextEditingController target,
    String title,
    int maxLength,
  ) async {
    await showDictationSheet(
      context,
      target,
      title: title,
      meetingActive: widget.meetingActive,
      maxLength: maxLength,
      onVoice: () => widget.draft['source'] = 'voice',
    );
    await saveSafely();
  }

  Future<void> submit() async {
    if (text.text.trim().isEmpty) throw const Failure('请填写沟通内容。');
    if (next.text.trim().isNotEmpty && day == null) {
      throw const Failure('填写了下一步处理事项，请先选择处理日期。');
    }
    if (day != null && next.text.trim().isEmpty) {
      throw const Failure('请选择日期对应的下一步事项，或清除日期。');
    }
    if (widget.draft['audio_path'] != null) {
      throw const Failure('旧版口述草稿尚未转写，请先恢复或清空草稿。');
    }
    saver?.cancel();
    await writes.catchError((_) {});
    widget.draft['request_id'] ??= const Uuid().v4();
    await widget.saveDraft();
    await widget.api.saveFollowup(widget.customerId, {
      'body': text.text.trim(),
      'channel': channel,
      'source': widget.draft['source'] ?? 'text',
      'due_date': day,
      'next_action': next.text.trim(),
    }, widget.draft['request_id'] as String);
    submitted = true;
    widget.draft.clear();
    await widget.saveDraft();
    if (mounted) Navigator.pop(context, true);
  }

  Widget inputCard(
    TextEditingController controller,
    String title,
    int maxLength, {
    bool large = false,
  }) {
    final content = controller.text.trim();
    final empty = content.isEmpty;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: ValueKey(title),
        borderRadius: BorderRadius.circular(20),
        onTap: busy ? null : () => voice(controller, title, maxLength),
        child: Container(
          width: double.infinity,
          constraints: BoxConstraints(minHeight: large ? 132 : 84),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: empty
                  ? const Color(0xffdce4ef)
                  : const Color(0xff4968ba).withValues(alpha: .32),
            ),
          ),
          child: empty
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.mic_none_rounded,
                      size: large ? 30 : 24,
                      color: const Color(0xff4968ba),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '点击语音或文本输入$title',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xff52657b),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      controller.text,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.75,
                        color: Color(0xff24344b),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Icon(
                          Icons.edit_note_rounded,
                          size: 16,
                          color: Color(0xff4968ba),
                        ),
                        SizedBox(width: 4),
                        Text(
                          '点击继续编辑或语音输入',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xff4968ba),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    onPopInvokedWithResult: (didPop, result) {
      if (didPop && !submitted) {
        saver?.cancel();
        unawaited(saveSafely());
      }
    },
    child: Scaffold(
      backgroundColor: const Color(0xfff3f6fa),
      appBar: AppBar(
        title: const Text('客户跟进'),
        centerTitle: true,
        actions: [
          if (dirty)
            IconButton(
              tooltip: '清空草稿',
              onPressed: busy ? null : () => run(clearDraft),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Text(
              widget.customerName,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const TimedNotice('跟进会自动保存为本机草稿，提交后进入客户动态。'),
            if (error.isNotEmpty)
              TimedNotice(error, key: ValueKey(error), error: true),
            const SizedBox(height: 22),
            const Text('沟通方式', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in ['电话', '面谈', '微信', '其他'])
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: ChoiceChip(
                        label: Text(c),
                        side: const BorderSide(color: Color(0xffdce4ef)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        backgroundColor: Colors.white,
                        selected: channel == c,
                        onSelected: busy
                            ? null
                            : (_) {
                                channel = c;
                                changed();
                              },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text('沟通内容', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            inputCard(text, '沟通内容', 10000, large: true),
            if (widget.draft['audio_path'] != null)
              OutlinedButton.icon(
                onPressed: busy ? null : () => run(recoverVoice),
                icon: const Icon(Icons.restore),
                label: const Text('恢复旧版未转写口述'),
              ),
            const SizedBox(height: 24),
            const Text(
              '下一步处理事项（可选）',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            inputCard(next, '下一步处理事项', 120),
            const SizedBox(height: 12),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: next.text.trim().isNotEmpty && day == null
                      ? const Color(0xffcf4c32)
                      : Colors.transparent,
                ),
              ),
              tileColor: Colors.white,
              leading: Icon(
                Icons.calendar_today_outlined,
                color: next.text.trim().isNotEmpty && day == null
                    ? const Color(0xffcf4c32)
                    : null,
              ),
              title: Text(
                day ??
                    (next.text.trim().isNotEmpty
                        ? '请选择处理日期（必选）'
                        : '添加处理日期'),
                style: TextStyle(
                  color: next.text.trim().isNotEmpty && day == null
                      ? const Color(0xffcf4c32)
                      : null,
                  fontWeight: next.text.trim().isNotEmpty && day == null
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
              subtitle: Text(
                next.text.trim().isNotEmpty
                    ? '已填写下一步事项，必须选择处理日期以生成待办'
                    : '填写下一步处理事项后，需选择处理日期',
              ),
              trailing: day == null
                  ? null
                  : IconButton(
                      tooltip: '清除日期',
                      icon: const Icon(Icons.close),
                      onPressed: busy
                          ? null
                          : () {
                              day = null;
                              changed();
                            },
                    ),
              onTap: busy
                  ? null
                  : () async {
                      final value = await showDatePicker(
                        context: context,
                        initialDate:
                            DateTime.tryParse(day ?? '') ??
                            DateTime.parse(widget.today),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (value != null && mounted) {
                        day = value.toIso8601String().substring(0, 10);
                        changed();
                      }
                    },
            ),
          ],
        ),
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xffdce4ef))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: busy || text.text.trim().isEmpty
                          ? null
                          : () => run(submit),
                      child: Text(busy ? '提交中…' : '提交跟进记录'),
                    ),
                  ),
                ),
                if (dirty) ...[
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 110,
                    child: TextButton(
                      onPressed: busy ? null : saveSafely,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('存入草稿', style: TextStyle(fontSize: 12)),
                          Text(
                            draftStatus,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xff63738a),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
