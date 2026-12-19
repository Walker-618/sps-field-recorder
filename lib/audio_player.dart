import 'dart:async';

import 'timed_notice.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:path_provider/path_provider.dart';

import 'api.dart';

class MeetingAudioController {
  Object? _owner;
  Future<void> Function(double)? _seek;
  void attach(Object owner, Future<void> Function(double) seek) {
    _owner = owner;
    _seek = seek;
  }

  void detach(Object owner) {
    if (identical(_owner, owner)) {
      _owner = null;
      _seek = null;
    }
  }

  Future<void> seek(double value) async {
    await _seek?.call(value);
  }
}

/// 原音只下载一次到账号隔离的临时目录，标签切换复用同一播放器。
class MeetingAudioPlayer extends StatefulWidget {
  final FieldApi api;
  final String sessionId, mime;
  final bool recording, compact;
  final double durationSeconds;
  final File? localFile;
  final MeetingAudioController? controller;
  const MeetingAudioPlayer({
    super.key,
    required this.api,
    required this.sessionId,
    this.mime = 'audio/mp4',
    this.recording = false,
    this.compact = false,
    this.durationSeconds = 0,
    this.localFile,
    this.controller,
  });
  static const bridge = MethodChannel('sps/native');
  static bool microphoneActive = false;
  static Future<void> stop() async {
    try {
      await bridge.invokeMethod('audioStop');
    } catch (_) {
      /* Android保持现有预览入口。 */
    }
  }

  @override
  State<MeetingAudioPlayer> createState() => _MeetingAudioPlayerState();
}

class _MeetingAudioPlayerState extends State<MeetingAudioPlayer> {
  bool get needsServerPlayback =>
      widget.localFile != null && widget.mime.contains('webm');
  bool loaded = false, playing = false, loading = false;
  double position = 0, duration = 0;
  String message = '';
  Timer? ticker;
  @override
  void initState() {
    super.initState();
    duration = widget.durationSeconds;
    widget.controller?.attach(this, (v) => action('seek', v));
  }

  @override
  void dispose() {
    widget.controller?.detach(this);
    ticker?.cancel();
    MeetingAudioPlayer.stop();
    super.dispose();
  }

