import 'package:flutter/material.dart';

import '../core/cache.dart';
import '../core/store.dart';
import '../core/ui.dart';

/// 依赖管理。`/api/dependencies` 在面板侧很慢（会逐条 shell 探测安装状态），
/// 所以这里用 stale-while-revalidate：进页面先显上次的内存缓存，后台再刷新。
class DepPage extends StatefulWidget {
  const DepPage({super.key});
  @override
  State<DepPage> createState() => _DepPageState();
}

class _DepPageState extends State<DepPage> {
  List<Map<String, dynamic>>? _list;
  bool _loading = false;
  String? _error;

  String get _key => 'deps:${store.account?.url ?? ''}';

  @override
  void initState() {
    super.initState();
    _list = MemCache.get<List<Map<String, dynamic>>>(_key);
    _load(silent: _list != null);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = _list == null;
        _error = null;
      });
    } else if (_error != null) {
      setState(() => _error = null);
    }
    try {
      final r = await store.api.paged('/api/dependencies', size: 200);
      final list = r['list'] as List;
      final out =
          list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      MemCache.put(_key, out);
      if (!mounted) return;
      setState(() {
        _list = out;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  String _idOf(Map<String, dynamic> d) => (d['id'] ?? d['_id'] ?? '').toString();

  Future<void> _add() async {
    final nameCtrl = TextEditingController();
    var type = 'NodeJs';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: const Text('新增依赖'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: '依赖名称', hintText: '如 axios / requests', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in const ['NodeJs', 'Python3', 'Linux'])
                    ChoiceChip(
                      label: Text(t),
                      selected: type == t,
                      onSelected: (_) => setLocal(() => type = t),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('添加')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      if (mounted) toast(context, '名称不能为空');
      return;
    }
    try {
      await store.api.createDep(name, type);
      if (!mounted) return;
      toast(context, '已提交安装');
      _load();
    } catch (e) {
      if (!mounted) return;
      toast(context, '失败: $e');
    }
  }

  Future<void> _reinstall(Map<String, dynamic> d) async {
    try {
      await store.api.reinstallDeps([_idOf(d)]);
      if (!mounted) return;
      toast(context, '已触发重装');
    } catch (e) {
      if (!mounted) return;
      toast(context, '失败: $e');
    }
  }

  Future<void> _delete(Map<String, dynamic> d) async {
    final ok = await confirmDialog(context, '确认删除依赖', (d['name'] ?? '').toString());
    if (!ok) return;
    try {
      await store.api.deleteDeps([_idOf(d)]);
      if (!mounted) return;
      toast(context, '已删除');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: AppBar(
        title: const Text('依赖管理'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: () => _load()),
          IconButton(icon: const Icon(Icons.add), onPressed: _add),
        ],
      ),
      body: Column(
        children: [
          if (list != null && _error != null)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.errorContainer,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text('刷新失败（显示的是缓存）: $_error',
                  style: TextStyle(
                      fontSize: 12, color: Theme.of(context).colorScheme.onErrorContainer)),
            ),
          if (list != null && _loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: list == null
                ? (_loading
                    ? const Center(child: CircularProgressIndicator())
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.cloud_off, size: 42),
                              const SizedBox(height: 12),
                              Text('${_error ?? '加载失败'}', textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              FilledButton(onPressed: () => _load(), child: const Text('重试')),
                            ],
                          ),
                        ),
                      ))
                : (list.isEmpty
                    ? const EmptyHint('暂无已安装依赖')
                    : RefreshIndicator(
                        onRefresh: () => _load(silent: true),
                        child: ListView.separated(
                          itemCount: list.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (c, i) {
                            final d = list[i];
                            return ListTile(
                              dense: true,
                              title: Text((d['name'] ?? '').toString(),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text('${d['type'] ?? ''} · ${d['remark'] ?? ''}',
                                  style: const TextStyle(fontSize: 12)),
                              trailing: PopupMenuButton<String>(
                                onSelected: (v) {
                                  if (v == 'force') _reinstall(d);
                                  if (v == 'delete') _delete(d);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'force', child: Text('重装/强制更新')),
                                  PopupMenuItem(value: 'delete', child: Text('删除')),
                                ],
                              ),
                            );
                          },
                        ),
                      )),
          ),
        ],
      ),
    );
  }
}
