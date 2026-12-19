part of 'main.dart';

extension _PrototypeAccount on _FieldShellState {
  Future<void> pLogout() async {
    if (recording) {
      navigate('record');
      return;
    }
    if (!await confirm('退出员工账号？', '本机未上传资料保留，原账号登录后继续。')) return;
    await run(() async {
      await saveWorkspace();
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

  Widget prototypeAccount() => list([
    const SizedBox(height: 10),
    Row(
      children: [
        pAvatar('我', large: true),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              pTitle(myInfo['name']?.toString() ?? api!.advisorName),
              pText('${myInfo['login'] ?? ''} · 员工账号', size: 12, color: muted),
            ],
          ),
        ),
      ],
    ),
    const SizedBox(height: 22),
    pBox([
      pAccountRow('员工账号', myInfo['login']?.toString() ?? ''),
      pAccountRow(
        '账号类型',
        {'admin': '管理员', 'manager': '主管', 'advisor': '普通员工'}[myInfo['role']] ??
            '员工',
      ),
      TextButton(
        onPressed: busy ? null : orbisPassword,
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: EdgeInsets.zero,
        ),
        child: const Row(
          children: [
            Text('修改账号密码', style: TextStyle(fontSize: 12, color: navy)),
            SizedBox(width: 12),
            Icon(CupertinoIcons.chevron_right, size: 18, color: navy),
          ],
        ),
      ),
      const Divider(color: rule, height: 1),
    ]),
    const SizedBox(height: 22),
    Row(
      children: [
        for (final item in [('客户数量', 'customers'), ('会谈次数', 'meetings')])
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: item.$2 == 'customers' ? 7 : 0,
                left: item.$2 == 'meetings' ? 7 : 0,
              ),
              child: pBox([
                pText(item.$1, size: 12, color: muted),
                const SizedBox(height: 12),
                pText(
                  '${myStats[item.$2] ?? '—'}',
                  size: 32,
                  color: gold,
                  weight: FontWeight.w700,
                ),
              ]),
            ),
          ),
      ],
    ),
    const SizedBox(height: 22),
    pBox([
      Row(
        children: [
          pText('服务器存储占用', weight: FontWeight.w600),
          const Spacer(),
          pText(
            myStats['total_bytes'] == null
                ? '—'
                : bytesLabel(myStats['total_bytes'] as num),
            size: 13,
          ),
        ],
      ),
      const SizedBox(height: 7),
      pText('该账号归属文件，业务记录按数据量估算', size: 11, color: muted),
      pAccountRow(
        '录音文件',
        myStats['audio_bytes'] == null
            ? '—'
            : bytesLabel(myStats['audio_bytes'] as num),
      ),
      pAccountRow(
        '建议书 / 复盘 PDF',
        myStats['document_bytes'] == null
            ? '—'
            : bytesLabel(myStats['document_bytes'] as num),
      ),
      pAccountRow(
        '客户附件',
        myStats['attachment_bytes'] == null
            ? '—'
            : bytesLabel(myStats['attachment_bytes'] as num),
      ),
      pAccountRow(
        '账号业务记录（约）',
        myStats['record_bytes'] == null
            ? '—'
            : bytesLabel(myStats['record_bytes'] as num),
      ),
      if (myStats['storage_complete'] == false)
        pText('部分历史文件暂未汇总，请稍后刷新。', size: 11, color: muted),
    ]),
    const SizedBox(height: 22),
    TextButton(
      onPressed: () {
        if (clip != null) {
          navigate('record');
        } else {
          change(() => message = '本机暂无待上传录音。客户跟进和文档编辑草稿会按账号保留。');
        }
      },
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(vertical: 18),
      ),
      child: const Row(
        children: [
          Text('本机草稿与上传队列', style: TextStyle(fontSize: 13, color: navy)),
          SizedBox(width: 12),
          Icon(CupertinoIcons.chevron_right, size: 18, color: navy),
        ],
      ),
    ),
    const Divider(height: 1, color: rule),
    const SizedBox(height: 22),
    SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: busy ? null : pLogout,
        style: OutlinedButton.styleFrom(
          foregroundColor: navy,
          side: const BorderSide(color: rule),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: const Text('退出登录'),
      ),
    ),
    const SizedBox(height: 10),
    pText('密码仅可修改，不在页面显示现有密码。', size: 11, color: muted),
    const SizedBox(height: 14),
    Center(
      child: FutureBuilder<String>(
        future: LocalState.applicationVersion,
        builder: (context, snapshot) =>
            pText(snapshot.data ?? 'Orbis', size: 10, color: muted),
      ),
    ),
  ]);
  Widget pAccountRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        pText(label, size: 12, color: muted),
        const Spacer(),
        pText(value, size: 12),
      ],
    ),
  );
}
