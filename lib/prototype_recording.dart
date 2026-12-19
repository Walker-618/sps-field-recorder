part of 'main.dart';

extension _PrototypeRecording on _FieldShellState {
  Future<void> pMarkRecording() async {
    if (!recording || stopping) return;
    if (clipMarks.length >= 100) {
      change(() => message = '最多保留100处重点标记，录音可以继续。');
      return;
    }
    if (clipMarks.contains(seconds)) return;
    change(() => clipMarks.add(seconds));
    await saveWorkspace();
  }

  Widget pRecordControl(
    IconData icon,
    String label,
    VoidCallback? action, {
    bool primary = false,
  }) => SizedBox(
    width: primary ? 70 : 56,
    height: primary ? 70 : 56,
    child: IconButton(
      tooltip: label,
      onPressed: action,
      icon: Icon(icon, size: 25, color: primary ? Colors.white : navy),
      style: IconButton.styleFrom(
        backgroundColor: primary ? gold : Colors.transparent,
        side: primary ? BorderSide.none : const BorderSide(color: rule),
        shape: const CircleBorder(),
      ),
    ),
  );
  String get pLocalMime => clip?.path.endsWith('.caf') == true
      ? 'audio/x-caf'
      : clip?.path.endsWith('.wav') == true
      ? 'audio/wav'
      : clip?.path.endsWith('.mp3') == true
      ? 'audio/mpeg'
      : clip?.path.endsWith('.webm') == true
      ? 'audio/webm'
      : clip?.path.endsWith('.aac') == true
      ? 'audio/aac'
      : 'audio/mp4';
  Widget prototypeRecording() {
    final name = people[clipCustomer] ?? '会谈录音';
    if (!recording) {
      return list([
        const SizedBox(height: 10),
        pTitle(name),
        const SizedBox(height: 8),
        pText(
          '本机录音 · ${time(seconds)} · ${bytesLabel(size)}',
          size: 12,
          color: muted,
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            pText('主要议题', size: 19, weight: FontWeight.w700),
            const Spacer(),
            pBadge(stopping ? '保存中' : '待上传'),
          ],
        ),
        const SizedBox(height: 12),
        pText('原音已保留在本机，点击上传后整理本次会谈。', size: 12, color: muted),
        if (clip != null)
          MeetingAudioPlayer(
            key: ValueKey('pending-$clipId'),
            api: api!,
            sessionId: clipId ?? 'pending',
            localFile: clip,
            mime: pLocalMime,
            durationSeconds: seconds.toDouble(),
            controller: audioController,
          ),
        if (clipMarks.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              for (final at in clipMarks)
                TextButton(
                  onPressed: () => audioController.seek(at.toDouble()),
                  child: Text(
                    '重点 ${time(at)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        Row(
          children: [
            Checkbox(
              value: consent,
              onChanged: busy || stopping
                  ? null
                  : (v) => change(() => consent = v ?? false),
            ),
            Expanded(child: pText('已确认录音与存档授权', size: 12)),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: busy || stopping || clip == null || !consent
                ? null
                : () => run(upload),
            icon: const Icon(CupertinoIcons.cloud_upload, size: 20),
            label: Text(stopping ? '正在保存本机录音…' : '上传录音'),
          ),
        ),
        const SizedBox(height: 16),
        pText('上传成功后，AI总结、文档和原音文本会显示实际整理状态。', size: 11, color: muted),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: busy || stopping
                  ? null
                  : () => controlRecording(orbisRestartRecording),
              icon: const Icon(CupertinoIcons.refresh, size: 16),
              label: const Text('重新开始录制', style: TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 12),
            TextButton(
              onPressed: busy || stopping
                  ? null
                  : () => controlRecording(orbisCancelRecording),
              child: const Text(
                '取消本次记录',
                style: TextStyle(fontSize: 12, color: Color(0xffa64722)),
              ),
            ),
          ],
        ),
      ]);
    }
    final tags = currentCustomer['id'] == clipCustomer
        ? (currentCustomer['tags'] as List? ?? []).join(' · ')
        : '';
    return list([
      Padding(
        padding: const EdgeInsets.only(top: 30),
        child: Center(child: pBadge(paused ? '已暂停' : '正在录音')),
      ),
      const SizedBox(height: 22),
      Center(child: pTitle(name)),
      const SizedBox(height: 12),
      if (tags.isNotEmpty) Center(child: pText(tags, size: 12, color: muted)),
      Padding(
        padding: const EdgeInsets.only(top: 17, bottom: 0),
        child: Center(
          child: Text(
            time(seconds),
            style: const TextStyle(
              fontSize: 58,
              fontWeight: FontWeight.w500,
              letterSpacing: -2,
              height: 1.2,
            ),
          ),
        ),
      ),
      Container(
        height: 100,
        margin: const EdgeInsets.symmetric(vertical: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 31; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 5,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                height: paused ? 12 : 18 + recordLevel * (20 + (i * 23) % 55),
                decoration: BoxDecoration(
                  color: gold,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
          ],
        ),
      ),
      Center(
        child: pText(paused ? '核对环境后继续' : '录音已绑定此客户', size: 12, color: muted),
      ),
      const SizedBox(height: 30),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          pRecordControl(
            CupertinoIcons.flag,
            '标记重点',
            () => controlRecording(pMarkRecording),
          ),
          const SizedBox(width: 28),
          pRecordControl(
            paused ? CupertinoIcons.play_arrow : CupertinoIcons.pause,
            paused ? '继续录音' : '暂停录音',
            () => controlRecording(pauseRecording),
            primary: true,
          ),
          const SizedBox(width: 28),
          pRecordControl(CupertinoIcons.stop, '结束录音', () async {
            if (await confirm('结束本次会谈录音？', '结束后原音保留在本机，核对后点击上传。')) {
              await controlRecording(stopRecording);
            }
          }),
        ],
      ),
      const SizedBox(height: 22),
      SizedBox(
        height: 48,
        child: OutlinedButton(
          onPressed: () => navigate('home'),
          style: OutlinedButton.styleFrom(
            foregroundColor: navy,
            side: const BorderSide(color: rule),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          child: const Text('收起，继续处理其他内容', style: TextStyle(fontSize: 13)),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: pText(
          clipMarks.isEmpty
              ? '标记会保留对应时间点'
              : '重点标记 · ${clipMarks.map(time).join(' / ')}',
          size: 12,
          color: muted,
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton.icon(
            onPressed: () => controlRecording(orbisRestartRecording),
            icon: const Icon(CupertinoIcons.refresh, size: 15, color: navy),
            label: const Text(
              '重新开始录制',
              style: TextStyle(fontSize: 12, color: navy),
            ),
          ),
          const SizedBox(width: 14),
          TextButton(
            onPressed: () => controlRecording(orbisCancelRecording),
            child: const Text(
              '取消本次会谈记录',
              style: TextStyle(fontSize: 12, color: Color(0xffa64722)),
            ),
          ),
        ],
      ),
    ]);
  }
}
