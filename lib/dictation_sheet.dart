import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'local_state.dart';
import 'timed_notice.dart';

Future<void> showDictationSheet(
  BuildContext context,
  TextEditingController target, {
  required String title,
  bool meetingActive = false,
  int maxLength = 10000,
  VoidCallback? onVoice,
}) async {
  if (meetingActive) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('请先结束会谈录音，再使用语音输入。'),
        showCloseIcon: true,
        duration: Duration(seconds: 10),
      ),
    );
    return;
  }
  final value = await showModalBottomSheet<TextEditingValue>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => DictationSheet(
      initial: target.value,
      title: title,
      maxLength: maxLength,
      onChanged: (value) => target.value = value,
      onVoice: onVoice,
    ),
  );
  if (value != null) target.value = value;
}

class DictationSheet extends StatefulWidget {
  final TextEditingValue initial;
  final String title;
  final int maxLength;
  final ValueChanged<TextEditingValue> onChanged;
  final VoidCallback? onVoice;
  const DictationSheet({
    super.key,
    required this.initial,
    required this.title,
    required this.maxLength,
    required this.onChanged,
    this.onVoice,
  });
  @override
  State<DictationSheet> createState() => _DictationSheetState();
}

class _DictationSheetState extends State<DictationSheet>
    with WidgetsBindingObserver {
  late final controller = TextEditingController.fromValue(widget.initial);
  final focusNode = FocusNode();
  Timer? poll;
  bool recording = false, busy = false, polling = false;
  String error = '', before = '', after = '';
  double level = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!controller.selection.isValid) {
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
    }
    controller.addListener(() => widget.onChanged(controller.value));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    poll?.cancel();
    if (recording || busy) {
      unawaited(
        LocalState.native.invokeMethod('speechStop').catchError((_) => null),
      );
    }
    focusNode.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && recording) unawaited(stop());
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached) &&
        busy) {
      unawaited(
        LocalState.native.invokeMethod('speechStop').catchError((_) => null),
      );
    }
  }

  void apply(Map data) {
    final spoken = (data['text'] ?? '').toString();
    final room = math.max(0, widget.maxLength - before.length - after.length);
    final inserted = spoken.substring(0, math.min(room, spoken.length));
    controller.value = TextEditingValue(
      text: '$before$inserted$after',
      selection: TextSelection.collapsed(
        offset: before.length + inserted.length,
      ),
    );
    level = (data['level'] as num? ?? 0).toDouble().clamp(0, 1);
    if (data['error']?.toString().isNotEmpty == true) {
      error = data['error'].toString();
    }
  }

  Future<void> start() async {
    if (busy || recording) return;
    if (!Platform.isIOS) {
      setState(() => error = '此设备暂用键盘语音或直接输入文字；iOS可使用系统实时语音。');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      // 收起软键盘但保持输入框焦点与蓝色闪烁光标清晰可见，方便确认语音插入位置
      await SystemChannels.textInput.invokeMethod('TextInput.hide');
      focusNode.requestFocus();
      final sel = controller.selection;
      final start = sel.isValid ? sel.start : controller.text.length;
      final end = sel.isValid ? sel.end : start;
      before = controller.text.substring(0, start);
      after = controller.text.substring(end);
      await LocalState.native.invokeMethod('speechStart');
      if (!mounted) {
        await LocalState.native.invokeMethod('speechStop');
        return;
      }
      recording = true;
      widget.onVoice?.call();
      poll = Timer.periodic(const Duration(milliseconds: 180), (_) async {
        if (polling || !recording || !mounted) return;
        polling = true;
        try {
          final data = await LocalState.native.invokeMapMethod<String, dynamic>(
            'speechState',
          );
          if (mounted && recording && data != null) {
            setState(() => apply(data));
            if (data['active'] == false) await stop();
          }
        } catch (_) {
          if (mounted) {
            error = '语音已中断，已显示文字保留，可重试。';
            await stop();
          }
        } finally {
          polling = false;
        }
      });
    } on PlatformException catch (e) {
      error = e.message ?? '系统语音不可用，请直接输入文字。';
    } catch (_) {
      error = '系统语音不可用，请直接输入文字。';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> stop() async {
    poll?.cancel();
    if (!recording) return;
    recording = false;
    try {
      final data = await LocalState.native.invokeMapMethod<String, dynamic>(
        'speechStop',
      );
      if (mounted && data != null) apply(data);
    } catch (_) {
      /* 已显示的文字保留 */
    }
    if (mounted) setState(() => level = 0);
  }

  Future<void> done() async {
    if (busy) return;
    await stop();
    if (mounted) Navigator.pop(context, controller.value);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !recording && !busy,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) unawaited(stop());
    },
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: math.min(MediaQuery.sizeOf(context).height * .83, 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : done,
                    child: const Text('完成'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (error.isNotEmpty) TimedNotice(error, error: true),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  readOnly: recording,
                  showCursor: true,
                  cursorColor: const Color(0xff4968ba),
                  cursorWidth: 2.5,
                  cursorRadius: const Radius.circular(2),
                  textAlignVertical: TextAlignVertical.top,
                  maxLength: widget.maxLength,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.7,
                    color: Color(0xff24344b),
                  ),
                  onTap: () {
                    if (recording) {
                      final selection = controller.selection;
                      unawaited(
                        stop().then((_) {
                          if (mounted &&
                              selection.isValid &&
                              selection.end <= controller.text.length) {
                            controller.selection = selection;
                          }
                        }),
                      );
                    }
                  },
                  decoration: const InputDecoration(
                    hintText: '可以直接输入，也可以定位光标后开始说话',
                    filled: true,
                    fillColor: Color(0xfff4f6fa),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.all(Radius.circular(18)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 34,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    25,
                    (i) => AnimatedContainer(
                      duration: const Duration(milliseconds: 170),
                      width: 4,
                      height: recording
                          ? 5 + 27 * level * (.3 + .7 * math.sin(i * .8).abs())
                          : 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: recording
                            ? const Color(0xff4968ba)
                            : const Color(0xffcbd5e1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: SizedBox(
                  width: 82,
                  height: 82,
                  child: FilledButton(
                    onPressed: busy ? null : () => recording ? stop() : start(),
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    child: busy
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Icon(
                            recording ? Icons.stop_rounded : Icons.mic_rounded,
                            size: 36,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                recording ? '正在听取 · 点击文字可暂停并调整插入位置' : '点击开始说话 · 结束后可修改，再点完成',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Color(0xff63738a)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
