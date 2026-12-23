import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/highlight.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/widgets.dart';

/// 配置文件 tab：列表 GET /api/configs/files · 读取 /api/configs/detail?path= · 保存 /api/configs/save
class ConfigPage extends StatefulWidget {
  const ConfigPage({super.key});
  @override
  State<ConfigPage> createState() => _ConfigPageState();
}

class _ConfigPageState extends State<ConfigPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = store.api.configFiles();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = store.api.configFiles();
    });
  }

  Future<void> _create() async {
    final name = await promptDialog(context, '新建配置文件', hint: '如 config.sh / extra.sh');
    if (name == null || name.trim().isEmpty) return;
    try {
      await store.api.configSave(name.trim(), '');
      if (!mounted) return;
      toast(context, '已创建 ${name.trim()}');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '创建失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('配置文件'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: kQlGreen, size: 26),
            onPressed: _create,
          ),
        ],
      ),
      body: FutureView<List<Map<String, dynamic>>>(
        future: _future,
        onRetry: _reload,
        builder: (context, list) {
          if (list.isEmpty) return const EmptyHint('config 目录为空');
          return Container(
            color: qlCardColor(context),
            child: RefreshIndicator(
              onRefresh: () async {
                setState(() {
                  _future = store.api.configFiles();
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
                  indent: 16,
                  endIndent: 16,
                  color: dark ? const Color(0xFF262A2F) : const Color(0xFFF0F1F3),
                ),
                itemBuilder: (c, i) {
                  final it = list[i];
                  final title =
                      (it['title'] ?? it['name'] ?? it['filename'] ?? '').toString();
                  final path = (it['key'] ?? it['path'] ?? title).toString();
                  return ListTile(
                    title: Text(title, style: const TextStyle(fontSize: 15)),
                    trailing: Icon(Icons.chevron_right,
                        size: 20, color: dark ? Colors.white38 : const Color(0xFFC5CAD1)),
                    onTap: () {
                      Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ConfigEditPage(path: path, title: title)));
                    },
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class ConfigEditPage extends StatefulWidget {
  final String path;
  final String title;
  const ConfigEditPage({super.key, required this.path, required this.title});
  @override
  State<ConfigEditPage> createState() => _ConfigEditPageState();
}

class _ConfigEditPageState extends State<ConfigEditPage> {
  final CodeHighlightingController _ctrl = CodeHighlightingController();
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final txt = await store.api.configContent(widget.path);
      if (!mounted) return;
      _ctrl.text = txt;
      setState(() {
        _loading = false;
        _dirty = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await store.api.configSave(widget.path, _ctrl.text);
      if (!mounted) return;
      setState(() => _dirty = false);
      toast(context, '已保存');
    } catch (e) {
      if (!mounted) return;
      toast(context, '保存失败: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _ctrl.text));
    if (!mounted) return;
    toast(context, '已复制');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: const TextStyle(fontSize: 16)),
            Text('${widget.path}${_dirty ? ' · 未保存' : ''}', style: const TextStyle(fontSize: 11)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '语法高亮',
            icon: Icon(_ctrl.highlight ? Icons.color_lens : Icons.color_lens_outlined),
            onPressed: () => setState(() => _ctrl.toggleHighlight()),
          ),
          IconButton(tooltip: '复制', icon: const Icon(Icons.copy), onPressed: _copy),
          IconButton(
            tooltip: '保存',
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            onPressed: (_saving || _loading || _error != null) ? null : _save,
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
              : TextField(
                  controller: _ctrl,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(12),
                  ),
                  onChanged: (_) {
                    if (!_dirty) setState(() => _dirty = true);
                  },
                ),
    );
  }
}
