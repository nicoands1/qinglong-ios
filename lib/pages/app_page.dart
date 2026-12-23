import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/store.dart';
import '../core/ui.dart';

class AppPage extends StatefulWidget {
  const AppPage({super.key});
  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  static const _allScopes = [
    'crons',
    'envs',
    'scripts',
    'configs',
    'subscriptions',
    'dependencies',
    'logs',
    'system',
    'apps',
  ];

  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await store.api.paged('/api/apps', size: 200);
    final list = r['list'] as List;
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  String _idOf(Map<String, dynamic> a) => (a['id'] ?? a['_id'] ?? '').toString();

  Future<void> _form(Map<String, dynamic>? item) async {
    final nameCtrl = TextEditingController(text: (item?['name'] ?? '').toString());
    final picked = <String>{};
    final cur = item?['scopes'];
    if (cur is List) {
      for (final s in cur) {
        picked.add('$s');
      }
    }
    if (item == null) {
      picked
        ..add('envs')
        ..add('crons');
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: Text(item == null ? '新增 OpenAPI 应用' : '编辑应用'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                      labelText: '应用名称', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 12),
                const Text('权限范围', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in _allScopes)
                      FilterChip(
                        label: Text(s, style: const TextStyle(fontSize: 12)),
                        selected: picked.contains(s),
                        onSelected: (v) => setLocal(() {
                          if (v) {
                            picked.add(s);
                          } else {
                            picked.remove(s);
                          }
                        }),
                      ),
                  ],
                ),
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
    if (name.isEmpty) {
      if (mounted) toast(context, '名称不能为空');
      return;
    }
    try {
      if (item == null) {
        await store.api.createApp(name, picked.toList());
      } else {
        await store.api.updateApp(_idOf(item), name, picked.toList());
      }
      if (!mounted) return;
      toast(context, '已保存');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '保存失败: $e');
    }
  }

  Future<void> _resetSecret(Map<String, dynamic> a) async {
    final ok = await confirmDialog(context, '重置密钥',
        '重置后旧的 Client Secret 立即失效，用到它的脚本/CLI 需要同步更新。确定？');
    if (!ok) return;
    try {
      await store.api.resetAppSecret(_idOf(a));
      if (!mounted) return;
      toast(context, '已重置，长按条目可复制新密钥');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
  }

  Future<void> _delete(Map<String, dynamic> a) async {
    final ok = await confirmDialog(context, '确认删除应用', (a['name'] ?? '').toString());
    if (!ok) return;
    try {
      await store.api.deleteApps([_idOf(a)]);
      if (!mounted) return;
      toast(context, '已删除');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    if (mounted) _reload();
  }

  String _scopesOf(Map<String, dynamic> a) {
    final s = a['scopes'];
    if (s is List) return s.join(', ');
    return (s ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenAPI 应用'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _reload),
          IconButton(icon: const Icon(Icons.add), onPressed: () => _form(null)),
        ],
      ),
      body: FutureView<List<Map<String, dynamic>>>(
        future: _future,
        onRetry: _reload,
        builder: (context, list) {
          if (list.isEmpty) return const EmptyHint('暂无应用密钥');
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
                final a = list[i];
                final key = (a['app_secret'] ?? a['app_key'] ?? a['client_secret'] ?? a['token'] ?? '')
                    .toString();
                final cid = (a['client_id'] ?? a['app_key'] ?? '').toString();
                return ListTile(
                  title: Text((a['name'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('scopes: ${_scopesOf(a)}', style: const TextStyle(fontSize: 12)),
                      if (cid.isNotEmpty)
                        Text('client_id: $cid', style: const TextStyle(fontSize: 11)),
                      if (key.isNotEmpty)
                        Text(key,
                            style: const TextStyle(fontSize: 11),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                    ],
                  ),
                  onLongPress: () async {
                    final text = key.isEmpty ? cid : key;
                    if (text.isEmpty) return;
                    await Clipboard.setData(ClipboardData(text: text));
                    if (!mounted) return;
                    toast(context, key.isEmpty ? '已复制 client_id' : '已复制密钥');
                  },
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'edit') _form(a);
                      if (v == 'reset') _resetSecret(a);
                      if (v == 'delete') _delete(a);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('编辑名称/权限')),
                      PopupMenuItem(value: 'reset', child: Text('重置密钥')),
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