  String time(double v) =>
      '${(v ~/ 60).toString().padLeft(2, '0')}:${(v.toInt() % 60).toString().padLeft(2, '0')}';
  Future<void> action(String name, [double? value]) async {
    if (needsServerPlayback) {
      setState(() => message = 'WebM文件上传后可回听。');
      return;
    }
    if (widget.recording || MeetingAudioPlayer.microphoneActive) {
      setState(() => message = '请先结束当前录音再回听。');
      return;
    }
    if (loading) return;
    setState(() {
      loading = true;
      message = '';
    });
    try {
      if (!loaded) {
        final namespace = Uri.encodeComponent(
          '${widget.api.server.authority}|${widget.api.userId}',
        );
        final dir = await Directory(
          '${(await getTemporaryDirectory()).path}/orbis-audio/$namespace',
        ).create(recursive: true);
        final useCompatible =
            widget.localFile == null &&
            (widget.mime.contains('caf') || widget.mime.contains('webm'));
        final ext = useCompatible
            ? 'm4a'
            : widget.mime.contains('caf')
            ? 'caf'
            : widget.mime.contains('mpeg')
            ? 'mp3'
            : widget.mime.contains('wav')
            ? 'wav'
            : widget.mime.contains('aac')
            ? 'aac'
            : 'm4a';
        final file =
            widget.localFile ?? File('${dir.path}/${widget.sessionId}.$ext');
        if (!await file.exists()) {
          await file.writeAsBytes(
            await widget.api.audio(
              widget.sessionId,
              compatible: useCompatible,
            ),
            flush: true,
          );
        }
        if (!mounted ||
            widget.recording ||
            MeetingAudioPlayer.microphoneActive) {
          if (mounted) setState(() => loading = false);
          return;
        }
        final result = await MeetingAudioPlayer.bridge
            .invokeMapMethod<String, dynamic>('audioLoad', file.path);
        duration = (result?['duration'] as num?)?.toDouble() ?? 0;
        loaded = true;
      }
      if (!mounted || widget.recording || MeetingAudioPlayer.microphoneActive) {
        if (mounted) setState(() => loading = false);
        return;
      }
      if (name == 'seek') {
        position = (value ?? 0).clamp(0, duration);
        await MeetingAudioPlayer.bridge.invokeMethod('audioSeek', position);
      } else {
        final played = await MeetingAudioPlayer.bridge.invokeMethod<bool>(
          playing ? 'audioPause' : 'audioPlay',
        );
        if (!playing && played != true) {
          throw const Failure('录音未能播放，请稍后重试。');
        }
        playing = !playing;
      }
      ticker ??= Timer.periodic(const Duration(milliseconds: 500), (_) async {
        if (!mounted || !loaded) return;
        try {
          final info = await MeetingAudioPlayer.bridge
              .invokeMapMethod<String, dynamic>('audioState');
          if (mounted) {
            setState(() {
              position = (info?['position'] as num?)?.toDouble() ?? position;
              playing = info?['playing'] == true;
            });
          }
        } catch (_) {
          /* 用户离开页面后不触发重复提示。 */
        }
      });
    } on Failure catch (e) {
      message = e.message;
    } catch (_) {
      message = '回放未完成，请检查文件和系统音频权限后重试。';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        margin: const EdgeInsets.only(top: 12, bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xffe4eaf2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton.filled(
                    padding: EdgeInsets.zero,
                    onPressed:
                        loading || widget.recording || needsServerPlayback
                        ? null
                        : () => action('play'),
                    icon: loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            playing
                                ? CupertinoIcons.pause_fill
                                : CupertinoIcons.play_arrow_solid,
                            size: 17,
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Text(
                            '会谈原音',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xff24344b),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            needsServerPlayback
                                ? '上传后可回听'
                                : '${time(position)} / ${time(duration)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xff63738a),
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      SizedBox(
                        height: 20,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 10,
                            ),
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5.5,
                            ),
                          ),
                          child: Slider(
                            value: position.clamp(
                              0,
                              duration > 0 ? duration : 1,
                            ),
                            max: duration > 0 ? duration : 1,
                            onChanged:
                                loaded && !widget.recording && duration > 0
                                ? (v) => setState(() => position = v)
                                : null,
                            onChangeEnd:
                                loaded && !widget.recording && duration > 0
                                ? (v) => action('seek', v)
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TimedNotice(message, error: true),
              ),
          ],
        ),
      );
    }
    return Container(
    padding: const EdgeInsets.all(18),
    constraints: const BoxConstraints(minHeight: 223),
    margin: const EdgeInsets.only(top: 12, bottom: 18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '本次会谈原音',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    needsServerPlayback
                        ? '此格式上传后可回听'
                        : '${time(duration)} · 原始会谈录音',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xff63738a),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 49,
              height: 49,
              child: IconButton.filled(
                onPressed: loading || widget.recording || needsServerPlayback
                    ? null
                    : () => action('play'),
                icon: loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        playing
                            ? CupertinoIcons.pause
                            : CupertinoIcons.play_arrow,
                        size: 25,
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 35,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: const Color(0xff4968ba),
              inactiveTrackColor: const Color(0xffd2d6dd),
              thumbColor: const Color(0xff4968ba),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(
              padding: EdgeInsets.zero,
              value: position.clamp(0, duration),
              max: duration > 0 ? duration : 1,
              onChanged:
                  duration > 0 && !widget.recording && !needsServerPlayback
                  ? (v) => action('seek', v)
                  : null,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              time(position),
              style: const TextStyle(fontSize: 12, color: Color(0xff63738a)),
            ),
            Text(
              time(duration),
              style: const TextStyle(fontSize: 12, color: Color(0xff63738a)),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed:
                  duration > 0 && !widget.recording && !needsServerPlayback
                  ? () => action('seek', position - 15)
                  : null,
              child: const Text('−15秒', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed:
                  duration > 0 && !widget.recording && !needsServerPlayback
                  ? () => action('seek', 0)
                  : null,
              child: const Text('从头回放', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed:
                  duration > 0 && !widget.recording && !needsServerPlayback
                  ? () => action('seek', position + 15)
                  : null,
              child: const Text('+15秒', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        if (message.isNotEmpty)
          TimedNotice(message, key: ValueKey(message), error: true),
      ],
    ),
  );
  }
}
