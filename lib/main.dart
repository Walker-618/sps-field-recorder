import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';

const navy = Color(0xff0f2537),
    gold = Color(0xff9c7638),
    cream = Color(0xfff7f5ef);

void main() => runApp(const FieldApp());

class FieldApp extends StatelessWidget {
  final bool autoRestore;
  const FieldApp({super.key, this.autoRestore = true});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '智策现场',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: navy,
        primary: navy,
        secondary: gold,
      ),
      scaffoldBackgroundColor: cream,
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xffe6e1d6)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
    home: FieldShell(autoRestore: autoRestore),
  );
}

class FieldShell extends StatefulWidget {
  final bool autoRestore;
  const FieldShell({super.key, this.autoRestore = true});

  @override
  State<FieldShell> createState() => _FieldShellState();
}

class _FieldShellState extends State<FieldShell> with WidgetsBindingObserver {
  final host = TextEditingController(text: kDefaultServerUrl),
      account = TextEditingController(),
      password = TextEditingController(),
      alias = TextEditingController(),
      salutation = TextEditingController(),
      publicSummary = TextEditingController(),
      publicActions = TextEditingController();
  final client = http.Client();
  AudioRecorder? recorder;
  FieldApi? api;

  int tabIndex = 0;
  bool restoring = false;
  bool showServerInput = kDefaultServerUrl.isEmpty;

  Map<String, String> people = {};
  String? selected;
  String? selectedSession;
  Map<String, dynamic>? sessionData;
  List<dynamic> sessions = [], reports = [];

  bool checked = false;
  String proposalKey = '';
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
    for (final field in [salutation, publicSummary, publicActions]) {
      field.addListener(() {
        proposalKey = '';
      });
    }
    if (widget.autoRestore) {
      unawaited(_restoreSavedSession());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tick?.cancel();
    recorder?.dispose();
    client.close();
    for (final field in [
      host,
      account,
      password,
      alias,
      salutation,
      publicSummary,
      publicActions,
    ]) {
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

  Future<File> _sessionFile() async {
    final root = await getApplicationSupportDirectory();
    return File('${root.path}/advisor_session.json');
  }

  Future<void> _saveSessionState(FieldApi service) async {
    final f = await _sessionFile();
    await f.writeAsString(
      jsonEncode({
        'server': service.server.toString(),
        'token': service.token,
        'advisor': service.advisorName,
        'account': account.text.trim(),
      }),
      flush: true,
    );
  }

  Future<void> _clearSavedToken() async {
    try {
      final f = await _sessionFile();
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        // 保留上次使用的企业服务器地址和账号，只清掉登录令牌，避免下次再填网址。
        await f.writeAsString(
          jsonEncode({
            'server': raw['server'] ?? host.text.trim(),
            'account': raw['account'] ?? account.text.trim(),
          }),
          flush: true,
        );
      }
    } catch (_) {}
  }

  Future<void> _restoreSavedSession() async {
    setState(() => restoring = true);
    try {
      final f = await _sessionFile();
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final savedServer = (data['server'] as String? ?? '').trim();
      final savedAccount = (data['account'] as String? ?? '').trim();
      final savedToken = (data['token'] as String? ?? '').trim();
      if (savedServer.isNotEmpty) {
        host.text = savedServer;
        showServerInput = false;
      }
      if (savedAccount.isNotEmpty) {
        account.text = savedAccount;
      }
      if (savedServer.isEmpty || savedToken.isEmpty) return;

      final service = FieldApi(
        serverOrigin(savedServer),
        client,
        initialToken: savedToken,
        advisorName: data['advisor'] as String? ?? savedAccount,
      );
      await service.verifySession();
      people = await service.customers();
      api = service;
      await _recoverPendingDraft();
      if (selected == null && people.isNotEmpty) {
        selected = people.keys.first;
        await loadHistory();
      }
    } catch (_) {
      api = null;
    } finally {
      if (mounted) {
        setState(() => restoring = false);
      }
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
        password.clear();
        await _clearSavedToken();
      }
      failed = true;
      message = e.message;
    } on FormatException catch (e) {
      failed = true;
      message = e.message;
    } on FileSystemException {
      failed = true;
      message = '无法读取或保存本地文件，请检查手机存储空间';
    } catch (_) {
      failed = true;
      message = '操作未完成，请检查网络、麦克风权限或服务地址后重试';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> signIn() async {
    final serverText = host.text.trim().isNotEmpty
        ? host.text.trim()
        : kDefaultServerUrl;
    if (serverText.isEmpty) {
      showServerInput = true;
      throw const Failure('请先填写企业服务地址');
    }
    final server = serverOrigin(serverText);
    if (account.text.trim().isEmpty || password.text.isEmpty) {
      throw const Failure('请输入顾问账号和密码');
    }
    final service = FieldApi(server, client);
    await service.login(account.text.trim(), password.text);
    password.clear();
    people = await service.customers();
    api = service;
    showServerInput = false;
    await _saveSessionState(service);
    selected = null;
    sessions = [];
    reports = [];
    selectedSession = null;
    sessionData = null;
    consent = false;
    clip = null;
    await _recoverPendingDraft();
    if (selected == null && people.isNotEmpty) {
      selected = people.keys.first;
      await loadHistory();
    }
  }

  Future<void> _recoverPendingDraft() async {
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
        message = '发现未上传的本地录音草稿，请核对后上传';
        break;
      }
    }
  }

