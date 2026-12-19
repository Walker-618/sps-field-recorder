import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'timed_notice.dart';
import 'local_state.dart';

const _blue = Color(0xff4968ba),
    _ink = Color(0xff24344b),
    _paper = Color(0xfff3f6fa);

/// 编辑器只改当前草稿；服务端验证全部9/7页并保存独立不可变版本。
class ReportEditor extends StatefulWidget {
  final FieldApi api;
  final String sessionId, audience;
  final bool regenerate;
  const ReportEditor({
    super.key,
    required this.api,
    required this.sessionId,
    this.audience = 'client',
    this.regenerate = false,
  });
  @override
  State<ReportEditor> createState() => _ReportEditorState();
}

class _ReportEditorState extends State<ReportEditor> {
  Map<String, dynamic>? draft;
  List<Map<String, dynamic>> styles = [];
  int index = 0;
  Timer? autosave;
  String persisted = '';
  Future<void> draftWrites = Future.value();
  Future<File> draftFile() => LocalState.file(
    'report-${Uri.encodeComponent('${widget.api.server.origin}|${widget.api.userId}|${widget.sessionId}|${widget.audience}')}.json',
  );
  Future<void> persistDraft() async {
    if (!dirty || draft == null) return;
    final content = jsonEncode(draft);
    if (content == persisted) return;
    persisted = content;
    draftWrites = draftWrites.catchError((_) {}).then((_) async {
      await (await draftFile()).writeAsString(content, flush: true);
    });
    try {
      await draftWrites;
    } catch (_) {
      persisted = '';
      rethrow;
    }
  }

