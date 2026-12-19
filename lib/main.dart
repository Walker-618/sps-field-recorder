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
import 'followup_page.dart';
import 'local_state.dart';
import 'audio_player.dart';
import 'report_editor.dart';
import 'caf_compact.dart';
import 'timed_notice.dart';
import 'dictation_sheet.dart';

import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

part 'orbis_views.dart';
part 'prototype_views.dart';
part 'prototype_customer.dart';
part 'prototype_account.dart';
part 'prototype_session.dart';
part 'prototype_recording.dart';
part 'experience_views.dart';

const navy = Color(0xff24344b),
    gold = Color(0xff4968ba),
    cream = Color(0xfff3f6fa),
    muted = Color(0xff63738a),
    raised = Color(0xffe8eef8),
    rule = Color(0xffdce4ef);
const customerFields = <String, String>{
  'phone': '联系电话',
  'wechat': '微信',
  'source': '客户来源',
  'family': '家庭与关系',
  'goal': '主要目标',
  'concern': '核心顾虑',
  'budget': '预算与费用口径',
  'decision': '共同决策人',
  'occupation': '职业与背景',
  'notes': '补充资料',
};
void main() => runApp(const FieldApp());

class FieldApp extends StatelessWidget {
  final bool autoRestore;
  final FieldApi? initialApi;
  const FieldApp({super.key, this.autoRestore = true, this.initialApi});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Orbis',
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: '.SF Pro Text',
      fontFamilyFallback: const ['PingFang SC', 'Noto Sans SC'],
      colorScheme: const ColorScheme.light(
        primary: gold,
        secondary: gold,
        surface: Colors.white,
        onSurface: navy,
        onPrimary: Colors.white,
        primaryContainer: raised,
        onPrimaryContainer: navy,
        secondaryContainer: raised,
        onSecondaryContainer: navy,
        outline: rule,
      ),
      scaffoldBackgroundColor: cream,
      dialogTheme: DialogThemeData(
        backgroundColor: cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: cream,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: navy,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          fontFamily: '.SF Pro Text',
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xffe7ebed)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        hintStyle: const TextStyle(fontSize: 14, color: muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: rule),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: rule),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: gold),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
    ),
    home: FieldShell(autoRestore: autoRestore, initialApi: initialApi),
  );
}

class FieldShell extends StatefulWidget {
  final bool autoRestore;
  final FieldApi? initialApi;
  const FieldShell({super.key, this.autoRestore = true, this.initialApi});
  @override
  State<FieldShell> createState() => _FieldShellState();
}

