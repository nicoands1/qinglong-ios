import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/store.dart';
import '../core/ui.dart';

class EnvPage extends StatefulWidget {
  const EnvPage({super.key});
  @override
  State<EnvPage> createState() => _EnvPageState();
}

class _EnvPageState extends State<EnvPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _selected = {};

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
    final r = await store.api
        .paged('/api/envs', search: _searchCtrl.text.trim(), size: 200);
    final list = r['list'] as List;
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  void _reload() {
    setState(() {
      _selected.clear();
      _future = _load();
    });
  }

  String _idOf(Map<String, dynamic> e) => (e['id'] ?? e['_id'] ?? '').toString();

  bool _enabled(Map<String, dynamic> e) => '${e['status'] ?? 0}' == '0';

  Future<void> _op(Future<void> Function() fn, String ok) async {
    try {
      await fn();
      if (!mounted) return;
      toast(context, ok);
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    if (mounted) _reload();
  }

  Future<void> _edit(Map<String, dynamic>? item) async {
    final nameCtrl = TextEditingController(text: (item?['name'] ?? '').toString());
    final valueCtrl = TextEditingController(text: (item?['value'] ?? '').toString());
    final remarkCtrl = TextEditingController(text: (item?['remarks'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(item == null ? '新增环境变量' : '编辑环境变量'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: '名称',
                  helperText: '多名称同值用 & 分隔，如 JD_COOKIE&JD_COOKIE2',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: valueCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '值',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: remarkCtrl,
                decoration: const InputDecoration(
                  labelText: '备注',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('保存')),
        ],
      ),
    );
    if (ok != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      if (mounted) toast(context, '名称不能为空');
      return;
    }
    if (item == null) {
      await _op(() => store.api.createEnv(name, valueCtrl.text, remarkCtrl.text.trim()), '已新增');
    } else {
      await _op(
          () => store.api.updateEnv(_idOf(item), name, valueCtrl.text, remarkCtrl.text.trim()),
          '已保存');
    }
  }

  Future<void> _export(List<Map<String, dynamic>> all) async {
    final src = _selected.isEmpty
        ? all
        : all.where((e) => _selected.contains(_idOf(e))).toList();
    final data = src
        .map((e) => {
              'name': (e['name'] ?? '').toString(),
              'value': (e['value'] ?? '').toString(),
              'remarks': (e['remarks'] ?? '').toString(),
            })
        .toList();
    await Clipboard.setData(ClipboardData(text: jsonEncode(data)));
    if (!mounted) return;
    toast(context, '已导出 ${data.length} 条到剪贴板');
  }

  Future<void> _import() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('导入环境变量'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: '[{"name":"A","value":"1","remarks":""}]',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('导入')),
        ],
      ),
    );
    if (ok != true) return;
    List<dynamic> arr = [];
    try {
      final d = jsonDecode(ctrl.text.trim());
      if (d is! List) throw const FormatException('需要一个 JSON 数组');
      arr = d;
    } catch (e) {
      if (mounted) toast(context, 'JSON 格式错误: $e');
      return;
    }
    var okCount = 0;
    for (final x in arr) {
      if (x is! Map) continue;
      final name = (x['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      try {
        await store.api.createEnv(
            name, (x['value'] ?? '').toString(), (x['remarks'] ?? '').toString());
        okCount++;
      } catch (_) {}
    }
    if (!mounted) return;
    toast(context, '已导入 $okCount 条');
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _reload(),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: '搜索名称 / 值 / 备注',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              IconButton(
                tooltip: '新增',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => _edit(null),
              ),
              IconButton(
                tooltip: '从剪贴板导入',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: _import,
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureView<List<Map<String, dynamic>>>(
            future: _future,
            onRetry: _reload,
            builder: (context, list) {
              if (list.isEmpty) return const EmptyHint('暂无环境变量');
              final ids = _selected.toList();
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('已选 ${_selected.length} / ${list.length}',
                            style: const TextStyle(fontSize: 12)),
                        TextButton(
                          onPressed: () => setState(() {
                            if (_selected.length == list.length) {
                              _selected.clear();
                            } else {
                              _selected
                                ..clear()
                                ..addAll(list.map(_idOf));
                            }
                          }),
                          child: Text(_selected.length == list.length && list.isNotEmpty
                              ? '取消全选'
                              : '全选'),
                        ),
                        OutlinedButton(
                            onPressed: ids.isEmpty
                                ? null
                                : () => _op(() => store.api.setEnvEnabled(ids, true), '已启用'),
                            child: const Text('启用')),
                        OutlinedButton(
                            onPressed: ids.isEmpty
                                ? null
                                : () => _op(() => store.api.setEnvEnabled(ids, false), '已禁用'),
                            child: const Text('禁用')),
                        OutlinedButton(
                            onPressed: ids.isEmpty
                                ? null
                                : () => _op(() => store.api.deleteEnvs(ids), '已删除'),
                            child: const Text('删除')),
                        OutlinedButton(
                            onPressed: () => _export(list),
                            child: const Text('导出')),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async {
                        _reload();
                        try {
                          await _future;
                        } catch (_) {}
                      },
                      child: ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (c, i) => _tile(list[i]),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tile(Map<String, dynamic> e) {
    final id = _idOf(e);
    final enabled = _enabled(e);
    final remarks = (e['remarks'] ?? '').toString();
    return ListTile(
      dense: true,
      leading: Checkbox(
        value: _selected.contains(id),
        onChanged: (v) => setState(() {
          if (v == true) {
            _selected.add(id);
          } else {
            _selected.remove(id);
          }
        }),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text((e['name'] ?? '').toString(),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          Text(enabled ? '启用' : '禁用',
              style: TextStyle(fontSize: 11, color: enabled ? Colors.green : Colors.grey)),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text((e['value'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
          if (remarks.isNotEmpty)
            Text(remarks, style: const TextStyle(fontSize: 11)),
        ],
      ),
      onTap: () => _edit(e),
      onLongPress: () async {
        await Clipboard.setData(ClipboardData(text: (e['value'] ?? '').toString()));
        if (!mounted) return;
        toast(context, '已复制变量值');
      },
    );
  }
}
