import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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
  final bool recording;
  final MeetingAudioController? controller;
  const MeetingAudioPlayer({
    super.key,
    required this.api,
    required this.sessionId,
    this.mime = 'audio/mp4',
    this.recording = false,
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
  bool loaded = false, playing = false, loading = false;
  double position = 0, duration = 0;
  String message = '';
  Timer? ticker;
  @override
  void initState() {
    super.initState();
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
        final ext = widget.mime.contains('caf')
            ? 'caf'
            : widget.mime.contains('mpeg')
            ? 'mp3'
            : widget.mime.contains('wav')
            ? 'wav'
            : widget.mime.contains('webm')
            ? 'webm'
            : 'm4a';
        final file = File('${dir.path}/${widget.sessionId}.$ext');
        if (!await file.exists()) {
          await file.writeAsBytes(
            await widget.api.audio(widget.sessionId),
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
        await MeetingAudioPlayer.bridge.invokeMethod(
          playing ? 'audioPause' : 'audioPlay',
        );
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    margin: const EdgeInsets.symmetric(vertical: 18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                '本次会谈原音',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton.filled(
              onPressed: loading || widget.recording
                  ? null
                  : () => action('play'),
              icon: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(playing ? Icons.pause : Icons.play_arrow),
            ),
          ],
        ),
        Slider(
          value: position.clamp(0, duration),
          max: duration > 0 ? duration : 1,
          onChanged: loaded ? (v) => action('seek', v) : null,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(time(position)), Text(time(duration))],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: loaded ? () => action('seek', position - 15) : null,
              child: const Text('−15秒'),
            ),
            TextButton(
              onPressed: loaded ? () => action('seek', 0) : null,
              child: const Text('从头回放'),
            ),
            TextButton(
              onPressed: loaded ? () => action('seek', position + 15) : null,
              child: const Text('+15秒'),
            ),
          ],
        ),
        if (message.isNotEmpty)
          Text(
            message,
            style: const TextStyle(color: Colors.red, fontSize: 12),
          ),
      ],
    ),
  );
}