class _FieldShellState extends State<FieldShell> with WidgetsBindingObserver {
  final host = TextEditingController(text: kDefaultServerUrl),
      account = TextEditingController(),
      password = TextEditingController(),
      salutation = TextEditingController(),
      summary = TextEditingController(),
      actions = TextEditingController();
  final client = http.Client();
  FieldApi? api;
  Map<String, String> people = {};
  Map<String, dynamic> workspace = {'drafts': <String, dynamic>{}};
  List<Map<String, dynamic>> todayTasks = [], followups = [], tasks = [];
  List<dynamic> sessions = [], reports = [];
  List<Map<String, dynamic>> customerRows = [],
      meetingRows = [],
      documents = [];
  Map<String, dynamic> currentCustomer = {}, myInfo = {}, myStats = {};
  final customerSearch = TextEditingController(),
      meetingSearch = TextEditingController();
  final audioController = MeetingAudioController();
  String clientMode = 'all',
      clientStage = '',
      clientNeed = '',
      meetingPeriod = 'all',
      sessionOrigin = 'reports',
      taskOrigin = 'home';
  DateTimeRange? meetingRange;
  bool tasksDone = false, meetingFromCustomer = false;
  int sessionTab = 0;
  int openTaskCount = 0;
  Timer? searchDelay;
  bool customerMore = false, meetingMore = false;
  Timer? sessionPoll;
  Timer? customerPoll;
  void change(VoidCallback fn) => setState(fn);
  Map<String, dynamic>? sessionData, taskDetail;
  String? selected, sessionId;
  String page = 'home',
      filter = '全部',
      today = DateTime.now().toIso8601String().substring(0, 10),
      message = '',
      proposalKey = '';
  bool busy = false,
      restoring = false,
      failed = false,
      checked = false,
      consent = false;
  bool showServer = kDefaultServerUrl.isEmpty;
  String? clipCustomer, clipId;
  String clipMode = 'onsite';
  File? clip;
  int size = 0, seconds = 0;
  bool recording = false, paused = false, stopping = false;
  List<int> clipMarks = [];
  double recordLevel = 0;
  StreamSubscription<Amplitude>? recordAmplitudes;
  AudioRecorder? recorder;
  StreamSubscription<RecordState>? recordStates;
  Timer? ticker;
  final watch = Stopwatch();
  Future<void> saves = Future.value();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final f in [salutation, summary, actions]) {
      f.addListener(() => proposalKey = '');
    }
    if (widget.initialApi != null) {
      api = widget.initialApi;
      unawaited(run(refresh));
    } else if (widget.autoRestore) {
      unawaited(restore());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    sessionPoll?.cancel();
    searchDelay?.cancel();
    customerPoll?.cancel();
    customerSearch.dispose();
    meetingSearch.dispose();
    recordStates?.cancel();
    recordAmplitudes?.cancel();
    recorder?.dispose();
    client.close();
    for (final c in [host, account, password, salutation, summary, actions]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && api != null) {
      unawaited(controlRecording(reconcileRecorder));
    }
  }

  String get scope => '${api!.server.authority}|${account.text.trim()}';
  Future<Directory> draftDir() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/pending/v2/${Uri.encodeComponent(scope)}',
  ).create(recursive: true);
  Future<void> saveWorkspace() async {
    if (api == null || widget.initialApi != null) return;
    workspace['clip'] = clip == null
        ? null
        : {
            'path': clip!.path,
            'customer_id': clipCustomer,
            'id': clipId,
            'mode': clipMode,
            'consent': consent,
            'seconds': seconds,
            'marks': clipMarks,
          };
    final data = jsonEncode(workspace), savedScope = scope;
    final next = saves.catchError((_) {}).then((_) async {
      final f = await LocalState.workspaceFile(savedScope),
          temp = await LocalState.workspaceFile('$savedScope-writing');
      await temp.writeAsString(data, flush: true);
      await temp.rename(f.path);
    });
    saves = next;
    await next;
  }

  Future<void> restoreWorkspace() async {
    workspace = {'drafts': <String, dynamic>{}};
    clip = null;
    clipCustomer = null;
    clipId = null;
    size = 0;
    seconds = 0;
    clipMarks = [];
    consent = false;
    final f = await LocalState.workspaceFile(scope);
    if (await f.exists()) {
      workspace = Map<String, dynamic>.from(
        jsonDecode(await f.readAsString()) as Map,
      );
    }
    workspace['drafts'] ??= <String, dynamic>{};
    final saved = workspace['clip'] as Map?;
    if (saved != null &&
        people.containsKey(saved['customer_id']) &&
        await File(saved['path'] as String).exists()) {
      clip = File(saved['path'] as String);
      clipCustomer = saved['customer_id'] as String;
      clipId = saved['id'] as String;
      clipMode = saved['mode'] as String;
      consent = saved['consent'] == true;
      seconds = (saved['seconds'] as int?) ?? 0;
      clipMarks = (saved['marks'] as List? ?? []).whereType<int>().toList();
      size = await clip!.length();
      message = '发现未上传录音，请核对客户归属后上传。';
    } else {
      final legacy = Directory(
        '${(await getApplicationSupportDirectory()).path}/pending/${Uri.encodeComponent(api!.server.authority)}',
      );
      if (await legacy.exists()) {
        for (final file in legacy.listSync().whereType<File>()) {
          final parts = file.uri.pathSegments.last.split('.');
          if (parts.length == 4 &&
              people.containsKey(parts[0]) &&
              ['onsite', 'import'].contains(parts[2])) {
            clip = file;
            clipCustomer = parts[0];
            clipId = parts[1];
            clipMode = parts[2];
            size = await file.length();
            message = '找回旧版待上传录音，请重新确认授权。';
            break;
          }
        }
      }
    }
  }

  Future<void> restore() async {
    setState(() => restoring = true);
    try {
      final saved = await LocalState.readSession();
      host.text = saved['server'] as String? ?? kDefaultServerUrl;
      account.text = saved['account'] as String? ?? '';
      showServer = host.text.isEmpty;
      final token = saved['token'] as String? ?? '';
      if (token.isNotEmpty && host.text.isNotEmpty) {
        final service = FieldApi(
          serverOrigin(host.text),
          client,
          initialToken: token,
          advisorName: saved['advisor'] as String? ?? '',
        );
        await service.verifySession();
        api = service;
        await refresh();
        await restoreWorkspace();
      }
    } catch (_) {
      api = null;
      message = '请重新登录；本机草稿仍保留。';
    } finally {
      if (mounted) setState(() => restoring = false);
    }
  }

  Future<void> signIn() async {
    if (account.text.trim().isEmpty || password.text.isEmpty) {
      throw const Failure('请输入员工账号和密码。');
    }
    final service = FieldApi(serverOrigin(host.text), client);
    await service.login(account.text.trim(), password.text);
    password.clear();
    await LocalState.saveSession({
      'server': service.server.toString(),
      'account': account.text.trim(),
      'token': service.token,
      'advisor': service.advisorName,
    });
    api = service;
    selected = null;
    page = 'home';
    showServer = false;
    await refresh();
    await restoreWorkspace();
  }

  Future<void> refresh() async {
    people = await api!.customers();
    myInfo = await api!.profile();
    final result = await api!.today();
    today = result['date'] as String;
    todayTasks = await api!.rows('v2/tasks', {
      'status': tasksDone ? 'done' : 'open',
    });
    openTaskCount = tasksDone
        ? (await api!.rows('v2/tasks', {'status': 'open'})).length
        : todayTasks.length;
    await orbisLoadCustomers();
    await orbisLoadMeetings();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
      message = '';
    });
    try {
      await fn();
    } on Failure catch (e) {
      if (e.status == 401) {
        try {
          if (recording) {
            await stopRecording();
          }
          await saveWorkspace();
        } catch (_) {
          /* 保留文件，下一次原账号登录后核对。 */
        }
        api = null;
        await LocalState.clearSession(host.text, account.text.trim());
      }
      failed = true;
      message = e.message;
    } on FormatException catch (e) {
      failed = true;
      message = e.message;
    } catch (_) {
      failed = true;
      message = '操作未完成，请检查网络、麦克风或存储后重试；未提交草稿会保留。';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void navigate(String target) {
    setState(() => page = target);
  }

  Future<bool> confirm(String title, String description) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
  Future<String?> chooseCustomer(String action) async {
    final alias = TextEditingController();
    final searchController = TextEditingController();
    String query = '';
    String? picked;
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (c, update) => Scaffold(
            appBar: AppBar(
              toolbarHeight: 64,
              centerTitle: true,
              title: Text(
                action == 'meeting' ? '开始会谈' : '客户跟进',
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: '.SF Pro Text',
                ),
              ),
              leading: IconButton(
                tooltip: '返回',
                icon: const Icon(CupertinoIcons.chevron_left, size: 18),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
            body: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(21, 8, 21, 28),
                children: [
                  pTitle('选择客户'),
                  const SizedBox(height: 12),
                  pText(
                    action == 'meeting' ? '确认本次会谈归属' : '确认本次跟进归属',
                    size: 13,
                    color: muted,
                  ),
                  const SizedBox(height: 24),
                  pSearch(
                    searchController,
                    '搜索客户',
                    () async => update(() {
                      query = searchController.text;
                      picked = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  for (final entry in people.entries.where(
                    (e) => e.value.contains(query),
                  ))
                    InkWell(
                      onTap: () => update(() => picked = entry.key),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: rule)),
                        ),
                        child: Row(
                          children: [
                            pAvatar(entry.value),
                            const SizedBox(width: 13),
                            Expanded(
                              child: pText(
                                entry.value,
                                size: 17,
                                weight: FontWeight.w600,
                              ),
                            ),
                            Icon(
                              picked == entry.key
                                  ? CupertinoIcons.check_mark_circled_solid
                                  : CupertinoIcons.circle,
                              size: 23,
                              color: picked == entry.key ? gold : rule,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    icon: const Icon(CupertinoIcons.plus, size: 17),
                    label: const Text('新建客户'),
                    onPressed: () async {
                      final name = await showDialog<String>(
                        context: ctx,
                        builder: (dialog) => AlertDialog(
                          title: const Text('新建客户'),
                          content: TextField(
                            controller: alias,
                            autofocus: true,
                            maxLength: 24,
                            decoration: const InputDecoration(
                              labelText: '新客户代称',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialog),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialog, alias.text.trim()),
                              child: const Text('建档'),
                            ),
                          ],
                        ),
                      );
                      if (name == null || name.isEmpty) return;
                      try {
                        final id = await api!.create(name);
                        if (!ctx.mounted) return;
                        setState(() => people[id] = name);
                        update(() {
                          picked = id;
                          query = '';
                        });
                      } catch (_) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('建档未完成，请稍后重试。')),
                          );
                        }
                      }
                    },
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: picked == null
                        ? null
                        : () => Navigator.pop(ctx, picked),
                    child: Text(
                      action == 'meeting' ? '确认客户，进入准备' : '记录这位客户的跟进',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    alias.dispose();
    searchController.dispose();
    return result;
  }

  Future<void> begin(String action) async {
    if (busy) return;
    if (action == 'meeting' && (recording || clip != null)) {
      navigate('record');
      return;
    }
    meetingFromCustomer = page == 'client' && selected != null;
    final customer = meetingFromCustomer
        ? selected
        : await chooseCustomer(action);
    if (customer == null || !mounted) return;
    if (action == 'meeting') {
      await run(() async {
        selected = customer;
        currentCustomer = Map<String, dynamic>.from(
          await api!.get('v2/customers/$customer') as Map,
        );
        people[customer] = currentCustomer['alias'].toString();
        sessions = [];
        reports = [];
        followups = [];
        tasks = [];
        sessionData = null;
        sessionId = null;
        consent = false;
        page = 'prep';
      });
    } else {
      final drafts = workspace['drafts'] as Map;
      final data = Map<String, dynamic>.from(drafts[customer] as Map? ?? {});
      drafts[customer] = data;
      final result = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => FollowupPage(
            api: api!,
            customerId: customer,
            customerName: people[customer]!,
            today: today,
            draft: data,
            saveDraft: saveWorkspace,
            draftDirectory: draftDir,
            meetingActive: recording,
          ),
        ),
      );
      if (!mounted) return;
      if (result == true) {
        await run(() async {
          selected = customer;
          await loadCustomer();
          await refresh();
          page = 'client';
          message = '跟进已提交至「${people[customer]}」。';
        });
      }
    }
  }

  List customerDocuments = [];

  Future<void> loadCustomer() async {
    if (selected == null) return;
    final id = selected!;
    currentCustomer = Map<String, dynamic>.from(
      await api!.get('v2/customers/$id') as Map,
    );
    people[id] = currentCustomer['alias'].toString();
    final result = await api!.timeline(id);
    followups = await api!.followups(id);
    tasks = [
      ...await api!.rows('v2/tasks', {'cid': id, 'status': 'open'}),
      ...await api!.rows('v2/tasks', {'cid': id, 'status': 'done'}),
    ];
    sessions = result['sessions'] as List;
    reports = result['proposals'] as List;
    customerDocuments = (result['documents'] as List?) ?? [];
  }

  Future<void> openCustomer(String id) async {
    selected = id;
    filter = '概览';
    await loadCustomer();
    page = 'client';
    customerPoll?.cancel();
    var attempts = 0;
    customerPoll = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (!mounted || page != 'client' || selected != id || ++attempts > 15) {
        customerPoll?.cancel();
        return;
      }
      if (busy) return;
      try {
        final data = Map<String, dynamic>.from(
          await api!.get('v2/customers/$id', {'check_ai': 'false'}) as Map,
        );
        if (mounted && selected == id) {
          setState(() => currentCustomer = data);
          if ([
            'ready',
            'empty',
            'awaiting_services',
            'failed',
          ].contains((data['ai_brief'] as Map?)?['status'])) {
            customerPoll?.cancel();
          }
        }
      } catch (_) {
        customerPoll?.cancel();
      }
    });
  }

  Future<void> addTask() async {
    final customer = selected!;
    final plans =
        workspace.putIfAbsent('plans', () => <String, dynamic>{}) as Map;
    final saved = Map<String, dynamic>.from(plans[customer] as Map? ?? {});
    plans[customer] = saved;
    final content = TextEditingController(
      text: saved['content'] as String? ?? '',
    );
    DateTime? due = DateTime.tryParse(saved['due_date'] as String? ?? '');
    void remember() {
      final day = due?.toIso8601String().substring(0, 10);
      if (saved['content'] != content.text || saved['due_date'] != day) {
        saved.remove('request_id');
      }
      saved.addAll({'content': content.text, 'due_date': day});
    }

    content.addListener(remember);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (ctx, update) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * .74,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '为${people[customer]}安排',
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: content,
                    maxLength: 120,
                    minLines: 3,
                    maxLines: 5,
                    onChanged: (_) => update(() {}),
                    decoration: const InputDecoration(
                      labelText: '处理事项',
                      filled: true,
                      fillColor: Colors.white,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async {
                        await showDictationSheet(
                          ctx,
                          content,
                          title: '处理事项',
                          maxLength: 120,
                          meetingActive: recording,
                        );
                        if (ctx.mounted) update(() {});
                      },
                      icon: const Icon(CupertinoIcons.mic),
                      label: const Text('语音输入'),
                    ),
                  ),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    tileColor: Colors.white,
                    leading: const Icon(CupertinoIcons.calendar),
                    title: Text(
                      due == null
                          ? '选择处理日期'
                          : due!.toIso8601String().substring(0, 10),
                    ),
                    trailing: const Icon(CupertinoIcons.chevron_right),
                    onTap: () async {
                      final value = await showDatePicker(
                        context: ctx,
                        initialDate: due ?? DateTime.parse(today),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (value != null && ctx.mounted) {
                        update(() => due = value);
                        remember();
                      }
                    },
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: content.text.trim().isEmpty || due == null
                          ? null
                          : () => Navigator.pop(c, true),
                      child: const Text('保存安排'),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('暂存并关闭'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    remember();
    await saveWorkspace();
    if (result == true) {
      saved['request_id'] ??= const Uuid().v4();
      await run(() async {
        await saveWorkspace();
        await api!.saveTask(
          customer,
          content.text.trim(),
          due!.toIso8601String().substring(0, 10),
          saved['request_id'] as String,
        );
        plans.remove(customer);
        await saveWorkspace();
        await loadCustomer();
        await refresh();
        message = '安排已保存。';
      });
    }
    content.dispose();
  }

  RecordConfig captureConfig(bool opus) => RecordConfig(
    encoder: opus ? AudioEncoder.opus : AudioEncoder.aacLc,
    bitRate: opus ? 16000 : 24000,
    sampleRate: opus ? 48000 : 24000,
    numChannels: 1,
    audioInterruption: AudioInterruptionMode.pause,
    iosConfig: IosRecordConfig(
      categoryOptions: [
        IosAudioCategoryOption.defaultToSpeaker,
        IosAudioCategoryOption.allowBluetooth,
      ],
    ),
  );

  Future<void> startRecording() async {
    if (selected == null || !consent) throw const Failure('先选择客户并确认录音与存档同意。');
    if (clip != null) throw const Failure('请先处理上一段未上传录音。');
    await MeetingAudioPlayer.stop();
    final mic = recorder ??= AudioRecorder();
    if (!await mic.hasPermission()) throw const Failure('请在系统设置中允许麦克风，或从文件导入。');
    clipCustomer = selected;
    clipId = const Uuid().v4();
    clipMode = 'onsite';
    clipMarks = [];
    final opus = await mic.isEncoderSupported(AudioEncoder.opus);
    clip = File(
      '${(await draftDir()).path}/$clipCustomer.$clipId.onsite.${opus ? 'caf' : 'm4a'}',
    );
    await saveWorkspace();
    recordStates ??= mic.onStateChanged().listen((state) {
      if (!mounted || !recording || stopping) return;
      if (state == RecordState.pause) {
        watch.stop();
        setState(() {
          paused = true;
          message = '录音已暂停或被系统中断，恢复前请核对。';
        });
      } else if (state == RecordState.record) {
        watch.start();
        setState(() => paused = false);
      } else if (state == RecordState.stop) {
        watch.stop();
        ticker?.cancel();
        setState(() {
          recording = false;
          MeetingAudioPlayer.microphoneActive = false;
          paused = false;
          seconds = watch.elapsed.inSeconds;
          message = '录音已结束或中断，请核对已保存文件。';
        });
        unawaited(controlRecording(saveInterruptedRecording));
      }
    });
    MeetingAudioPlayer.microphoneActive = true;
    try {
      try {
        await mic.start(captureConfig(opus), path: clip!.path);
      } catch (_) {
        if (!opus) rethrow;
        await mic.cancel();
        if (await clip!.exists()) await clip!.delete();
        clip = File(
          '${(await draftDir()).path}/$clipCustomer.$clipId.onsite.m4a',
        );
        await saveWorkspace();
        await mic.start(captureConfig(false), path: clip!.path);
      }
    } catch (_) {
      MeetingAudioPlayer.microphoneActive = false;
      await mic.cancel();
      if (clip != null && await clip!.exists()) await clip!.delete();
      clip = null;
      clipCustomer = null;
      clipId = null;
      clipMarks = [];
      await saveWorkspace();
      rethrow;
    }
    recordAmplitudes ??= mic
        .onAmplitudeChanged(const Duration(milliseconds: 160))
        .listen((value) {
          if (mounted && recording && !paused) {
            setState(
              () => recordLevel = ((value.current + 60) / 60).clamp(0.0, 1.0),
            );
          }
        }, onError: (Object _) {});
    recording = true;
    paused = false;
    seconds = 0;
    watch
      ..reset()
      ..start();
    page = 'record';
    ticker = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!mounted || !recording) return;
      setState(() => seconds = watch.elapsed.inSeconds);
      if (seconds % 10 == 0) unawaited(controlRecording(saveWorkspace));
      if (!stopping &&
          await clip!.exists() &&
          await clip!.length() >= api!.maxBytes * .90) {
        await controlRecording(() async {
          await stopRecording();
          message = '录音接近上传上限，已结束并保留，请上传后继续下一段。';
        });
      }
    });
  }

  Future<void> reconcileRecorder() async {
    if (recording && recorder != null) {
      final live = await recorder!.isRecording();
      final isPaused = await recorder!.isPaused();
      if (mounted) {
        setState(() {
          paused = isPaused;
          if (!live && !isPaused) {
            recording = false;
            MeetingAudioPlayer.microphoneActive = false;
            watch.stop();
            ticker?.cancel();
            message = '录音已中断，请核对保存文件。';
          }
          seconds = watch.elapsed.inSeconds;
        });
        if (!live && !isPaused) await saveInterruptedRecording();
      }
    }
  }

  Future<void> saveInterruptedRecording() async {
    await recordAmplitudes?.cancel();
    recordAmplitudes = null;
    if (clip != null && await clip!.exists()) size = await clip!.length();
    await saveWorkspace();
  }

  // 录音结束/暂停不等待网络请求完成，保证任何页面都能及时控制麦克风。
  Future<void> controlRecording(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (_) {
      message = '录音控制或本机保存未完成，请核对录音状态与存储空间。';
      failed = true;
    } finally {
      if (mounted) setState(() {});
    }
  }

  Future<void> pauseRecording() async {
    if (paused) {
      await recorder!.resume();
      watch.start();
      paused = false;
    } else {
      await recorder!.pause();
      watch.stop();
      paused = true;
    }
  }

  Future<void> stopRecording() async {
    if (!recording || stopping) return;
    stopping = true;
    try {
      await recorder!.stop();
      recording = false;
      MeetingAudioPlayer.microphoneActive = false;
      paused = false;
      ticker?.cancel();
      watch.stop();
      await recordAmplitudes?.cancel();
      recordAmplitudes = null;
      if (clip!.path.endsWith('.caf')) await compactCaf(clip!);
      size = await clip!.length();
      seconds = watch.elapsed.inSeconds;
      await saveWorkspace();
    } finally {
      stopping = false;
      recording = false;
      MeetingAudioPlayer.microphoneActive = false;
      paused = false;
      ticker?.cancel();
      watch.stop();
    }
  }

  Future<void> importAudio() async {
    if (selected == null || !consent) throw const Failure('先确认客户及录音授权。');
    if (clip != null) throw const Failure('先处理已有录音草稿。');
    const group = XTypeGroup(
      label: '音频',
      extensions: ['wav', 'mp3', 'aac', 'm4a', 'webm', 'caf'],
      uniformTypeIdentifiers: ['public.audio'],
      mimeTypes: ['audio/*'],
    );
    final source = await openFile(acceptedTypeGroups: [group]);
    if (source == null) return;
    final length = await source.length();
    if (length == 0 || length > api!.maxBytes) {
      throw const Failure('文件为空或超过当前上传上限，请分段导入。');
    }
    clipCustomer = selected;
    clipId = const Uuid().v4();
    clipMode = 'import';
    clipMarks = [];
    final ext = source.name.split('.').last.toLowerCase();
    clip = File('${(await draftDir()).path}/$clipCustomer.$clipId.import.$ext');
    await source.saveTo(clip!.path);
    size = length;
    seconds = 0;
    await saveWorkspace();
    page = 'record';
  }

  Future<void> upload() async {
    if (clip == null || clipCustomer == null || recording) {
      throw const Failure('请先结束录音。');
    }
    if (!consent) throw const Failure('请确认录音授权。');
    final receipt = await api!.archive(
      clip!,
      clipCustomer!,
      clipId!,
      clipMode,
      marks: clipMarks,
    );
    final id = clipCustomer!;
    await MeetingAudioPlayer.stop();
    await clip!.delete();
    clipMarks = [];
    clip = null;
    clipCustomer = null;
    clipId = null;
    await saveWorkspace();
    selected = id;
    await loadCustomer();
    await openSession(receipt['id'] as String);
    await refresh();
    message = '录音已归档，以下显示实际分析状态。';
  }

  Future<void> discardClip() async {
    if (recording) return;
    if (await confirm('放弃未上传录音？', '确认后删除此手机录音文件，云端已归档内容不受影响。')) {
      await MeetingAudioPlayer.stop();
      if (clip != null && await clip!.exists()) await clip!.delete();
      clipMarks = [];
      clip = null;
      clipCustomer = null;
      clipId = null;
      await saveWorkspace();
      page = 'home';
    }
  }

  Future<void> openSession(String id) async {
    if (page != 'session') {
      sessionOrigin = page == 'client' ? 'client' : 'reports';
      sessionTab = 0;
    }
    sessionId = id;
    sessionData = await api!.session(id);
    selected = sessionData!['customer_id'].toString();
    currentCustomer = Map<String, dynamic>.from(
      await api!.get('v2/customers/$selected') as Map,
    );
    people[selected!] = currentCustomer['alias'].toString();
    await orbisLoadDocuments();
    page = 'session';
    sessionPoll?.cancel();
    if (![
      'ready',
      'insufficient',
      'analysis_failed',
      'awaiting_services',
    ].contains(sessionData!['status'])) {
      sessionPoll = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || page != 'session' || busy || sessionId != id) return;
        unawaited(
          run(() async {
            sessionData = await api!.session(id);
            if (sessionData!['status'] == 'ready' ||
                sessionData!['status'] == 'insufficient' ||
                sessionData!['status'] == 'analysis_failed' ||
                sessionData!['status'] == 'awaiting_services') {
              sessionPoll?.cancel();
            }
            await orbisLoadDocuments();
          }),
        );
      });
    }
  }

  Future<void> generate() async {
    if (!checked) throw const Failure('先核对对客内容。');
    proposalKey = proposalKey.isEmpty ? const Uuid().v4() : proposalKey;
    await api!.generate(
      selected!,
      sessionId!,
      salutation.text,
      summary.text,
      actions.text,
      proposalKey,
    );
    await loadCustomer();
    page = 'reports';
    message = '同版客户件与内部件已生成，请分别选择正确的交付对象。';
  }

  Future<void> reportFile(
    String id,
    bool internal, {
    bool preview = false,
  }) async {
    final bytes = await api!.pdf(id, internal);
    final f = File(
      '${(await getTemporaryDirectory()).path}/${internal ? '内部简报' : '客户建议书'}-$id.pdf',
    );
    await f.writeAsBytes(bytes, flush: true);
    if (preview) {
      await LocalState.preview(f);
    } else {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path)],
          subject: internal ? '顾问内部简报 · 仅限内部' : '客户建议书',
        ),
      );
    }
  }

  Future<void> listen() async {
    final bytes = await api!.audio(sessionId!);
    final f = File('${(await getTemporaryDirectory()).path}/会谈-$sessionId.m4a');
    await f.writeAsBytes(bytes, flush: true);
    await LocalState.preview(f);
  }

  String time(int n) =>
      '${(n ~/ 60).toString().padLeft(2, '0')}:${(n % 60).toString().padLeft(2, '0')}';
  String stamp(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    return d == null ? '' : d.toLocal().toString().substring(0, 16);
  }

  String status(dynamic s) =>
      {
        'ready': '已整理',
        'analysis_failed': '分析失败，可重试',
        'awaiting_services': '待配置 AI 服务',
        'processing': '处理中',
        'transcribing': '语音转写中',
        'organizing': '对话整理中',
        'analyzing': 'AI分析中',
        'insufficient': '信息不足',
      }[s] ??
      '待整理';
  Widget heading(String text, {String? subtitle}) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w600,
            color: navy,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle, style: const TextStyle(fontSize: 12, color: muted)),
        ],
      ],
    ),
  );
  Widget button(
    String text,
    IconData icon,
    VoidCallback? action, {
    bool secondary = false,
  }) => secondary
      ? OutlinedButton.icon(
          onPressed: action,
          icon: Icon(icon, size: 18),
          label: Text(text),
        )
      : FilledButton.icon(
          onPressed: action,
          icon: Icon(icon, size: 18),
          label: Text(text),
        );
  Widget pair(Widget left, Widget right) => Row(
    children: [
      Expanded(child: left),
      const SizedBox(width: 10),
      Expanded(child: right),
    ],
  );
  Widget empty(String title, String note) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 9),
        Text(
          note,
          style: const TextStyle(color: muted, fontSize: 12, height: 1.7),
        ),
      ],
    ),
  );
  Widget row(String title, String subtitle, VoidCallback action) => ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 5),
    title: Text(
      title,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
    subtitle: Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: muted, height: 1.7),
      ),
    ),
    trailing: const Icon(Icons.chevron_right, size: 19),
    onTap: busy ? null : action,
  );
  Widget list(List<Widget> children) => ListView(
    padding: const EdgeInsets.fromLTRB(21, 0, 21, 22),
    children: children,
  );
  Widget home() => list([
    heading('今日', subtitle: '$today · 我的工作'),
    pair(
      button('开始会谈', Icons.mic_none, busy ? null : () => begin('meeting')),
      button(
        '记录跟进',
        Icons.edit_outlined,
        busy ? null : () => begin('followup'),
        secondary: true,
      ),
    ),
    const SizedBox(height: 27),
    Row(
      children: [
        const Text('待处理', style: TextStyle(fontWeight: FontWeight.w600)),
        const Spacer(),
        Text(
          '来自客户管理 · ${todayTasks.length} 项',
          style: const TextStyle(fontSize: 10, color: muted),
        ),
      ],
    ),
    if (todayTasks.isEmpty)
      empty('今天暂无待处理事项', '在客户管理中安排具体事项与日期后，这里只显示今天尚未完成的安排。'),
    for (final t in todayTasks) ...[
      row(
        t['content'] as String,
        '${t['customer_name']} · 今天',
        () => setState(() {
          taskDetail = t;
          page = 'task';
        }),
      ),
      const Divider(height: 1),
    ],
    if (clip != null) ...[
      const SizedBox(height: 24),
      row(
        '有一段${recording ? '正在录制' : '待上传'}的会谈',
        '${people[clipCustomer] ?? '原客户'} · 点击继续处理',
        () => navigate('record'),
      ),
    ],
  ]);
  Widget customerList() => list([
    heading('客户', subtitle: '我的客户'),
    if (people.isEmpty) empty('还没有客户', '点击开始会谈或记录跟进，可极速建立客户档案。'),
    for (final c in people.entries) ...[
      row(c.value, '查看跟进、计划、会谈与方案', () => run(() => openCustomer(c.key))),
      const Divider(height: 1),
    ],
  ]);
  Widget customerPage() => list([
    heading(people[selected] ?? '客户档案'),
    pair(
      button(
        '记录跟进',
        Icons.edit_outlined,
        busy ? null : () => begin('followup'),
      ),
      button(
        '开始会谈',
        Icons.mic_none,
        busy ? null : () => begin('meeting'),
        secondary: true,
      ),
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: busy ? null : addTask,
        icon: const Icon(Icons.add, size: 16),
        label: const Text('安排待办'),
      ),
    ),
    Wrap(
      spacing: 4,
      children: [
        for (final f in ['全部', '跟进', '待办', '会谈', '方案'])
          TextButton(
            onPressed: () => setState(() => filter = f),
            child: Text(
              f,
              style: TextStyle(
                color: filter == f ? navy : muted,
                fontWeight: filter == f ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ),
      ],
    ),
    const Divider(height: 1),
    if (['全部', '跟进'].contains(filter)) ...[
      if (followups.isEmpty) empty('暂无跟进记录', '口述或填写后，确认提交才进入正式记录。'),
      for (final f in followups)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${f['channel']}跟进 · ${stamp(f['created_at'])} · ${f['author']}',
                style: const TextStyle(fontSize: 10, color: muted),
              ),
              const SizedBox(height: 9),
              Text(
                f['body'] as String,
                style: const TextStyle(fontSize: 13, height: 1.8),
              ),
              if (f['due_date'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: Text(
                    '下次处理 · ${f['due_date']}\n${f['next_action']}',
                    style: const TextStyle(
                      color: gold,
                      fontSize: 11,
                      height: 1.8,
                    ),
                  ),
                ),
              const Divider(height: 25),
            ],
          ),
        ),
    ],
    if (['全部', '待办'].contains(filter)) ...[
      for (final t in tasks)
        row(
          t['content'] as String,
          '${t['due_date']} · ${t['status'] == 'done' ? '已完成' : '待处理'}',
          () => setState(() {
            taskDetail = {...t, 'customer_name': people[selected]};
            page = 'task';
          }),
        ),
      if (tasks.isEmpty && filter == '待办')
        empty('尚未安排待办', '安排日期为今天的未完成事项才显示在今日。'),
    ],
    if (['全部', '会谈'].contains(filter)) ...[
      for (final s in sessions)
        row(
          '会谈 · ${status(s['status'])}',
          stamp(s['created_at']),
          () => run(() => openSession(s['id'] as String)),
        ),
      if (sessions.isEmpty && filter == '会谈') empty('暂无会谈', '选择此客户开始会谈或导入录音。'),
    ],
    if (['全部', '方案'].contains(filter))
      row('客户方案', '客户建议书与内部简报分别查看', () => navigate('reports')),
  ]);
  Widget taskPage() {
    final t = taskDetail!;
    return list([
      heading(
        t['content'] as String,
        subtitle: t['customer_name'] as String? ?? people[t['customer_id']],
      ),
      Text('处理日期　${t['due_date']}'),
      const SizedBox(height: 13),
      Text('状态　${t['status'] == 'done' ? '已完成' : '待处理'}'),
      const SizedBox(height: 28),
      const Text('来自客户管理', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      Text(
        t['source_body'] as String? ??
            (t['source_followup_id'] == null ? '在客户档案中手动安排' : '来自此客户的跟进安排'),
        style: const TextStyle(height: 1.8, fontSize: 13),
      ),
      const SizedBox(height: 25),
      button(
        '查看此客户',
        Icons.person_outline,
        busy ? null : () => run(() => openCustomer(t['customer_id'] as String)),
        secondary: true,
      ),
      const SizedBox(height: 12),
      if (t['status'] != 'done')
        button(
          '标记已完成',
          Icons.check,
          busy
              ? null
              : () => run(() async {
                  await api!.completeTask(t['id'] as String);
                  await refresh();
                  page = 'home';
                }),
        ),
      const SizedBox(height: 16),
      const Text(
        '查看、开始会谈或提交跟进不会自动完成此事项。',
        style: TextStyle(fontSize: 11, color: muted),
      ),
    ]);
  }

  Widget prep() => list([
    heading('开始会谈', subtitle: people[selected]),
    if (!meetingFromCustomer)
      TextButton(
        onPressed: busy ? null : () => begin('meeting'),
        child: const Text('更换客户'),
      ),
    const SizedBox(height: 20),
    const Text(
      '准备好后，开始记录。',
      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
    ),
    const SizedBox(height: 12),
    const Text(
      '录音中可收起此页，顶部保留状态。请先取得客户同意。',
      style: TextStyle(color: muted, height: 1.8),
    ),
    CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: consent,
      onChanged: busy ? null : (v) => setState(() => consent = v ?? false),
      title: const Text('已取得录音与存档同意', style: TextStyle(fontSize: 13)),
    ),
    button('开始录音', Icons.mic_none, busy ? null : () => run(startRecording)),
    const SizedBox(height: 12),
    button(
      '从文件导入录音',
      Icons.file_upload_outlined,
      busy ? null : () => run(importAudio),
      secondary: true,
    ),
  ]);
  Widget recorderPage() => list([
    heading(
      people[clipCustomer] ?? '会谈录音',
      subtitle: recording ? '会谈进行中' : '会谈详情 · 待上传',
    ),
    Text(
      recording ? (paused ? '已暂停或中断' : '会谈录音中') : '已结束 · 待上传',
      style: const TextStyle(color: gold),
    ),
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Text(
        time(seconds),
        style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w300),
      ),
    ),
    if (recording) ...[
      pair(
        button(
          paused ? '继续' : '暂停',
          paused ? Icons.play_arrow : Icons.pause,
          () => controlRecording(pauseRecording),
          secondary: true,
        ),
        button('结束录音', Icons.stop, () async {
          if (await confirm('结束本次录音？', '结束后核对并上传，才能进入云端客户档案。')) {
            await controlRecording(stopRecording);
          }
        }),
      ),
      TextButton(
        onPressed: () => navigate('home'),
        child: const Text('收起录音页，继续使用'),
      ),
      TextButton(
        onPressed: () => controlRecording(orbisCancelRecording),
        child: const Text(
          '取消本次会谈记录',
          style: TextStyle(color: Color(0xff9b5050)),
        ),
      ),
    ] else if (clip != null) ...[
      Text(
        '文件 ${(size / 1048576).toStringAsFixed(1)} MiB · 原客户归属固定',
        style: const TextStyle(color: muted, fontSize: 12),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: consent,
        onChanged: busy ? null : (v) => setState(() => consent = v ?? false),
        title: const Text('确认录音与存档授权'),
      ),
      button(
        '上传并整理会谈',
        Icons.cloud_upload_outlined,
        busy ? null : () => run(upload),
      ),
      TextButton(
        onPressed: busy ? null : () => run(discardClip),
        child: const Text('放弃本机未上传录音'),
      ),
    ],
    const SizedBox(height: 26),
    Text(
      '单次上传上限 ${(api!.maxBytes / 1048576).floor()} MiB；接近上限会结束当前录音并保留。\n回桌面/锁屏可继续录音；来电可能暂停，强制关闭 App 不保证继续。',
      style: const TextStyle(fontSize: 11, color: muted, height: 1.8),
    ),
  ]);
  Widget sessionPage() {
    final s = sessionData!, slots = s['slots_jsonb'] as Map? ?? {};
    final live = slots['__mode'] == 'live';
    return list([
      heading('会谈整理', subtitle: people[selected]),
      Text(status(s['status']), style: const TextStyle(color: gold)),
      const SizedBox(height: 13),
      Text(
        s['summary'] as String? ?? '暂无摘要',
        style: const TextStyle(height: 1.8),
      ),
      const SizedBox(height: 15),
      button(
        '回听原音',
        Icons.play_arrow,
        busy ? null : () => run(listen),
        secondary: true,
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('逐字稿与知识出处'),
        children: [
          for (final t in s['transcript_jsonb'] as List? ?? [])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${t['speaker']}：${t['text']}',
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                time(((t['start_ms'] as num? ?? 0) / 1000).floor()),
              ),
            ),
          for (final m in s['matches'] as List? ?? [])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${m['title']} · V${m['revision']}'),
              subtitle: Text(m['body'] as String? ?? ''),
            ),
        ],
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('顾问内部资料'),
        children: [
          for (final e in slots.entries.where(
            (e) => !e.key.toString().startsWith('__'),
          ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${e.key}：${e.value}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          if (slots['__advisor_notes'] != null)
            Text(
              slots['__advisor_notes'].toString(),
              style: const TextStyle(height: 1.8),
            ),
        ],
      ),
      TextButton(
        onPressed: busy
            ? null
            : () => run(() async {
                await api!.analyze(sessionId!);
                await openSession(sessionId!);
              }),
        child: const Text('重新分析此会谈'),
      ),
      if (s['status'] == 'ready') ...[
        const Divider(height: 35),
        const Text(
          '核对客户可见内容',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: salutation,
          maxLength: 24,
          decoration: const InputDecoration(labelText: '客户称呼'),
        ),
        if (live) ...[
          const SizedBox(height: 12),
          TextField(
            controller: summary,
            minLines: 3,
            maxLines: 8,
            maxLength: 3000,
            decoration: const InputDecoration(labelText: '对客回顾'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: actions,
            minLines: 4,
            maxLines: 12,
            maxLength: 5000,
            decoration: const InputDecoration(labelText: '对客建议与下一步'),
          ),
        ],
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: checked,
          onChanged: busy ? null : (v) => setState(() => checked = v ?? false),
          title: const Text('已核对客户称呼与对客内容', style: TextStyle(fontSize: 13)),
        ),
        button(
          '确认并生成双版本 PDF',
          Icons.description_outlined,
          busy || !checked ? null : () => run(generate),
        ),
      ],
    ]);
  }

  Widget reportsPage() => list([
    heading('方案', subtitle: selected == null ? '先从客户档案选择客户' : people[selected]),
    if (selected == null)
      button(
        '前往客户管理',
        Icons.people_outline,
        () => navigate('customers'),
        secondary: true,
      ),
    if (selected != null && reports.isEmpty) empty('此客户暂无方案', '从会谈详情核对内容后生成。'),
    for (final p in reports) ...[
      const SizedBox(height: 12),
      Text(
        '${people[selected]} · V${p['version']}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 12),
      button(
        '预览客户建议书',
        Icons.description_outlined,
        busy
            ? null
            : () => run(
                () => reportFile(p['id'] as String, false, preview: true),
              ),
        secondary: true,
      ),
      const SizedBox(height: 8),
      button(
        '分享或保存客户 PDF',
        Icons.ios_share,
        busy ? null : () => run(() => reportFile(p['id'] as String, false)),
      ),
      if (['cy-capital-v1', 'cy-capital-v2'].contains(p['theme'])) ...[
        const SizedBox(height: 8),
        button(
          '顾问内部简报 · 仅限内部',
          Icons.lock_outline,
          busy
              ? null
              : () async {
                  if (await confirm(
                    '内部文件，仅限团队接收',
                    '请核对收件对象，顾问点评与内部画像不可转发客户。',
                  )) {
                    await run(() => reportFile(p['id'] as String, true));
                  }
                },
          secondary: true,
        ),
      ],
      const Divider(height: 32),
    ],
  ]);
  Widget mine() => list([
    heading(api!.advisorName, subtitle: '${account.text.trim()} · 员工工作空间'),
    row(
      '本机草稿',
      '会谈录音和各客户未提交跟进分别保留',
      () => navigate(clip == null ? 'customers' : 'record'),
    ),
    row(
      '服务与版本',
      'App 1.2.0 (4) · 直接连接云端',
      () => showAboutDialog(
        context: context,
        applicationName: 'Orbis',
        applicationVersion: '1.2.0 (4)',
        children: [Text('服务：${api!.server}\n录音已获同意后开始；强退无法保证连续录制。')],
      ),
    ),
    const SizedBox(height: 20),
    button(
      '退出登录',
      Icons.logout,
      busy
          ? null
          : () async {
              if (recording) {
                navigate('record');
                return;
              }
              if (await confirm(
                '退出这个账号？',
                '将撤销本账号各端登录态。本机未上传草稿保留，重新登录原账号后继续。',
              )) {
                await run(() async {
                  await api!.logout();
                  await LocalState.clearSession(host.text, account.text.trim());
                  api = null;
                  people = {};
                  workspace = {'drafts': <String, dynamic>{}};
                  clip = null;
                  clipCustomer = null;
                  selected = null;
                  page = 'home';
                });
              }
            },
      secondary: true,
    ),
  ]);
  Widget login() => AutofillGroup(
    child: list([
      const SizedBox(height: 25),
      const Text(
        'SPS',
        style: TextStyle(fontFamily: 'Georgia', fontSize: 30, letterSpacing: 3),
      ),
      const SizedBox(height: 30),
      heading('欢迎回来', subtitle: '首次登录后保持会话，日常打开直接使用。'),
      TextField(
        controller: account,
        autofillHints: const [AutofillHints.username],
        textInputAction: TextInputAction.next,
        autocorrect: false,
        decoration: const InputDecoration(labelText: '员工账号'),
      ),
      const SizedBox(height: 15),
      TextField(
        controller: password,
        autofillHints: const [AutofillHints.password],
        obscureText: true,
        autocorrect: false,
        onSubmitted: (_) => run(signIn),
        decoration: const InputDecoration(labelText: '密码'),
      ),
      if (showServer) ...[
        const SizedBox(height: 15),
        TextField(
          controller: host,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(labelText: '企业服务器地址'),
        ),
      ] else
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => showServer = true),
            child: const Text('修改服务地址'),
          ),
        ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: busy ? null : () => run(signIn),
        child: const Text('登录并进入工作台'),
      ),
    ]),
  );
  @override
  Widget build(BuildContext context) {
    if (restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final connected = api != null;
    final content = connected
        ? switch (page) {
            'home' => prototypeHome(),
            'customers' => prototypeCustomers(),
            'client' => prototypeCustomer(),
            'task' => orbisTask(),
            'prep' => prototypePrepare(),
            'record' => prototypeRecording(),
            'session' => prototypeSession(),
            'reports' => prototypeMeetings(),
            'legacy-reports' => reportsPage(),
            'me' => prototypeAccount(),
            _ => prototypeHome(),
          }
        : login();
    final tab = page == 'home'
        ? 0
        : page == 'reports'
        ? 1
        : 2;
    return PopScope(
      canPop: !connected || ['home', 'customers', 'reports'].contains(page),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) orbisBack();
      },
      child: Scaffold(
        appBar: connected && !['customers', 'reports'].contains(page)
            ? AppBar(
                toolbarHeight: 64,
                titleSpacing: 21,
                centerTitle: page != 'home',
                title: page == 'home'
                    ? const Text(
                        'Orbis',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontFamily: '.SF Pro Text',
                          color: navy,
                        ),
                      )
                    : Text(
                        {
                              'customers': '客户',
                              'reports': '会谈',
                              'client': '客户详情',
                              'session': '会谈详情',
                              'record': recording ? '会谈进行中' : '会谈详情',
                              'prep': '准备开始',
                              'task': '待办详情',
                              'me': '员工账号',
                              'legacy-reports': '历史文档',
                            }[page] ??
                            '',
                      ),
                leadingWidth: 65,
                leading: ['home', 'customers', 'reports'].contains(page)
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(left: 21),
                        child: Center(
                          child: pCircle(
                            CupertinoIcons.chevron_left,
                            orbisBack,
                            '返回',
                          ),
                        ),
                      ),
                actions: [
                  if (page == 'home')
                    Padding(
                      padding: const EdgeInsets.only(right: 21),
                      child: pCircle(
                        CupertinoIcons.person,
                        busy ? null : () => run(orbisOpenMe),
                        '员工账号',
                      ),
                    ),
                  if (page == 'client')
                    Padding(
                      padding: const EdgeInsets.only(right: 21),
                      child: pCircle(
                        customerPinned
                            ? Icons.vertical_align_top_rounded
                            : Icons.vertical_align_top_rounded,
                        busy
                            ? null
                            : () => run(
                                () => orbisPin(selected!, !customerPinned),
                              ),
                        customerPinned ? '取消置顶' : '置顶客户',
                      ),
                    ),
                ],
              )
            : null,
        body: SafeArea(
          bottom: !['home', 'customers', 'reports'].contains(page),
          child: Column(
            children: [
              if (connected && recording && page != 'record')
                Material(
                  color: raised,
                  child: InkWell(
                    onTap: () => navigate('record'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.circle, color: gold, size: 7),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${paused ? '已暂停录音' : '正在录音'} · ${people[clipCustomer] ?? '原客户'}',
                              style: const TextStyle(color: gold, fontSize: 11),
                            ),
                          ),
                          Text(
                            time(seconds),
                            style: const TextStyle(color: gold, fontSize: 12),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: gold,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (busy) const LinearProgressIndicator(minHeight: 2),
              if (message.isNotEmpty)
                TimedNotice(
                  message,
                  key: ValueKey(message),
                  error: failed,
                  onClosed: () {
                    if (mounted) setState(() => message = '');
                  },
                ),
              Expanded(child: content),
            ],
          ),
        ),
        bottomNavigationBar:
            connected && ['customers', 'home', 'reports'].contains(page)
            ? prototypeNavigation(tab)
            : connected && page == 'client'
            ? Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: rule)),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: prototypeCustomerActions(),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}
