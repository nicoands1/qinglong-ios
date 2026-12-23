import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/widgets.dart';
import 'cron_log_page.dart';

class CronPage extends StatefulWidget {
  const CronPage({super.key});
  @override
  State<CronPage> createState() => _CronPageState();
}

class _CronPageState extends State<CronPage> {
  final _searchCtrl = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _selected = {};
  List<Map<String, dynamic>> _all = [];
  bool _editing = false;
  int _filter = 0; // 0 全部 / 1 运行中 / 2 未使用 / 3 已禁用

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await store.api.paged('/api/crons', search: _searchCtrl.text.trim(), size: 200);
    final list = r['list'] as List;
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _editing = false;
      _future = _load();
    });
  }

  String _idOf(Map<String, dynamic> c) => (c['id'] ?? c['_id'] ?? '').toString();

  bool _enabled(Map<String, dynamic> c) {
    final v = c['isDisabled'] ?? 0;
    if (v is bool) return !v;
    return '$v' != '1';
  }

  bool _running(Map<String, dynamic> c) {
    final v = c['isRunning'] ?? c['running'] ?? false;
    return v == true || '$v' == '1' || '$v' == 'true';
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> list) {
    switch (_filter) {
      case 1:
        return list.where(_running).toList();
      case 2:
        return list.where((e) => _enabled(e) && !_running(e)).toList();
      case 3:
        return list.where((e) => !_enabled(e)).toList();
      default:
        return list;
    }
  }

  Future<void> _act(String action, List<String> ids, String okMsg) async {
    try {
      await store.api.cronAction(action, ids);
      if (!mounted) return;
      toast(context, okMsg);
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    _reload();
  }

  Future<void> _delete(List<String> ids) async {
    final ok = await confirmDialog(context, '确认删除定时任务', '共 ${ids.length} 条，删除后不可恢复');
    if (!ok) return;
    try {
      await store.api.deleteCrons(ids);
      if (!mounted) return;
      toast(context, '已删除');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    _reload();
  }

  Future<void> _openEdit(Map<String, dynamic>? item) async {
    final changed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => CronEditPage(item: item)));
    if (changed == true) _reload();
  }

  void _openLog(String id) {
    String name = id;
    for (final e in _all) {
      if (_idOf(e) == id) {
        name = (e['name'] ?? id).toString();
        break;
      }
    }
    Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CronLogPage(cronId: id, name: name)));
  }

  void _toggle(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: TextButton(
          onPressed: () => setState(() {
            _editing = !_editing;
            _selected.clear();
          }),
          child: Text(_editing ? '完成' : '编辑',
              style: const TextStyle(color: kQlGreen, fontSize: 15)),
        ),
        title: const Text('定时任务'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: kQlGreen, size: 26),
            onPressed: () => _openEdit(null),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: QlSearchBar(
              controller: _searchCtrl,
              hint: '搜索',
              onSubmitted: (_) => _reload(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: QlSegTabs(
              tabs: const ['全部', '运行中', '未使用', '已禁用'],
              index: _filter,
              onChanged: (i) => setState(() => _filter = i),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: FutureView<List<Map<String, dynamic>>>(
              future: _future,
              onRetry: _reload,
              builder: (context, all) {
                _all = all;
                if (all.isEmpty) return const EmptyHint('暂无定时任务');
                final list = _applyFilter(all);
                if (list.isEmpty) return const EmptyHint('这个筛选下没有任务');
                return Container(
                  color: qlCardColor(context),
                  child: RefreshIndicator(
                    onRefresh: () async {
                      setState(() {
                        _future = _load();
                      });
                      try {
                        await _future;
                      } catch (_) {}
                    },
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        indent: 14,
                        endIndent: 14,
                        color: dark ? const Color(0xFF262A2F) : const Color(0xFFF0F1F3),
                      ),
                      itemBuilder: (c, i) => _row(list[i]),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_editing)
            SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  color: qlCardColor(context),
                  border: Border(
                    top: BorderSide(
                        color: dark ? const Color(0xFF262A2F) : const Color(0xFFEDEFF2)),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text('已选 ${_selected.length}',
                          style: const TextStyle(fontSize: 12)),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _selected.length == 1 ? () => _openLog(_selected.first) : null,
                      child: const Text('日志'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _act('run', _selected.toList(), '已触发运行'),
                      child: const Text('运行'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _act('stop', _selected.toList(), '已停止'),
                      child: const Text('停止'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _act('enable', _selected.toList(), '已启用'),
                      child: const Text('启用'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _act('disable', _selected.toList(), '已禁用'),
                      child: const Text('禁用'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _delete(_selected.toList()),
                      child: const Text('删除', style: TextStyle(color: Color(0xFFE5484D))),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> t) {
    final id = _idOf(t);
    final name = (t['name'] ?? '').toString();
    final cmd = (t['command'] ?? '').toString();
    final schedule = (t['schedule'] ?? '').toString();
    final enabled = _enabled(t);
    final running = _running(t);
    final time = fmtShort(t['updatedAt'] ??
        t['updated_at'] ??
        t['last_execution_time'] ??
        t['last_running_time']);
    final checked = _selected.contains(id);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sub = TextStyle(
        fontSize: 13, color: dark ? Colors.white54 : const Color(0xFF9AA0A6), height: 1.5);

    return InkWell(
      onTap: () {
        if (_editing) {
          _toggle(id);
        } else {
          _openEdit(t);
        }
      },
      onLongPress: () {
        if (!_editing) {
          setState(() {
            _editing = true;
            _selected.add(id);
          });
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_editing)
              Padding(
                padding: const EdgeInsets.only(right: 8, top: 3),
                child: Icon(
                  checked ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 20,
                  color: checked ? kQlGreen : (dark ? Colors.white38 : const Color(0xFFC5CAD1)),
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name.isEmpty ? '(未命名)' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (running) const QlTag('运行中', solid: true),
                      if (!enabled) const QlTag('已禁用', color: Color(0xFFE5484D)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(schedule, style: sub),
                  const SizedBox(height: 1),
                  Text(cmd, maxLines: 1, overflow: TextOverflow.ellipsis, style: sub),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                time,
                style: TextStyle(
                    fontSize: 12, color: dark ? Colors.white38 : const Color(0xFFB0B5BC)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ 编辑页

class CronEditPage extends StatefulWidget {
  final Map<String, dynamic>? item;
  const CronEditPage({super.key, this.item});
  @override
  State<CronEditPage> createState() => _CronEditPageState();
}

class _CronEditPageState extends State<CronEditPage> {
  final _nameCtrl = TextEditingController();
  final _cmdCtrl = TextEditingController();
  final List<TextEditingController> _fields =
      List.generate(6, (_) => TextEditingController(text: '*'));
  final _beforeCtrl = TextEditingController();
  final _afterCtrl = TextEditingController();
  final _logNameCtrl = TextEditingController();
  final _workDirCtrl = TextEditingController();
  final _extraCtrl = TextEditingController();
  bool _multiInstance = false;
  bool _skipIfPending = false;
  Map<String, dynamic> _keep = {};
  bool _saving = false;

  static const _labels = ['秒', '分', '时', '日', '月', '周'];

  static const _presets = <String, List<String>>{
    '每分钟': ['0', '*', '*', '*', '*', '*'],
    '每 5 分钟': ['0', '*/5', '*', '*', '*', '*'],
    '每小时': ['0', '0', '*', '*', '*', '*'],
    '每天 0 点': ['0', '0', '0', '*', '*', '*'],
    '每周一 0 点': ['0', '0', '0', '*', '*', '1'],
    '每月 1 号 0 点': ['0', '0', '0', '1', '*', '*'],
  };

  @override
  void initState() {
    super.initState();
    final it = widget.item;
    if (it != null) {
      _nameCtrl.text = (it['name'] ?? '').toString();
      _cmdCtrl.text = (it['command'] ?? '').toString();
      _beforeCtrl.text = (it['task_before'] ?? '').toString();
      _afterCtrl.text = (it['task_after'] ?? '').toString();
      _logNameCtrl.text = (it['log_name'] ?? '').toString();
      _workDirCtrl.text = (it['work_dir'] ?? '').toString();
      _multiInstance = '${it['allow_multiple_instances'] ?? 0}' == '1';
      _skipIfPending =
          it['skip_if_pending'] == true || '${it['skip_if_pending'] ?? ''}' == 'true';
      final ex = it['extra_schedules'];
      if (ex is List) {
        final lines = <String>[];
        for (final e in ex) {
          if (e is Map) {
            final sc = (e['schedule'] ?? '').toString();
            if (sc.isNotEmpty) lines.add(sc);
          } else if (e != null && '$e'.isNotEmpty) {
            lines.add('$e');
          }
        }
        _extraCtrl.text = lines.join('\n');
      }
      // 面板更新时保留原 labels / sub_id，避免被清空
      if (it['labels'] != null) _keep['labels'] = it['labels'];
      if (it['sub_id'] != null) _keep['sub_id'] = it['sub_id'];
      var parts = (it['schedule'] ?? '').toString().trim().split(RegExp(r'\s+'));
      if (parts.length == 5) parts = ['0', ...parts];
      if (parts.length == 6) {
        for (var i = 0; i < 6; i++) {
          if (parts[i].isNotEmpty) _fields[i].text = parts[i];
        }
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _cmdCtrl.dispose();
    _beforeCtrl.dispose();
    _afterCtrl.dispose();
    _logNameCtrl.dispose();
    _workDirCtrl.dispose();
    _extraCtrl.dispose();
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  String get _schedule =>
      _fields.map((c) => c.text.trim().isEmpty ? '*' : c.text.trim()).join(' ');

  void _applyPreset(List<String> p) {
    setState(() {
      for (var i = 0; i < 6; i++) {
        _fields[i].text = p[i];
      }
    });
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final cmd = _cmdCtrl.text.trim();
    if (name.isEmpty) {
      toast(context, '任务名称不能为空');
      return;
    }
    if (cmd.isEmpty) {
      toast(context, '命令不能为空');
      return;
    }
    setState(() => _saving = true);
    try {
      final it = widget.item;
      final extras = _extraCtrl.text
          .split(RegExp(r'[\n,]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .map((e) => {'schedule': e})
          .toList();
      final data = <String, dynamic>{
        'name': name,
        'command': cmd,
        'schedule': _schedule,
        'task_before': _beforeCtrl.text.trim(),
        'task_after': _afterCtrl.text.trim(),
        'log_name': _logNameCtrl.text.trim(),
        'work_dir': _workDirCtrl.text.trim(),
        'allow_multiple_instances': _multiInstance ? 1 : 0,
        'skip_if_pending': _skipIfPending,
        if (extras.isNotEmpty) 'extra_schedules': extras,
        ..._keep,
      };
      if (it == null) {
        await store.api.createCron(data);
      } else {
        data['id'] = (it['id'] ?? it['_id'] ?? '').toString();
        await store.api.updateCron(data);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      toast(context, '保存失败: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.item != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? '编辑任务' : '新增任务'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: const Text('保存'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: '任务名称',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _cmdCtrl,
            maxLines: 4,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: '命令（task 脚本名 或 完整命令）',
              hintText: '例如: task 京东豆.js',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 18),
          const Text('定时规则（6 位：秒 分 时 日 月 周）',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in _presets.entries)
                ActionChip(
                  label: Text(e.key, style: const TextStyle(fontSize: 12)),
                  onPressed: () => _applyPreset(e.value),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < 6; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: TextField(
                      controller: _fields[i],
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        labelText: _labels[i],
                        isDense: true,
                        border: const OutlineInputBorder(),
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('生成结果', style: TextStyle(fontSize: 12)),
                  const SizedBox(height: 4),
                  SelectableText(
                    _schedule,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('高级设置（可选）', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _beforeCtrl,
            decoration: const InputDecoration(
              labelText: '任务前置命令 task_before',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _afterCtrl,
            decoration: const InputDecoration(
              labelText: '任务后置命令 task_after',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _logNameCtrl,
            decoration: const InputDecoration(
              labelText: '自定义日志名 log_name（留空用默认）',
              hintText: '如 jd_daily 或 /dev/null',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _workDirCtrl,
            decoration: const InputDecoration(
              labelText: '工作目录 work_dir',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _extraCtrl,
            maxLines: 2,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(
              labelText: '额外定时规则 extra_schedules（每行一条 6 位 cron）',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('允许多实例并发'),
            subtitle: const Text('allow_multiple_instances：上一次没跑完也允许新实例启动'),
            value: _multiInstance,
            onChanged: (v) => setState(() => _multiInstance = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('有排队时跳过本次'),
            subtitle: const Text('skip_if_pending：任务还在队列里时不再入队'),
            value: _skipIfPending,
            onChanged: (v) => setState(() => _skipIfPending = v),
          ),
          const SizedBox(height: 10),
          Text(
            '· * 表示任意；*/n 表示每 n；1,3,5 表示枚举；1-5 表示区间。\n'
            '· 周：0 或 7 为周日，1 为周一。\n'
            '· 面板版本低于 2.12 时仅支持 5 位（秒固定 0）。',
            style: TextStyle(fontSize: 12, height: 1.6, color: Theme.of(context).hintColor),
          ),
        ],
      ),
    );
  }
}