  bool busy = false, dirty = false, preview = false;
  String error = '', key = '';
  final Map<String, TextEditingController> controllers = {};
  Map get current => (draft!['pages'] as List)[index] as Map;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    autosave?.cancel();
    unawaited(persistDraft().catchError((_) {}));
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() => busy = true);
    try {
      styles = await widget.api.rows('v2/report-styles');
      draft = Map<String, dynamic>.from(
        await widget.api.post(
          'v2/sessions/${widget.sessionId}/document-draft',
          {
            'audience': widget.audience,
            'regenerate': widget.regenerate,
            'style': 'harbour',
          },
        ) as Map,
      );
      dirty = widget.regenerate;
      final local = await draftFile();
      if (await local.exists() && mounted) {
        final restore = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('发现本机编辑草稿'),
            content: const Text('可恢复上次尚未提交的完整逐页内容。云端版本有变化时，保存会提示核对。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('使用云端内容'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('恢复草稿'),
              ),
            ],
          ),
        );
        if (restore == true) {
          draft = Map<String, dynamic>.from(
            jsonDecode(await local.readAsString()) as Map,
          );
          dirty = true;
        } else {
          await local.delete();
        }
      }
      autosave = Timer.periodic(const Duration(seconds: 2), (_) {
        unawaited(persistDraft().catchError((_) {}));
      });
    } on Failure catch (e) {
      error = e.message;
    } catch (_) {
      error = '文档载入未完成，请返回后重试。';
    }
    if (mounted) setState(() => busy = false);
  }

  Widget edit(
    String id,
    String label,
    dynamic value,
    void Function(String) update, {
    int lines = 3,
  }) {
    final c = controllers.putIfAbsent(
      id,
      () => TextEditingController(text: value?.toString() ?? ''),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TextField(
        controller: c,
        minLines: lines,
        maxLines: lines + 7,
        onChanged: (v) {
          update(v);
          dirty = true;
          key = '';
        },
        decoration: InputDecoration(labelText: label, alignLabelWithHint: true),
        style: const TextStyle(fontSize: 15, height: 1.8),
      ),
    );
  }

  Future<bool> leave() async {
    if (!dirty) return true;
    final discard =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('放弃未保存的编辑？'),
            content: const Text('已保存版本和原有链接保留。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('继续编辑'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('放弃编辑'),
              ),
            ],
          ),
        ) ??
        false;
    if (discard) {
      dirty = false;
      autosave?.cancel();
      await draftWrites.catchError((_) {});
      final local = await draftFile();
      if (await local.exists()) await local.delete();
    }
    return discard;
  }

  Future<void> chooseStyle() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '选择版式风格',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                const Text(
                  '调整图片、配色和排版，保留当前全部文字。',
                  style: TextStyle(color: Colors.blueGrey),
                ),
                for (final style in styles)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: InkWell(
                      onTap: () => Navigator.pop(c, style['id'].toString()),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: draft!['style'] == style['id']
                                ? _blue
                                : const Color(0xffdce4ef),
                          ),
                        ),
                        child: Row(
                          children: [
                            // 四套正式品牌主题配色预览卡：维港典藏 / 邦拓国际 / 宸曜资本 / 私人银行
                            Container(
                              width: 74,
                              height: 105,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: style['id'] == 'harbour'
                                    ? const Color(0xfffdfcf9)
                                    : style['id'] == 'cycapital' ||
                                          style['id'] == 'warm'
                                    ? const Color(0xfffcfbf7)
                                    : style['id'] == 'bontop' ||
                                          style['id'] == 'action'
                                    ? const Color(0xfffaf9f6)
                                    : const Color(0xfffbfcfc),
                                borderRadius: BorderRadius.circular(
                                  style['id'] == 'cycapital' ||
                                          style['id'] == 'warm'
                                      ? 10
                                      : 6,
                                ),
                                border: Border.all(
                                  color: style['id'] == 'harbour'
                                      ? const Color(0xffc29b53)
                                      : style['id'] == 'bontop' ||
                                            style['id'] == 'action'
                                      ? const Color(0xffe6cfc6)
                                      : style['id'] == 'cycapital' ||
                                            style['id'] == 'warm'
                                      ? const Color(0xffe4dcc7)
                                      : const Color(0xffc9d6da),
                                ),
                              ),
                              child: style['id'] == 'harbour'
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          height: 1.2,
                                          color: const Color(0xffc29b53),
                                        ),
                                        const SizedBox(height: 8),
                                        Container(
                                          height: 6,
                                          width: 38,
                                          color: const Color(0xff1c2430),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          height: 3,
                                          width: 24,
                                          color: const Color(0xff966d2a),
                                        ),
                                        const SizedBox(height: 9),
                                        Container(
                                          height: 32,
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(5),
                                          color: const Color(0xff1c2430),
                                          alignment: Alignment.bottomLeft,
                                          child: Container(
                                            width: 28,
                                            height: 2.5,
                                            color: const Color(0xffe2c892),
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Container(
                                                height: 14,
                                                decoration: const BoxDecoration(
                                                  color: Color(0xfff3efe6),
                                                  border: Border(
                                                    top: BorderSide(
                                                      color: Color(0xffc29b53),
                                                      width: 1.5,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Container(
                                                height: 14,
                                                color: const Color(0xff1c2430),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 36,
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: style['id'] == 'bontop' ||
                                                    style['id'] == 'action'
                                                ? const Color(0xff242420)
                                                : style['id'] == 'cycapital' ||
                                                      style['id'] == 'warm'
                                                ? const Color(0xfff3eee1)
                                                : const Color(0xff173e52),
                                            borderRadius: BorderRadius.circular(
                                              style['id'] == 'cycapital' ||
                                                      style['id'] == 'warm'
                                                  ? 7
                                                  : 3,
                                            ),
                                          ),
                                          alignment: Alignment.bottomLeft,
                                          child: Container(
                                            width: 24,
                                            height: 3,
                                            color: style['id'] == 'bontop' ||
                                                    style['id'] == 'action'
                                                ? const Color(0xffcf4c32)
                                                : style['id'] == 'cycapital' ||
                                                      style['id'] == 'warm'
                                                ? const Color(0xffad873e)
                                                : const Color(0xffd9c293),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Container(
                                          height: 5,
                                          width: 44,
                                          color: style['id'] == 'bontop' ||
                                                  style['id'] == 'action'
                                              ? const Color(0xffcf4c32)
                                              : style['id'] == 'cycapital' ||
                                                    style['id'] == 'warm'
                                              ? const Color(0xffad873e)
                                              : const Color(0xff173e52),
                                        ),
                                        const SizedBox(height: 7),
                                        Container(
                                          height: 4,
                                          color: const Color(0xffd9dfe6),
                                        ),
                                        const SizedBox(height: 5),
                                        Container(
                                          height: 4,
                                          width: 38,
                                          color: const Color(0xffd9dfe6),
                                        ),
                                      ],
                                    ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    style['name'].toString(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    style['description'].toString(),
                                    style: const TextStyle(
                                      color: Colors.blueGrey,
                                      height: 1.7,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (draft!['style'] == style['id'])
                              const Icon(Icons.check_circle, color: _blue),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        draft!['style'] = selected;
        dirty = true;
        key = '';
      });
    }
  }

  Future<void> chooseAsset(Map block) async {
    setState(() {
      busy = true;
      error = '';
    });
    List<Map<String, dynamic>> items;
    try {
      items = await widget.api.rows('v2/assets', {'audience': widget.audience});
    } on Failure catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message;
        });
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = '素材载入失败';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => busy = false);
    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * .7,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  '选择后台素材',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('尚无可引用素材，请管理员在后台添加。'))
                    : ListView(
                        children: [
                          for (final a in items.where(
                            (a) =>
                                block['type'] != 'image' ||
                                a['media_type'] == 'image',
                          ))
                            ListTile(
                              leading: Icon(
                                a['media_type'] == 'video'
                                    ? Icons.play_circle_outline
                                    : a['media_type'] == 'image'
                                    ? Icons.image_outlined
                                    : Icons.link,
                              ),
                              title: Text(a['title'].toString()),
                              subtitle: Text(
                                '${a['sensitivity'] == 'public' ? '可用于客户件' : '仅内部'} · V${a['revision']}',
                              ),
                              onTap: () => Navigator.pop(c, a),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        final refs = block.putIfAbsent('refs', () => []) as List;
        if (block['type'] == 'image') refs.clear();
        if (!refs.any((r) => r['asset_id'] == chosen['id'])) {
          refs.add({
            'asset_id': chosen['id'],
            'revision': chosen['revision'],
            'caption': chosen['title'],
            'note': '',
          });
        }
        dirty = true;
        key = '';
      });
    }
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      key = key.isEmpty ? const Uuid().v4() : key;
      final saved = Map<String, dynamic>.from(
        await widget.api.post('v2/sessions/${widget.sessionId}/documents', {
          'audience': widget.audience,
          'style': draft!['style'],
          'base_version': draft!['base_version'],
          'source_revision': draft!['source_revision'],
          'pages': draft!['pages'],
        }, key) as Map,
      );
      dirty = false;
      autosave?.cancel();
      await draftWrites.catchError((_) {});
      final local = await draftFile();
      if (await local.exists()) await local.delete();
      if (mounted) Navigator.pop(context, saved);
    } on Failure catch (e) {
      error = e.message;
    } catch (_) {
      error = '保存未完成，当前编辑保留，请重试。';
    }
    if (mounted) setState(() => busy = false);
  }

  Widget blockEditor(Map block) {
    final id = '${current['id']}-${block['id']}';
    final refs = block['refs'] as List? ?? [];
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          edit(
            '$id-heading',
            '段落标题',
            block['heading'],
            (v) => block['heading'] = v,
            lines: 1,
          ),
          if (block['type'] == 'text')
            edit(
              '$id-text',
              '正文',
              block['text'],
              (v) => block['text'] = v,
              lines: 4,
            ),
          if (block['type'] == 'table') ...[
            const Padding(
              padding: EdgeInsets.only(top: 18),
              child: Text(
                '表格列名',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
            ),
            for (var col = 0; col < (block['columns'] as List).length; col++)
              edit(
                '$id-col-$col',
                '第${col + 1}列',
                block['columns'][col],
                (v) => block['columns'][col] = v,
                lines: 1,
              ),
            for (var row = 0; row < (block['rows'] as List).length; row++) ...[
              const Divider(height: 30),
              Text(
                '第${row + 1}行',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              for (var col = 0; col < (block['columns'] as List).length; col++)
                edit(
                  '$id-row-$row-$col',
                  block['columns'][col].toString(),
                  block['rows'][row][col],
                  (v) => block['rows'][row][col] = v,
                  lines: 2,
                ),
            ],
          ],
          for (var ref = 0; ref < refs.length; ref++) ...[
            const Divider(height: 30),
            Text(
              '引用 ${ref + 1} · V${refs[ref]['revision']}',
              style: const TextStyle(color: _blue),
            ),
            edit(
              '$id-ref-${refs[ref]['asset_id']}-caption',
              '显示文字 / 视频标题',
              refs[ref]['caption'],
              (v) => refs[ref]['caption'] = v,
              lines: 1,
            ),
            edit(
              '$id-ref-${refs[ref]['asset_id']}-note',
              '佐证说明 / 适用边界',
              refs[ref]['note'],
              (v) => refs[ref]['note'] = v,
              lines: 2,
            ),
            TextButton(
              onPressed: () => setState(() {
                refs.removeAt(ref);
                dirty = true;
                key = '';
              }),
              child: const Text('移除此处引用'),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : () => chooseAsset(block),
            icon: const Icon(Icons.add_link),
            label: Text(block['type'] == 'image' ? '选择图片' : '添加佐证 / 视频 / 图片'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty,
    onPopInvokedWithResult: (didPop, result) async {
      if (!didPop && !busy && await leave() && context.mounted) {
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        title: Text(widget.audience == 'client' ? '编辑客户建议书' : '编辑顾问复盘'),
        leading: IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: busy
              ? null
              : () async {
                  if (await leave() && context.mounted) Navigator.pop(context);
                },
        ),
        actions: [
          if (draft != null)
            TextButton(
              onPressed: busy ? null : chooseStyle,
              child: const Text('版式'),
            ),
        ],
      ),
      body: draft == null
          ? Center(
              child: busy
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: TimedNotice(
                        error,
                        key: ValueKey(error),
                        error: true,
                      ),
                    ),
            )
          : SafeArea(
              child: Column(
                children: [
                  if (busy) const LinearProgressIndicator(),
                  if (error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TimedNotice(
                        error,
                        key: ValueKey(error),
                        error: true,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      children: [
                        Text(
                          '${index + 1} / ${(draft!['pages'] as List).length} 页',
                          style: const TextStyle(
                            color: _blue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => setState(() => preview = !preview),
                          child: Text(preview ? '继续编辑' : '阅读预览'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: DropdownButtonFormField<int>(
                      initialValue: index,
                      key: ValueKey(index),
                      isExpanded: true,
                      items: [
                        for (
                          var n = 0;
                          n < (draft!['pages'] as List).length;
                          n++
                        )
                          DropdownMenuItem(
                            value: n,
                            child: Text(
                              '第${n + 1}页 · ${draft!['pages'][n]['title']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (v) => setState(() => index = v ?? index),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      children: preview
                          ? [
                              ReportPageView(
                                page: current,
                                style: draft!['style'].toString(),
                              ),
                            ]
                          : [
                              edit(
                                '${current['id']}-title',
                                '本页标题',
                                current['title'],
                                (v) => current['title'] = v,
                                lines: 1,
                              ),
                              edit(
                                '${current['id']}-kicker',
                                '本页引题',
                                current['kicker'],
                                (v) => current['kicker'] = v,
                                lines: 1,
                              ),
                              for (final block in current['blocks'] as List)
                                blockEditor(block as Map),
                              edit(
                                '${current['id']}-footer',
                                '本页页脚 / 说明',
                                current['footer'],
                                (v) => current['footer'] = v,
                                lines: 2,
                              ),
                            ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: index == 0 || busy
                                    ? null
                                    : () => setState(() => index--),
                                child: const Text('上一页'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    index + 1 ==
                                            (draft!['pages'] as List).length ||
                                        busy
                                    ? null
                                    : () => setState(() => index++),
                                child: const Text('下一页'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: busy ? null : save,
                            child: const Text('保存全部页面为新版本'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    ),
  );
}

class ReportPageView extends StatelessWidget {
  final Map page;
  final String style;
  const ReportPageView({super.key, required this.page, required this.style});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 20),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: style == 'warm' ? const Color(0xfffffdf8) : Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          page['kicker'].toString(),
          style: const TextStyle(
            fontSize: 10,
            letterSpacing: 1.5,
            color: Colors.blueGrey,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          page['title'].toString(),
          style: const TextStyle(
            fontSize: 26,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
        ),
        for (final b in page['blocks'] as List) ...[
          const SizedBox(height: 24),
          Text(
            b['heading'].toString(),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: _blue,
            ),
          ),
          const SizedBox(height: 10),
          if (b['type'] == 'text')
            Text(
              b['text'].toString(),
              style: const TextStyle(fontSize: 15, height: 1.9),
            ),
          if (b['type'] == 'table')
            for (final row in b['rows'] as List)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < (row as List).length; i++)
                      Text(
                        '${b['columns'][i]}：${row[i]}',
                        style: const TextStyle(fontSize: 14, height: 1.9),
                      ),
                    const Divider(),
                  ],
                ),
              ),
          if (b['type'] == 'image' && (b['refs'] as List).isEmpty)
            Container(
              height: 130,
              color: const Color(0xffe3eaf4),
              alignment: Alignment.center,
              child: const Text('图片位置'),
            ),
          for (final ref in b['refs'] as List)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(14),
              color: const Color(0xfff1f5fb),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ref['caption'].toString(),
                    style: const TextStyle(color: _blue),
                  ),
                  if (ref['note'].toString().isNotEmpty)
                    Text(
                      ref['note'].toString(),
                      style: const TextStyle(fontSize: 12, height: 1.8),
                    ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 30),
        Text(
          page['footer'].toString(),
          style: const TextStyle(
            color: Colors.blueGrey,
            fontSize: 11,
            height: 1.8,
          ),
        ),
      ],
    ),
  );
}

Future<void> previewSavedReport(
  FieldApi api,
  Map report, {
  bool pdf = true,
}) async {
  const native = MethodChannel('sps/native');
  if (!pdf) {
    try {
      final bytes = await api.file('v2/reports/${report['id']}/h5');
      final html = utf8.decode(bytes);
      final title = report['audience'] == 'advisor' ? '销售顾问复盘 · H5' : '客户建议书 · H5';
      final shown = await native.invokeMethod<bool>('previewHTML', {
        'html': html,
        'title': title,
        'baseUrl': api.server.origin,
      });
      if (shown == true) return;
    } catch (_) {
      // 非 iOS 或预览器不可用时安全回退浏览器打开
    }
    await native.invokeMethod('openURL', report['h5_url']);
    return;
  }
  final bytes = await api.file('v2/reports/${report['id']}/pdf');
  final file = File(
    '${(await getTemporaryDirectory()).path}/Orbis-${report['id']}.pdf',
  );
  await file.writeAsBytes(bytes, flush: true);
  await LocalState.preview(file);
}

Future<void> openInAppShareUrl(String url) async {
  const native = MethodChannel('sps/native');
  try {
    final opened = await native.invokeMethod<bool>('openInAppURL', url);
    if (opened == true) return;
  } catch (_) {
    // 非 iOS 回退系统浏览器
  }
  await native.invokeMethod('openURL', url);
}

Future<void> copyReportLink(Map report) => Clipboard.setData(
  ClipboardData(text: (report['share_url'] ?? report['h5_url']).toString()),
);

String encodeDraft(Map draft) => jsonEncode(draft);
