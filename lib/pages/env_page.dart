import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/widgets.dart';

class EnvPage extends StatefulWidget {
  const EnvPage({super.key});
  @override
  State<EnvPage> createState() => _EnvPageState();
}

class _EnvPageState extends State<EnvPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _selected = {};
  bool _editing = false;
  int _filter = 0; // 0 全部 / 1 已启用 / 2 已禁用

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
    final r = await store.api.paged('/api/envs', search: _searchCtrl.text.trim(), size: 200);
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

  String _idOf(Map<String, dynamic> e) => (e['id'] ?? e['_id'] ?? '').toString();

  bool _enabled(Map<String, dynamic> e) => '${e['status'] ?? 0}' == '0';

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> list) {
    if (_filter == 1) return list.where(_enabled).toList();
    if (_filter == 2) return list.where((e) => !_enabled(e)).toList();
    return list;
  }

  Future<void> _op(Future<void> Function() fn, String ok) async {
    try {
      await fn();
      if (!mounted) return;
      toast(context, ok);
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    _reload();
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: '名称',
                helperText: '多名称同值用 & 分隔',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: valueCtrl,
              maxLines: 5,
              decoration: const InputDecoration(labelText: '值', alignLabelWithHint: true),
            ),
            const SizedBox(height: 12),
            TextField(controller: remarkCtrl, decoration: const InputDecoration(labelText: '备注')),
          ]),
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
    final src = _selected.isEmpty ? all : all.where((e) => _selected.contains(_idOf(e))).toList();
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
          decoration: const InputDecoration(hintText: '[{"name":"A","value":"1","remarks":""}]'),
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
        await store.api.createEnv(name, (x['value'] ?? '').toString(), (x['remarks'] ?? '').toString());
        okCount++;
      } catch (_) {}
    }
    if (!mounted) return;
    toast(context, '已导入 $okCount 条');
    _reload();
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
        title: const Text('环境变量'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: kQlGreen, size: 26),
            onPressed: () => _edit(null),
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
              tabs: const ['全部', '已启用', '已禁用'],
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
                if (all.isEmpty) return const EmptyHint('暂无环境变量');
                final list = _applyFilter(all);
                if (list.isEmpty) return const EmptyHint('这个筛选下没有变量');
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
                      itemBuilder: (c, i) => _row(list[i], i + 1),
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
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text('已选 ${_selected.length}', style: const TextStyle(fontSize: 12)),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _op(() => store.api.setEnvEnabled(_selected.toList(), true), '已启用'),
                      child: const Text('启用'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _op(() => store.api.setEnvEnabled(_selected.toList(), false), '已禁用'),
                      child: const Text('禁用'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => _op(() => store.api.deleteEnvs(_selected.toList()), '已删除'),
                      child: const Text('删除', style: TextStyle(color: Color(0xFFE5484D))),
                    ),
                    TextButton(onPressed: _import, child: const Text('导入')),
                    TextButton(onPressed: () => _export(const []), child: const Text('导出')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> e, int index) {
    final id = _idOf(e);
    final enabled = _enabled(e);
    final remarks = (e['remarks'] ?? '').toString();
    final name = (e['name'] ?? '').toString();
    final checked = _selected.contains(id);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final grey = dark ? Colors.white38 : const Color(0xFFB0B5BC);

    return InkWell(
      onTap: () {
        if (_editing) {
          _toggle(id);
        } else {
          _edit(e);
        }
      },
      onLongPress: () async {
        await Clipboard.setData(ClipboardData(text: (e['value'] ?? '').toString()));
        if (!mounted) return;
        toast(context, '已复制变量值');
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_editing)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, top: 1),
                    child: Icon(
                      checked ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 19,
                      color: checked ? kQlGreen : (dark ? Colors.white38 : const Color(0xFFC5CAD1)),
                    ),
                  )
                else
                  Container(
                    margin: const EdgeInsets.only(right: 8, top: 1),
                    width: 20,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: dark ? Colors.white30 : const Color(0xFFBFC5CC), width: 0.8),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text('$index', style: TextStyle(fontSize: 11, color: dark ? Colors.white60 : const Color(0xFF8A9099))),
                  ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          remarks.isEmpty ? name : '$name($remarks)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (enabled)
                        const QlTag('已启用')
                      else
                        const QlTag('已禁用', color: Color(0xFFE5484D)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    fmtShort(e['updatedAt'] ?? e['updated_at'] ?? e['createdAt'] ?? e['created_at']),
                    style: TextStyle(fontSize: 12, color: grey),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              (e['value'] ?? '').toString(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: dark ? Colors.white54 : const Color(0xFF9AA0A6)),
            ),
          ],
        ),
      ),
    );
  }
}