  Future<Directory> drafts() async {
    final root = await getApplicationSupportDirectory();
    final folder = Uri.encodeComponent(api!.server.authority);
    return Directory('${root.path}/pending/$folder').create(recursive: true);
  }

  Future<void> createCustomer() async {
    final name = alias.text.trim();
    if (name.isEmpty) throw const Failure('请输入客户代称');
    final key = await api!.create(name);
    people = {key: name, ...people};
    selected = key;
    alias.clear();
    consent = false;
    await loadHistory();
    message = '已新建客户「$name」';
  }

  Future<File> nextFile(String source, String ext) async {
    id = const Uuid().v4();
    mode = source;
    seconds = 0;
    return File('${(await drafts()).path}/$selected.$id.$source.$ext');
  }

  Future<void> start() async {
    if (selected == null) throw const Failure('请先选择或新建一位客户');
    if (!consent) throw const Failure('请先勾选“已获得录音与存档授权”');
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
    if (selected == null) throw const Failure('请先选择或新建一位客户');
    if (!consent) throw const Failure('请先勾选“已获得录音与存档授权”');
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
      throw const Failure('请选择 M4A、WAV、MP3、AAC 或 WebM 音频');
    }
    final length = await file.length();
    if (length == 0 || length > api!.maxBytes) {
      throw const Failure('文件为空或超过单次上传上限，请分段导入');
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
    String? sessionId;
    if (!discard) {
      if (!consent || size == 0) throw const Failure('请核对授权与音频');
      final receipt = await api!.archive(clip!, customer, id, mode);
      sessionId = receipt['id'] as String;
    }
    await clip!.delete();
    clip = null;
    consent = false;
    seconds = 0;
    await loadHistory(sessionId);
    if (!discard) {
      tabIndex = 1; // 上传后切到“客户会谈”页直接查看处理结果与核对
      message = '音频已归档至「${people[customer]}」，可查看分析结果并生成双 PDF';
    } else {
      message = '已放弃本地草稿';
    }
  }

  Future<void> loadHistory([String? chosen]) async {
    selectedSession = null;
    sessionData = null;
    checked = false;
    proposalKey = '';
    sessions = [];
    reports = [];
    if (selected == null || api == null) return;
    final h = await api!.timeline(selected!);
    sessions = h['sessions'] as List;
    reports = h['proposals'] as List;
    final target = chosen ?? (sessions.isNotEmpty ? sessions.first['id'] as String : null);
    if (target != null && sessions.any((s) => s['id'] == target)) {
      await selectSession(target);
    }
  }

  Future<void> selectSession(String? key) async {
    selectedSession = key;
    sessionData = null;
    checked = false;
    proposalKey = '';
    if (key == null) return;
    sessionData = await api!.session(key);
    final slots = sessionData!['slots_jsonb'] as Map? ?? {};
    salutation.text = people[selected] ?? '';
    publicSummary.text = slots['__client_summary'] as String? ?? '';
    publicActions.text = slots['__client_actions'] as String? ?? '';
  }

