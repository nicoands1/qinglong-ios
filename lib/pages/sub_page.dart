import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/store.dart';
import '../core/ui.dart';
import 'log_page.dart';

/// 订阅管理：对齐 whyour/qinglong v2.25 POST/PUT /api/subscriptions 的必填字段
/// （type / url / schedule_type / alias），并保留面板原有其它字段（pull_type、branch、extensions
/// 、sub_before、sub_after、proxy、autoAddCron、autoDelCron ...）不被清空。
class SubPage extends StatefulWidget {
  const SubPage({super.key});
  @override
  State<SubPage> createState() => _SubPageState();
}

class _SubPageState extends State<SubPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await store.api.paged('/api/subscriptions', size: 200);
    final list = r['list'] as List;
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  String _idOf(Map<String, dynamic> s) => (s['id'] ?? s['_id'] ?? '').toString();

  bool _enabled(Map<String, dynamic> s) {
    final v = s['isDisabled'] ?? s['status'] ?? 0;
    if (v is bool) return !v;
    final str = '$v';
    return str != '1' && str != 'disabled';
  }

  Future<void> _act(String action, String id, String ok) async {
    try {
      await store.api.subAction(action, [id]);
      if (!mounted) return;
      toast(context, ok);
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    if (mounted) _reload();
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final ok = await confirmDialog(context, '确认删除订阅', (s['name'] ?? s['alias'] ?? '').toString());
    if (!ok) return;
    try {
      await store.api.deleteSubs([_idOf(s)]);
      if (!mounted) return;
      toast(context, '已删除');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    if (mounted) _reload();
  }

  Future<void> _edit(Map<String, dynamic>? item) async {
    final base = item == null
        ? <String, dynamic>{}
        : (Map<String, dynamic>.from(item)
          ..remove('id')
          ..remove('_id'));

    final nameCtrl = TextEditingController(text: (item?['name'] ?? '').toString());
    final aliasCtrl = TextEditingController(text: (item?['alias'] ?? item?['name'] ?? '').toString());
    final typeCtrl = TextEditingController(text: (item?['type'] ?? 'ql').toString());
    final urlCtrl = TextEditingController(text: (item?['url'] ?? '').toString());
    final schCtrl = TextEditingController(text: (item?['schedule'] ?? '').toString());
    final wlCtrl = TextEditingController(text: (item?['whitelist'] ?? '').toString());
    final blCtrl = TextEditingController(text: (item?['blacklist'] ?? '').toString());
    final ivTypeCtrl = TextEditingController(text: (item?['interval_schedule'] is Map ? '${item!['interval_schedule']['type']}' : 'hours'));
    final ivValCtrl = TextEditingController(text: (item?['interval_schedule'] is Map ? '${item!['interval_schedule']['value']}' : '1'));
    var scheduleType = (item?['schedule_type'] ?? 'crontab').toString();
    if (scheduleType != 'interval') scheduleType = 'crontab';

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: Text(item == null ? '新增订阅' : '编辑订阅'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                        labelText: '订阅名称', border: OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 10),
                TextField(
                    controller: aliasCtrl,
                    decoration: const InputDecoration(
                        labelText: '别名 alias（必填，面板按它建目录）',
                        border: OutlineInputBorder(),
                        isDense: true)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: typeCtrl,
                          decoration: const InputDecoration(
                              labelText: '类型 type', border: OutlineInputBorder(), isDense: true)),
                    ),
                    const SizedBox(width: 8),
                    for (final t in const ['ql', 'gitee', 'github'])
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: ActionChip(
                          label: Text(t, style: const TextStyle(fontSize: 11)),
                          onPressed: () => setLocal(() => typeCtrl.text = t),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                    controller: urlCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: '订阅链接（可多行）',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('定时方式', style: TextStyle(fontSize: 12)),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('crontab', style: TextStyle(fontSize: 11)),
                      selected: scheduleType == 'crontab',
                      onSelected: (_) => setLocal(() => scheduleType = 'crontab'),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('固定间隔', style: TextStyle(fontSize: 11)),
                      selected: scheduleType == 'interval',
                      onSelected: (_) => setLocal(() => scheduleType = 'interval'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (scheduleType == 'crontab')
                  TextField(
                    controller: schCtrl,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: '定时规则 schedule（6 位）',
                      hintText: '0 0 0 * * *',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: ivTypeCtrl,
                          decoration: const InputDecoration(
                              labelText: '间隔单位 hours/minutes', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 96,
                        child: TextField(
                          controller: ivValCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: '间隔值', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 10),
                TextField(
                    controller: wlCtrl,
                    decoration: const InputDecoration(
                        labelText: '白名单（正则，可选）', border: OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 10),
                TextField(
                    controller: blCtrl,
                    decoration: const InputDecoration(
                        labelText: '黑名单（正则，可选）', border: OutlineInputBorder(), isDense: true)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('保存')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final name = nameCtrl.text.trim();
    final url = urlCtrl.text.trim();
    final alias = aliasCtrl.text.trim().isEmpty ? name : aliasCtrl.text.trim();
    final type = typeCtrl.text.trim().isEmpty ? 'ql' : typeCtrl.text.trim();
    if (name.isEmpty || url.isEmpty) {
      if (mounted) toast(context, '名称与链接不能为空');
      return;
    }
    final data = <String, dynamic>{
      ...base,
      'type': type,
      'name': name,
      'alias': alias,
      'url': url,
      'schedule_type': scheduleType,
      'schedule': scheduleType == 'crontab'
          ? (schCtrl.text.trim().isEmpty ? '0 0 0 * * *' : schCtrl.text.trim())
          : '',
      'whitelist': wlCtrl.text.trim(),
      'blacklist': blCtrl.text.trim(),
      if (scheduleType == 'interval')
        'interval_schedule': {
          'type': ivTypeCtrl.text.trim().isEmpty ? 'hours' : ivTypeCtrl.text.trim(),
          'value': int.tryParse(ivValCtrl.text.trim()) ?? 1,
        }
      else
        'interval_schedule': null,
    };
    try {
      if (item == null) {
        await store.api.createSub(data);
      } else {
        data['id'] = _idOf(item);
        await store.api.updateSub(data);
      }
      if (!mounted) return;
      toast(context, '已保存');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '保存失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('订阅管理'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _reload),
          IconButton(icon: const Icon(Icons.add), onPressed: () => _edit(null)),
        ],
      ),
      body: FutureView<List<Map<String, dynamic>>>(
        future: _future,
        onRetry: _reload,
        builder: (context, list) {
          if (list.isEmpty) return const EmptyHint('暂无订阅');
          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              try {
                await _future;
              } catch (_) {}
            },
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (c, i) {
                final s = list[i];
                final enabled = _enabled(s);
                final id = _idOf(s);
                final st = (s['schedule_type'] ?? '').toString();
                String sch = (s['schedule'] ?? '').toString();
                if (st == 'interval' && s['interval_schedule'] is Map) {
                  final iv = Map<String, dynamic>.from(s['interval_schedule'] as Map);
                  sch = '每 ${iv['value']} ${iv['type']}';
                }
                return ListTile(
                  title: Row(
                    children: [
                      Expanded(
                        child: Text((s['name'] ?? s['alias'] ?? '').toString(),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(enabled ? '启用' : '禁用',
                          style: TextStyle(
                              fontSize: 11, color: enabled ? Colors.green : Colors.grey)),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('type=${s['type'] ?? '-'} · ${st.isEmpty ? '-' : st} · $sch',
                          style: const TextStyle(fontSize: 12)),
                      Text((s['url'] ?? '').toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  onTap: () => _edit(s),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) {
                      switch (v) {
                        case 'run':
                          _act('run', id, '已开始拉取');
                          break;
                        case 'stop':
                          _act('stop', id, '已停止');
                          break;
                        case 'enable':
                          _act('enable', id, '已启用');
                          break;
                        case 'disable':
                          _act('disable', id, '已禁用');
                          break;
                        case 'log':
                          Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => SubLogPage(
                                  subId: id, name: (s['name'] ?? s['alias'] ?? id).toString())));
                          break;
                        case 'edit':
                          _edit(s);
                          break;
                        case 'delete':
                          _delete(s);
                          break;
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'run', child: Text('拉取/运行')),
                      PopupMenuItem(value: 'stop', child: Text('停止')),
                      PopupMenuItem(value: 'enable', child: Text('启用')),
                      PopupMenuItem(value: 'disable', child: Text('禁用')),
                      PopupMenuItem(value: 'log', child: Text('拉取日志')),
                      PopupMenuItem(value: 'edit', child: Text('编辑')),
                      PopupMenuItem(value: 'delete', child: Text('删除')),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// 订阅拉取日志：`GET /api/subscriptions/:id/log`（分片）+ `/:id/logs`（历史文件）
class SubLogPage extends StatefulWidget {
  final String subId;
  final String name;
  const SubLogPage({super.key, required this.subId, required this.name});
  @override
  State<SubLogPage> createState() => _SubLogPageState();
}

class _SubLogPageState extends State<SubLogPage> {
  final ScrollController _scroll = ScrollController();
  final StringBuffer _buf = StringBuffer();
  int _nextOffset = 0;
  int _total = 0;
  bool _follow = true;
  bool _loading = true;
  String? _error;
  Timer? _timer;
  List<Map<String, dynamic>> _history = [];
  bool _showHistory = false;

  @override
  void initState() {
    super.initState();
    _first();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _first() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = await store.api.subLog(widget.subId, tail: true, limit: 200000);
      if (!mounted) return;
      _buf.clear();
      _buf.write(c.content);
      _nextOffset = c.nextOffset;
      _total = c.total;
      setState(() => _loading = false);
      if (_follow) _start();
      _bottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _poll() async {
    try {
      final c = await store.api.subLog(widget.subId,
          offset: _nextOffset, tail: false, limit: 100000);
      if (!mounted) return;
      if (c.content.isNotEmpty) {
        _buf.write(c.content);
        _nextOffset = c.nextOffset;
        _total = c.total;
        setState(() {});
        _bottom();
      }
    } catch (_) {}
  }

  Future<void> _loadHistory() async {
    try {
      final l = await store.api.subLogFiles(widget.subId);
      if (!mounted) return;
      setState(() {
        _history = l;
        _showHistory = true;
      });
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _bottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name, style: const TextStyle(fontSize: 16), overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: _showHistory ? '实时日志' : '历史日志',
            icon: Icon(_showHistory ? Icons.article_outlined : Icons.history),
            onPressed: () {
              if (_showHistory) {
                setState(() => _showHistory = false);
              } else {
                _loadHistory();
              }
            },
          ),
          IconButton(
            tooltip: _follow ? '暂停跟随' : '继续跟随',
            icon: Icon(_follow ? Icons.pause_circle_outline : Icons.play_circle_outline),
            onPressed: () {
              setState(() => _follow = !_follow);
              if (_follow) {
                _start();
                _poll();
              } else {
                _stop();
              }
            },
          ),
          IconButton(
            tooltip: '复制',
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _buf.toString()));
              if (!mounted) return;
              toast(context, '已复制日志');
            },
          ),
          IconButton(tooltip: '重载', icon: const Icon(Icons.refresh), onPressed: _first),
        ],
      ),
      body: _showHistory
          ? (_history.isEmpty
              ? const EmptyHint('暂无历史日志')
              : ListView.separated(
                  itemCount: _history.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final m = _history[i];
                    final file = (m['filename'] ?? '').toString();
                    final dir = (m['directory'] ?? '').toString();
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.description_outlined, size: 20),
                      title: Text(file, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${fmtTime(m['time'])}${dir.isEmpty ? '' : ' · $dir'}',
                          style: const TextStyle(fontSize: 12)),
                      onTap: () {
                        Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                LogDetailPage(path: dir, file: file, title: file)));
                      },
                    );
                  },
                ))
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cloud_off, size: 42),
                            const SizedBox(height: 12),
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            FilledButton(onPressed: _first, child: const Text('重试')),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '已读 $_total 字节${_follow ? ' · 跟随中(3s)' : ''}',
                                  style: TextStyle(
                                      fontSize: 11, color: Theme.of(context).hintColor),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _scroll,
                            padding: const EdgeInsets.all(10),
                            child: SelectableText(
                              _buf.isEmpty ? '(暂无输出)' : _buf.toString(),
                              style: const TextStyle(
                                  fontFamily: 'monospace', fontSize: 12, height: 1.45),
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }
}
