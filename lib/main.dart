import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';

const navy = Color(0xff122c40), gold = Color(0xff8b6730);
void main() => runApp(const FieldApp());

class FieldApp extends StatelessWidget {
  const FieldApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '现场录音',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: navy, primary: navy),
      scaffoldBackgroundColor: const Color(0xfff7f6f2),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
    home: const FieldPage(),
  );
}

class FieldPage extends StatefulWidget {
  const FieldPage({super.key});
  @override
  State<FieldPage> createState() => _FieldPageState();
}

class _FieldPageState extends State<FieldPage> with WidgetsBindingObserver {
  final host = TextEditingController(),
      pin = TextEditingController(),
      alias = TextEditingController();
  final client = http.Client();
  AudioRecorder? recorder;
  FieldApi? api;
  Map<String, String> people = {};
  String? selected;
  bool consent = false, busy = false, recording = false, failed = false;
  String message = '', id = '', mode = '';
  File? clip;
  int size = 0, seconds = 0;
  Timer? tick;
  final stopwatch = Stopwatch();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tick?.cancel();
    recorder?.dispose();
    client.close();
    for (final field in [host, pin, alias]) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && recording && !busy) {
      run(stop);
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      message = '';
      failed = false;
    });
    try {
      await action();
    } on Failure catch (e) {
      if (e.status == 401) {
        api = null;
        pin.clear();
      }
      failed = true;
      message = e.message;
    } on FormatException catch (e) {
      failed = true;
      message = e.message;
    } on FileSystemException {
      failed = true;
      message = '无法读取或保存音频，请检查剩余空间';
    } catch (_) {
      failed = true;
      message = '操作未完成，请检查网络、录音权限和服务器地址后重试';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> pair() async {
    final server = serverOrigin(host.text);
    if (!RegExp(r'^[0-9]{10}$').hasMatch(pin.text.trim())) {
      throw const Failure('请输入 10 位配对码');
    }
    final service = FieldApi(server, client);
    await service.pair(pin.text.trim());
    pin.clear();
    people = await service.customers();
    api = service;
    selected = null;
    consent = false;
    clip = null;
    // 仅恢复当前服务返回的客户名下的私有草稿，绝不自动提交。
    for (final f in (await drafts()).listSync().whereType<File>()) {
      final parts = f.uri.pathSegments.last.split('.');
      if (parts.length == 4 &&
          people.containsKey(parts[0]) &&
          ['onsite', 'import'].contains(parts[2])) {
        selected = parts[0];
        id = parts[1];
        mode = parts[2];
        clip = f;
        size = await f.length();
        message = '发现待上传音频，请核对客户并重新确认授权';
        break;
      }
    }
  }

  Future<Directory> drafts() async {
    final root = await getApplicationSupportDirectory();
    final folder = Uri.encodeComponent(api!.server.authority);
    return Directory('${root.path}/pending/$folder').create(recursive: true);
  }

  Future<void> create() async {
    final name = alias.text.trim();
    if (name.isEmpty) throw const Failure('请输入客户代称');
    final key = await api!.create(name);
    people[key] = name;
    selected = key;
    alias.clear();
    consent = false;
  }

  Future<File> nextFile(String source, String ext) async {
    id = const Uuid().v4();
    mode = source;
    seconds = 0;
    return File('${(await drafts()).path}/$selected.$id.$source.$ext');
  }

  Future<void> start() async {
    final mic = recorder ??= AudioRecorder();
    if (!await mic.hasPermission()) {
      throw const Failure('请在系统设置中允许麦克风访问，或改用文件导入');
    }
    final file = await nextFile('onsite', 'm4a');
    await mic.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
        numChannels: 1,
      ),
      path: file.path,
    );
    clip = file;
    recording = true;
    stopwatch
      ..reset()
      ..start();
    tick = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!mounted || !recording || busy) return;
      setState(() {
        seconds = stopwatch.elapsed.inSeconds;
      });
      // 在达到服务端限制前封口，避免用户录完才发现文件过大。
      if ((await file.exists()) &&
          await file.length() >= api!.maxBytes * 0.92 &&
          recording &&
          !busy) {
        await run(stop);
      }
    });
  }

  Future<void> stop() async {
    tick?.cancel();
    stopwatch.stop();
    try {
      await recorder!.stop();
    } finally {
      recording = false;
    }
    size = await clip!.length();
    if (size == 0) throw const Failure('录音为空，请丢弃后重新录制');
  }

  Future<void> pick() async {
    const audio = XTypeGroup(
      label: '音频',
      extensions: ['wav', 'mp3', 'aac', 'm4a', 'webm'],
      uniformTypeIdentifiers: ['public.audio', 'org.webmproject.webm'],
      mimeTypes: ['audio/*'],
    );
    final file = await openFile(acceptedTypeGroups: [audio]);
    if (file == null) return;
    final ext = file.name.split('.').last.toLowerCase();
    if (!audio.extensions!.contains(ext)) {
      throw const Failure('请选择 M4A、WAV、MP3、AAC 或 WebM 文件');
    }
    final length = await file.length();
    if (length == 0 || length > api!.maxBytes) {
      throw const Failure('文件为空或超过上限，请重新选择');
    }
    final dest = await nextFile('import', ext);
    final temp = File('${dest.path}.partial');
    await file.saveTo(temp.path);
    await temp.rename(dest.path);
    clip = dest;
    size = length;
  }

  Future<void> finish({bool discard = false}) async {
    final customer = selected!;
    if (!discard) {
      if (!consent || size == 0) throw const Failure('请核对授权和音频');
      await api!.archive(clip!, customer, id, mode);
    }
    // 只移除应用私有副本，用户导入的原件保持不动。
    await clip!.delete();
    clip = null;
    consent = false;
    seconds = 0;
    message = discard ? '已放弃草稿' : '已归档至 ${people[customer]}，可在电脑工作台回放';
  }

  Widget title(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 23,
        fontWeight: FontWeight.w600,
        color: navy,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ready = selected != null && consent;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: const Text('现场录音'),
        centerTitle: false,
        actions: [
          if (api != null && !recording)
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      api = null;
                      message = '';
                    }),
              child: const Text('断开配对', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.all(22),
            children: [
              const Text(
                'FIELD   /   ADVISORY',
                style: TextStyle(
                  letterSpacing: 2.5,
                  color: gold,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              if (busy) const LinearProgressIndicator(),
              if (message.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  color: failed
                      ? const Color(0xffffe7e2)
                      : const Color(0xffe1eee9),
                  child: Text(
                    message,
                    style: TextStyle(
                      color: failed ? Colors.red.shade900 : navy,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              if (api == null) ...[
                title('连接顾问工作台'),
                const Text('电脑端点击「连接手机」，输入工作台显示的服务器地址和一次性配对码。'),
                const SizedBox(height: 22),
                TextField(
                  controller: host,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'HTTPS 服务器地址'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: pin,
                  maxLength: 10,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '10 位配对码'),
                ),
                FilledButton(
                  onPressed: () => run(pair),
                  child: const Text('配对并继续'),
                ),
              ] else ...[
                title('01    归档客户'),
                if (clip == null) ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey(selected),
                    initialValue: selected,
                    isExpanded: true,
                    hint: const Text('选择已有客户'),
                    items: [
                      for (final p in people.entries)
                        DropdownMenuItem(
                          value: p.key,
                          child: Text(p.value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      selected = v;
                      consent = false;
                    }),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: alias,
                    maxLength: 24,
                    decoration: InputDecoration(
                      labelText: '新客户代称',
                      suffixIcon: TextButton(
                        onPressed: () => run(create),
                        child: const Text('建档'),
                      ),
                    ),
                  ),
                ] else
                  Text(people[selected]!, style: const TextStyle(fontSize: 20)),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: consent,
                  onChanged: recording
                      ? null
                      : (v) => setState(() {
                          consent = v ?? false;
                        }),
                  title: const Text('已获得录音与存档授权'),
                ),
                const Divider(height: 38),
                title('02    会谈音频'),
                if (recording || clip == null) ...[
                  Center(
                    child: Text(
                      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xffa33436),
                    ),
                    onPressed: ready
                        ? () => run(recording ? stop : start)
                        : null,
                    icon: Icon(recording ? Icons.stop : Icons.mic),
                    label: Text(recording ? '结束录音' : '开始录音'),
                  ),
                  if (!recording)
                    TextButton.icon(
                      onPressed: ready ? () => run(pick) : null,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('从文件导入'),
                    ),
                ] else ...[
                  Text(
                    '${mode == "onsite" ? "现场录音" : "导入音频"}  ·  ${(size / 1048576).toStringAsFixed(2)} MB',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: ready ? () => run(finish) : null,
                    child: const Text('上传并归档'),
                  ),
                  TextButton(
                    onPressed: () async {
                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('放弃待上传的音频？'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('放弃'),
                            ),
                          ],
                        ),
                      );
                      if (yes == true && mounted) {
                        await run(() => finish(discard: true));
                      }
                    },
                    child: const Text('放弃草稿'),
                  ),
                ],
                Text(
                  '单次上限 ${api!.maxBytes ~/ 1048576} MB。录音期间请保持前台，切到后台会尝试结束录音。',
                ),
              ],
              const SizedBox(height: 18),
              const Text('模拟试用 · 请只使用测试音频', style: TextStyle(color: gold)),
            ],
          ),
        ),
      ),
    );
  }
}
