import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/ui.dart';

/// 通知/推送设置：面板 `/api/user/notification` 返回的是一个扁平 key-value 对象，
/// 字段名随面板版本增删，所以这里不写死字段表：整包拉下来 → 按 key 逐项编辑 → 整包 PUT 回去。
/// 保存时面板会立刻发一条测试通知，失败会返回 400 + message。
class NotificationPage extends StatefulWidget {
  const NotificationPage({super.key});
  @override
  State<NotificationPage> createState() => _NotificationPageState();
}

class _NotificationPageState extends State<NotificationPage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic> _orig = {};
  final Map<String, TextEditingController> _ctrl = {};
  final TextEditingController _searchCtrl = TextEditingController();
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    _searchCtrl.dispose();
    super.dispose();
  }

  String _toText(dynamic v) {
    if (v == null) return '';
    if (v is bool) return v ? 'true' : 'false';
    return '$v';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final m = await store.api.notification();
      if (!mounted) return;
      _orig = m;
      for (final c in _ctrl.values) {
        c.dispose();
      }
      _ctrl.clear();
      final keys = m.keys.toList()..sort();
      for (final k in keys) {
        _ctrl[k] = TextEditingController(text: _toText(m[k]));
      }
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  dynamic _castBack(String key, String text) {
    final orig = _orig[key];
    if (orig is bool) return text.trim().toLowerCase() == 'true';
    if (orig is int) return int.tryParse(text.trim()) ?? orig;
    if (orig is double) return double.tryParse(text.trim()) ?? orig;
    if (orig is List) {
      // 逗号分隔还原数组，保持元素为字符串
      return text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return text;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final out = <String, dynamic>{};
      for (final k in _orig.keys) {
        final c = _ctrl[k];
        out[k] = c == null ? _orig[k] : _castBack(k, c.text);
      }
      await store.api.saveNotification(out);
      if (!mounted) return;
      toast(context, '已保存（面板已发送一条测试通知）');
    } catch (e) {
      if (!mounted) return;
      toast(context, '保存失败: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('通知设置'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _busyOrNot(_load)),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: TextButton(
              onPressed: (_saving || _loading || _error != null) ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('保存'),
            ),
          ),
        ],
      ),
      body: _loading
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
                        FilledButton(onPressed: _load, child: const Text('重试')),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: '筛选字段名（如 bark / telegram / wechat / dingtalk）',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => setState(() => _keyword = v.trim().toLowerCase()),
                      ),
                    ),
                    Expanded(
                      child: Builder(builder: (context) {
                        final keys =
                            _ctrl.keys.where((k) => _keyword.isEmpty || k.toLowerCase().contains(_keyword)).toList();
                        if (keys.isEmpty) {
                          return const EmptyHint('没有匹配的字段');
                        }
                        return ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          itemCount: keys.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (c, i) {
                            final k = keys[i];
                            final orig = _orig[k];
                            final isList = orig is List;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(k,
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context).colorScheme.primary)),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _ctrl[k],
                                    maxLines: isList ? 3 : 1,
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      border: const OutlineInputBorder(),
                                      helperText: orig is bool
                                          ? 'true / false'
                                          : isList
                                              ? '数组，用英文逗号分隔'
                                              : null,
                                      helperStyle: const TextStyle(fontSize: 10),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      }),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Text(
                        '共 ${_ctrl.length} 个字段 · 原样回传，不猜字段名；保存即让面板发测试通知',
                        style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
                      ),
                    ),
                  ],
                ),
    );
  }

  VoidCallback? _busyOrNot(VoidCallback fn) => _saving ? null : fn;
}
