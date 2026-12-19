import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// 页面级临时说明统一生命周期；关闭只影响提示，不改变业务状态。
class TimedNotice extends StatefulWidget {
  final String text;
  final bool error;
  final VoidCallback? onClosed;
  const TimedNotice(this.text, {super.key, this.error = false, this.onClosed});
  @override
  State<TimedNotice> createState() => _TimedNoticeState();
}

class _TimedNoticeState extends State<TimedNotice> {
  Timer? timer;
  bool visible = true;
  @override
  void initState() {
    super.initState();
    restart();
  }

  void restart() {
    timer?.cancel();
    visible = true;
    timer = Timer(const Duration(seconds: 10), close);
  }

  @override
  void didUpdateWidget(TimedNotice old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) restart();
  }

  void close() {
    timer?.cancel();
    if (!mounted) return;
    setState(() => visible = false);
    widget.onClosed?.call();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !visible || widget.text.isEmpty
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
          decoration: BoxDecoration(
            color: widget.error
                ? const Color(0xfffaeeeb)
                : const Color(0xffedf3f8),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  widget.text,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: widget.error
                        ? const Color(0xff9d3d35)
                        : const Color(0xff24344b),
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭提示',
                onPressed: close,
                icon: const Icon(Icons.close, size: 16),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        );
}