  Future<void> generate() async {
    if (!checked) throw const Failure('请先勾选确认已核对对客内容');
    if (proposalKey.isEmpty) proposalKey = const Uuid().v4();
    await api!.generate(
      selected!,
      selectedSession!,
      salutation.text,
      publicSummary.text,
      publicActions.text,
      proposalKey,
    );
    await loadHistory(selectedSession);
    tabIndex = 2; // 生成后直接进入“报告”页一键分享或保存
    message = '客户版与顾问版 PDF 已生成，可直接调用系统分享或保存';
  }

  Future<void> exportReport(String pid, bool internal) async {
    final data = await api!.pdf(pid, internal);
    final root = await getTemporaryDirectory();
    final file = File(
      '${root.path}/${internal ? "内部顾问简报" : "客户规划建议书"}-$pid.pdf',
    );
    await file.writeAsBytes(data, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: internal ? '顾问内部简报 · 严禁对客转发' : '客户规划建议书',
      ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'ready':
        return '已分析';
      case 'awaiting_services':
        return '待配置 AI 服务';
      case 'analysis_failed':
        return '分析失败（可重试）';
      case 'processing':
        return '分析中';
      default:
        return '已归档';
    }
  }

  String _shortTime(String? iso) {
    if (iso == null || iso.length < 16) return iso ?? '';
    return iso.replaceFirst('T', ' ').substring(0, 16);
  }

  bool _hasAdvisorReport(dynamic proposal) {
    final theme = proposal['theme'] as String? ?? '';
    return theme == 'cy-capital-v1' || theme == 'cy-capital-v2';
  }

