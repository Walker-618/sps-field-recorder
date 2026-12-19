import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';

/// 草稿由主工作空间按客户保存；选客发生在进入此页之前。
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
  AudioRecorder? mic;
  StreamSubscription<RecordState>? states;
  bool recording = false, busy = false;
  String error = '';
  Timer? saver;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    text.addListener(changed);
    next.addListener(changed);
  }

  void changed() {
    widget.draft.addAll({
      'body': text.text,
      'next_action': next.text,
      'channel': channel,
      'due_date': day,
    });
    widget.draft.remove('request_id');
    saver?.cancel();
    saver = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(saveSafely()),
    );
    setState(() {});
  }

  Future<void> saveSafely() async {
    try {
      await widget.saveDraft();
    } catch (_) {
      if (mounted) setState(() => error = '本机草稿保存未完成，请检查存储空间。');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && recording) {
      unawaited(checkRecording());
    }
  }

  Future<void> checkRecording() async {
    if (mic != null && !await mic!.isRecording() && mounted) {
      setState(() {
        recording = false;
        error = '口述已中断，可重试转写已保存草稿。';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    saver?.cancel();
    states?.cancel();
    mic?.dispose();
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
      if (mounted) setState(() => error = '操作未完成，草稿已保留，请检查网络或麦克风后重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> startVoice() async {
    if (widget.meetingActive) throw const Failure('会谈录音仍在进行，请先结束会谈或直接填写文字。');
    final old = widget.draft['audio_path'] as String?;
    if (old != null && await File(old).exists()) {
      throw const Failure('已有口述草稿，请先重试转写或明确放弃该口述。');
    }
    final recorder = mic ??= AudioRecorder();
    if (!await recorder.hasPermission()) {
      throw const Failure('请在系统设置中允许麦克风，或直接输入文字。');
    }
    final dir = await widget.draftDirectory();
    final path =
        '${dir.path}/dictation-${widget.customerId}-${const Uuid().v4()}.m4a';
    await recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 24000,
        sampleRate: 24000,
        numChannels: 1,
      ),
      path: path,
    );
    widget.draft['audio_path'] = path;
    await widget.saveDraft();
    states ??= recorder.onStateChanged().listen((state) {
      if (mounted && recording && state != RecordState.record) {
        setState(() => error = '口述已暂停或中断，请结束后核对并转写。');
      }
    });
    setState(() => recording = true);
  }

  Future<void> stopVoice() async {
    await mic!.stop();
    recording = false;
    await transcribe();
  }

  Future<void> transcribe() async {
    final path = widget.draft['audio_path'] as String?;
    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) throw const Failure('口述草稿文件不存在，请重新口述或直接输入文字。');
    final result = await widget.api.dictate(file, widget.customerId);
    text.text = text.text.trim().isEmpty ? result : '${text.text}\n$result';
    widget.draft['source'] = 'voice';
    widget.draft.remove('audio_path');
    await widget.saveDraft();
    await file.delete();
  }

  Future<void> discardVoice() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('放弃这段未转写口述？'),
        content: const Text('已输入的文字会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('保留'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('放弃口述'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final path = widget.draft.remove('audio_path') as String?;
    if (path != null && await File(path).exists()) await File(path).delete();
    await widget.saveDraft();
  }

  Future<void> submit() async {
    if (text.text.trim().isEmpty) throw const Failure('先填写或转写跟进内容。');
    if ((day != null) != next.text.trim().isNotEmpty) {
      throw const Failure('下次日期和处理事项需一起填写，或都留空。');
    }
    if (widget.draft['audio_path'] != null) {
      throw const Failure('请先转写或明确放弃未处理的口述草稿，再提交文字。');
    }
    saver?.cancel();
    widget.draft['request_id'] ??= const Uuid().v4();
    await widget.saveDraft();
    await widget.api.saveFollowup(widget.customerId, {
      'body': text.text.trim(),
      'channel': channel,
      'source': widget.draft['source'] ?? 'text',
      'due_date': day,
      'next_action': next.text.trim(),
    }, widget.draft['request_id'] as String);
    widget.draft.clear();
    await widget.saveDraft();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !recording && !busy,
    onPopInvokedWithResult: (didPop, result) {
      if (didPop) {
        unawaited(saveSafely());
      }
      if (!didPop && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请先结束口述并等待当前操作完成。')));
      }
    },
    child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        centerTitle: true,
        title: const Text(
          '客户跟进',
          style: TextStyle(fontSize: 12, fontFamily: '.SF Pro Text'),
        ),
        leadingWidth: 65,
        leading: Padding(
          padding: const EdgeInsets.only(left: 21),
          child: Center(
            child: SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                tooltip: '返回',
                onPressed: busy || recording
                    ? null
                    : () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                style: IconButton.styleFrom(
                  side: const BorderSide(color: Color(0xffdce4ef)),
                  shape: const CircleBorder(),
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(21, 8, 21, 28),
          children: [
            const Text(
              '记录跟进',
              style: TextStyle(
                fontSize: 33,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                color: Color(0xff24344b),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${widget.customerName} · 保存到客户动态',
              style: const TextStyle(fontSize: 13, color: Color(0xff63738a)),
            ),
            const SizedBox(height: 24),
            const Text(
              '沟通方式',
              style: TextStyle(fontSize: 12, color: Color(0xff63738a)),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: channel,
              decoration: const InputDecoration(),
              items: [
                for (final c in ['电话', '面谈', '微信', '其他'])
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: busy || recording
                  ? null
                  : (v) {
                      channel = v!;
                      changed();
                    },
            ),
            const SizedBox(height: 18),
            const Text(
              '沟通内容',
              style: TextStyle(fontSize: 12, color: Color(0xff63738a)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: text,
              enabled: !busy && !recording,
              minLines: 5,
              maxLines: 12,
              maxLength: 10000,
              decoration: const InputDecoration(hintText: '这次聊了什么？客户最关心什么？'),
            ),
            if (recording)
              FilledButton.icon(
                onPressed: busy ? null : () => run(stopVoice),
                icon: const Icon(Icons.stop),
                label: const Text('结束口述并转文字'),
              )
            else if (widget.draft['audio_path'] != null) ...[
              OutlinedButton.icon(
                onPressed: busy ? null : () => run(transcribe),
                icon: const Icon(Icons.refresh),
                label: const Text('重试口述转写'),
              ),
              TextButton(
                onPressed: busy ? null : () => run(discardVoice),
                child: const Text('放弃这段口述'),
              ),
            ] else
              OutlinedButton.icon(
                onPressed: busy ? null : () => run(startVoice),
                icon: const Icon(Icons.mic_none),
                label: const Text('语音输入'),
              ),
            const SizedBox(height: 14),
            const Text(
              '转写后可以修改，确认提交前不会进入正式记录。',
              style: TextStyle(fontSize: 12, color: Color(0xff687780)),
            ),
            const SizedBox(height: 18),
            const Text(
              '下一步处理事项（可选）',
              style: TextStyle(fontSize: 12, color: Color(0xff63738a)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: next,
              enabled: !busy,
              maxLength: 120,
              decoration: const InputDecoration(hintText: '例如：核对入学时间窗口'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                '处理日期（与事项一起填写）',
                style: TextStyle(fontSize: 12, color: Color(0xff63738a)),
              ),
              subtitle: Text(day ?? '未安排'),
              trailing: day == null
                  ? const Icon(Icons.calendar_today_outlined)
                  : IconButton(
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
                        initialDate: day == null
                            ? DateTime.parse(widget.today)
                            : DateTime.parse(day!),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (value != null) {
                        day = value.toIso8601String().substring(0, 10);
                        changed();
                      }
                    },
            ),
            const Text(
              '仅明确安排日期与事项，才会进入对应日期的待处理。',
              style: TextStyle(fontSize: 11, color: Color(0xff63738a)),
            ),
            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  error,
                  style: const TextStyle(color: Color(0xffa33b35)),
                ),
              ),
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: busy || recording || text.text.trim().isEmpty
                  ? null
                  : () => run(submit),
              child: const Text('提交跟进记录'),
            ),
          ],
        ),
      ),
    ),
  );
}