  Widget _banner() {
    if (message.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: failed ? const Color(0xffffeae6) : const Color(0xffe5f1eb),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: failed ? const Color(0xffe0a399) : const Color(0xffb4d6c4),
        ),
      ),
      child: Text(
        message,
        style: TextStyle(color: failed ? Colors.red.shade900 : navy),
      ),
    );
  }

  Widget _buildLoginView() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 18),
        const Text(
          'ADVISORY FIELD',
          style: TextStyle(
            letterSpacing: 2.4,
            color: gold,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '智策现场',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: navy,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '首次登录顾问账号后将自动保持登录态，日常打开即可直接录音、核对会谈与分享报告。',
          style: TextStyle(color: Color(0xff5b6975), height: 1.5),
        ),
        const SizedBox(height: 20),
        _banner(),
        TextField(
          controller: account,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: '顾问账号'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: password,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          onSubmitted: (_) => run(signIn),
          decoration: const InputDecoration(labelText: '密码'),
        ),
        if (showServerInput) ...[
          const SizedBox(height: 14),
          TextField(
            controller: host,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: '企业服务器地址（首次配置后自动记住）',
              hintText: 'https://你的服务地址',
            ),
          ),
        ] else ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => showServerInput = true),
              icon: const Icon(Icons.tune, size: 18),
              label: Text(
                '服务地址：${host.text.trim().isEmpty ? kDefaultServerUrl : host.text.trim()}（修改）',
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () => run(signIn),
          child: const Text('登录并进入工作台'),
        ),
      ],
    );
  }

  Widget _customerSelectorCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  '当前客户',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: navy,
                  ),
                ),
                const Spacer(),
                if (clip == null)
                  TextButton(
                    onPressed: () => run(() async {
                      people = await api!.customers();
                      if (selected != null && !people.containsKey(selected)) {
                        selected = people.isNotEmpty ? people.keys.first : null;
                      }
                      await loadHistory();
                    }),
                    child: const Text('刷新'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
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
                onChanged: (v) => run(() async {
                  selected = v;
                  consent = false;
                  await loadHistory();
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: alias,
                maxLength: 24,
                decoration: InputDecoration(
                  labelText: '快速新建客户代称',
                  counterText: '',
                  suffixIcon: TextButton(
                    onPressed: () => run(createCustomer),
                    child: const Text('建档'),
                  ),
                ),
              ),
            ] else
              Text(
                people[selected] ?? '已选客户',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: navy,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordTab() {
    final ready = selected != null && consent;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _banner(),
        _customerSelectorCard(),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: consent,
                  onChanged: recording
                      ? null
                      : (v) => setState(() => consent = v ?? false),
                  title: const Text('已获得客户录音与存档授权'),
                ),
                const Divider(height: 24),
                if (recording || clip == null) ...[
                  Center(
                    child: Text(
                      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.w300,
                        color: navy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: recording
                          ? const Color(0xff9b2c2c)
                          : const Color(0xffb5383a),
                    ),
                    onPressed: ready
                        ? () => run(recording ? stop : start)
                        : null,
                    icon: Icon(recording ? Icons.stop : Icons.mic),
                    label: Text(recording ? '结束录音' : '开始现场录音'),
                  ),
                  if (!recording) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: ready ? () => run(pick) : null,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('从手机文件导入音频'),
                    ),
                  ],
                ] else ...[
                  Text(
                    '待上传：${mode == "onsite" ? "现场录音" : "导入音频"} · ${(size / 1048576).toStringAsFixed(2)} MB',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: navy,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: ready ? () => run(finish) : null,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('上传并开始 AI 分析'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('放弃这条未上传音频？'),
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
                    child: const Text('放弃本地草稿'),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  '单次音频上限 ${api!.maxBytes ~/ 1048576} MB，支持 M4A、WAV、MP3、AAC、WebM。录音时保持前台。',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xff677581),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSessionTab() {
    final slots = sessionData?['slots_jsonb'] as Map? ?? {};
    final live = slots['__mode'] == 'live';
    final advisorNotes = slots['__advisor_notes'] as String? ?? '';
    final visibleSlots = slots.entries
        .where((e) => !e.key.toString().startsWith('__'))
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _banner(),
        _customerSelectorCard(),
        const SizedBox(height: 12),
        if (selected == null)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('请先选择或新建一位客户以查看会谈记录。'),
            ),
          )
        else ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text(
                        '历史会谈',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: navy,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () =>
                            run(() => loadHistory(selectedSession)),
                        child: const Text('刷新记录'),
                      ),
                    ],
                  ),
                  if (sessions.isEmpty)
                    const Text('该客户暂无会谈录音，可切换到「录音」开始录制或导入。')
                  else
                    DropdownButtonFormField<String>(
                      key: ValueKey('session-$selectedSession'),
                      initialValue: selectedSession,
                      isExpanded: true,
                      hint: const Text('选择会谈记录'),
                      items: [
                        for (final s in sessions)
                          DropdownMenuItem(
                            value: s['id'] as String,
                            child: Text(
                              '${_shortTime(s['created_at'] as String?)} · ${_statusLabel(s['status'] as String? ?? "")}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => run(() => selectSession(v)),
                    ),
                ],
              ),
            ),
          ),
          if (sessionData != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      sessionData!['status'] == 'ready'
                          ? (live ? '真实 AI 分析完成 · 请核对' : '指定合成样本演示')
                          : _statusLabel(sessionData!['status'] as String? ?? ''),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: gold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      sessionData!['summary'] as String? ?? '暂无摘要',
                      style: const TextStyle(height: 1.6),
                    ),
                    if (visibleSlots.isNotEmpty) ...[
                      const Divider(height: 22),
                      const Text(
                        '客户关键信息',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final e in visibleSlots)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('${e.key}：${e.value}'),
                        ),
                    ],
                    if (advisorNotes.isNotEmpty) ...[
                      const Divider(height: 22),
                      const Text(
                        '顾问内部判断与跟进建议（仅内部可见）',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xff8e2b2b),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(advisorNotes, style: const TextStyle(height: 1.6)),
                    ],
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('查看转写稿与知识引用'),
                      children: [
                        for (final t
                            in sessionData!['transcript_jsonb'] as List? ?? [])
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${t['speaker']}：${t['text']}'),
                          ),
                        for (final m in sessionData!['matches'] as List? ?? [])
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '参考：${m['title']} · 修订 ${m['revision']}',
                            ),
                            subtitle: Text(m['body'] as String),
                          ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton(
                        onPressed: () => run(() async {
                          await api!.analyze(selectedSession!);
                          await loadHistory(selectedSession);
                        }),
                        child: const Text('重新调用 AI 分析'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (sessionData!['status'] == 'ready') ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        '核对并生成客户与顾问双 PDF',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: salutation,
                        maxLength: 24,
                        decoration: const InputDecoration(labelText: '客户尊称'),
                      ),
                      if (live) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: publicSummary,
                          minLines: 3,
                          maxLines: 8,
                          maxLength: 3000,
                          decoration: const InputDecoration(
                            labelText: '对客回顾（将写入客户 PDF）',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: publicActions,
                          minLines: 4,
                          maxLines: 10,
                          maxLength: 5000,
                          decoration: const InputDecoration(
                            labelText: '对客建议与下一步（将写入客户 PDF）',
                          ),
                        ),
                      ],
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: checked,
                        onChanged: (v) => setState(() => checked = v ?? false),
                        title: const Text('已核对客户称呼与对客正文内容'),
                      ),
                      FilledButton(
                        onPressed: checked ? () => run(generate) : null,
                        child: const Text('生成双版本 PDF'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ],
    );
  }

  Widget _buildReportsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _banner(),
        _customerSelectorCard(),
        const SizedBox(height: 12),
        if (reports.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('当前客户还没有生成过报告。可在「会谈」核对分析结果后一键生成。'),
            ),
          )
        else
          for (final p in reports)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${people[selected] ?? ""} · 方案 V${p['version']}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: navy,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () =>
                          run(() => exportReport(p['id'] as String, false)),
                      icon: const Icon(Icons.ios_share),
                      label: const Text('客户版 PDF · 分享或保存'),
                    ),
                    if (_hasAdvisorReport(p)) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () =>
                            run(() => exportReport(p['id'] as String, true)),
                        icon: const Icon(Icons.lock_outline),
                        label: const Text('顾问内部简报 PDF · 仅限内部'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildAccountTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _banner(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '当前顾问账号',
                  style: TextStyle(color: gold, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  api!.advisorName.isNotEmpty ? api!.advisorName : '已登录顾问',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 12),
                Text('当前服务器：${api!.server}'),
                Text('单次音频上限：${api!.maxBytes ~/ 1048576} MB'),
                Text('待上传草稿：${clip == null ? "无" : "1 条未上传"}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '说明',
                  style: TextStyle(fontWeight: FontWeight.w600, color: navy),
                ),
                const SizedBox(height: 8),
                const Text(
                  '登录状态已安全保存在本机，日常打开即可直接使用。若更换设备或切换服务器，点击下方退出登录即可同步使旧端登录失效。',
                  style: TextStyle(color: Color(0xff5b6975), height: 1.5),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: recording
                      ? null
                      : () => run(() async {
                          await api!.logout();
                          await _clearSavedToken();
                          api = null;
                          sessionData = null;
                          reports = [];
                          tabIndex = 0;
                          message = '已退出登录；其他设备的旧登录也已同时失效';
                        }),
                  icon: const Icon(Icons.logout),
                  label: const Text('安全退出登录'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (restoring) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 14),
              Text('正在进入工作台…'),
            ],
          ),
        ),
      );
    }

    if (api == null) {
      return Scaffold(
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: busy,
            child: Column(
              children: [
                if (busy) const LinearProgressIndicator(),
                Expanded(child: _buildLoginView()),
              ],
            ),
          ),
        ),
      );
    }

    const titles = ['现场录音', '客户会谈', '方案报告', '我的'];
    final pages = [
      _buildRecordTab(),
      _buildSessionTab(),
      _buildReportsTab(),
      _buildAccountTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: Text(titles[tabIndex]),
        centerTitle: false,
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: Column(
            children: [
              if (busy) const LinearProgressIndicator(),
              Expanded(child: pages[tabIndex]),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tabIndex,
        onDestinationSelected: recording
            ? null
            : (index) => setState(() => tabIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.mic_none),
            selectedIcon: Icon(Icons.mic),
            label: '录音',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: '会谈',
          ),
          NavigationDestination(
            icon: Icon(Icons.description_outlined),
            selectedIcon: Icon(Icons.description),
            label: '报告',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}
