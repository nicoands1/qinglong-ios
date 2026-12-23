import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/highlight.dart';
import '../core/store.dart';
import '../core/ui.dart';

/// 脚本管理：
/// 树 GET /api/scripts?path= · 读 GET /api/scripts/detail?path=&file=
/// 存 PUT /api/scripts {filename,path,content} · 新建/新建目录 POST /api/scripts
/// 重命名 PUT /api/scripts/rename · 删除 DELETE /api/scripts · 运行 PUT /api/scripts/run
class ScriptPage extends StatefulWidget {
  const ScriptPage({super.key});
  @override
  State<ScriptPage> createState() => _ScriptPageState();
}

class _ScriptPageState extends State<ScriptPage> {
  late Future<List<dynamic>> _future;
  final Set<String> _collapsed = {};

  @override
  void initState() {
    super.initState();
    _future = store.api.scripts();
  }

  void _reload() {
    setState(() {
      _future = store.api.scripts();
    });
  }

  static String _dirOf(String path) {
    final norm = path.replaceAll('\\', '/');
    final i = norm.lastIndexOf('/');
    return i < 0 ? '' : norm.substring(0, i);
  }

  static String _baseOf(String path) {
    final norm = path.replaceAll('\\', '/');
    final i = norm.lastIndexOf('/');
    return i < 0 ? norm : norm.substring(i + 1);
  }

  Future<String?> _ask(String title, String label, [String initial = '']) async {
    final ctrl = TextEditingController(text: initial);
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(c).pop(ctrl.text), child: const Text('确定')),
        ],
      ),
    );
    return r;
  }

  Future<void> _createFile([String dir = '']) async {
    final name = await _ask('新建文件', '文件名（如 demo.js）');
    if (name == null || name.trim().isEmpty) return;
    final target = dir.isEmpty ? name.trim() : '$dir/${name.trim()}';
    try {
      await store.api.saveScript(target, '', create: true);
      if (!mounted) return;
      toast(context, '已创建 $target');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '创建失败: $e');
    }
  }

  Future<void> _createDir([String dir = '']) async {
    final name = await _ask('新建目录', '目录名');
    if (name == null || name.trim().isEmpty) return;
    try {
      await store.api.scriptMkdir(dir, name.trim());
      if (!mounted) return;
      toast(context, '已创建目录 ${name.trim()}');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '创建失败: $e');
    }
  }

  Future<void> _rename(String path, bool isDir) async {
    final dir = _dirOf(path);
    final base = _baseOf(path);
    final name = await _ask(isDir ? '重命名目录' : '重命名文件', '新名称', base);
    if (name == null || name.trim().isEmpty || name.trim() == base) return;
    try {
      await store.api.scriptRename(dir, base, name.trim());
      if (!mounted) return;
      toast(context, '已重命名');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '失败: $e');
    }
  }

  Future<void> _delete(String path, bool isDir) async {
    final ok = await confirmDialog(context, isDir ? '确认删除目录' : '确认删除文件',
        '$path${isDir ? '\n目录内的脚本会一并删除，不可恢复' : ''}');
    if (!ok) return;
    try {
      await store.api
          .scriptDelete(_dirOf(path), _baseOf(path), type: isDir ? 'directory' : 'file');
      if (!mounted) return;
      toast(context, '已删除');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '失败: $e');
    }
  }

  Future<void> _run(String path) async {
    try {
      await store.api.runScript(path);
      if (!mounted) return;
      toast(context, '已触发运行');
    } catch (e) {
      if (!mounted) return;
      toast(context, '运行失败: $e');
    }
  }

  void _openFile(String path, String title) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ScriptEditPage(path: path, title: title)));
  }

  /// 上传脚本：选本地文件 → multipart POST /api/scripts（字段 filename / path / file）。
  Future<void> _upload() async {
    try {
      final res = await FilePicker.platform.pickFiles(withData: true);
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      if (bytes == null) {
        if (mounted) toast(context, '没拿到文件内容');
        return;
      }
      await store.api.scriptUpload('', f.name, bytes);
      if (!mounted) return;
      toast(context, '已上传 ${f.name}（${bytes.length} 字节）');
      _reload();
    } catch (e) {
      if (!mounted) return;
      toast(context, '上传失败: $e');
    }
  }

  Future<void> _nodeMenu(String path, String title, bool isDir) async {
    final dir = _dirOf(path);
    final act = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(path, style: const TextStyle(fontSize: 12))),
            if (!isDir)
              ListTile(
                leading: const Icon(Icons.play_arrow),
                title: const Text('运行脚本'),
                onTap: () => Navigator.of(c).pop('run'),
              ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('重命名'),
              onTap: () => Navigator.of(c).pop('rename'),
            ),
            if (isDir)
              ListTile(
                leading: const Icon(Icons.note_add_outlined),
                title: const Text('在此新建文件'),
                onTap: () => Navigator.of(c).pop('newfile'),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('删除'),
              onTap: () => Navigator.of(c).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || act == null) return;
    switch (act) {
      case 'run':
        _run(path);
        break;
      case 'rename':
        _rename(path, isDir);
        break;
      case 'newfile':
        _createFile(dir);
        break;
      case 'delete':
        _delete(path, isDir);
        break;
    }
  }

  List<Widget> _rows(List nodes, int depth) {
    final out = <Widget>[];
    for (final n in nodes) {
      if (n is! Map) continue;
      final m = Map<String, dynamic>.from(n);
      final title = (m['title'] ?? m['name'] ?? '').toString();
      final path = (m['key'] ?? m['value'] ?? m['path'] ?? title).toString();
      final rawChildren = m['children'];
      final isDir =
          m['isDirectory'] == true || (rawChildren is List && rawChildren.isNotEmpty);
      final key = '$path@$depth';
      final open = !_collapsed.contains(key);
      out.add(ListTile(
        dense: true,
        contentPadding: EdgeInsets.only(left: 12.0 + depth * 18, right: 10),
        leading: Icon(
          isDir ? (open ? Icons.folder_open : Icons.folder) : Icons.insert_drive_file_outlined,
          size: 20,
        ),
        title: Text(title, overflow: TextOverflow.ellipsis),
        onTap: () {
          if (isDir) {
            setState(() {
              if (open) {
                _collapsed.add(key);
              } else {
                _collapsed.remove(key);
              }
            });
          } else {
            _openFile(path, title);
          }
        },
        onLongPress: () => _nodeMenu(path, title, isDir),
      ));
      if (isDir && open) out.addAll(_rows(rawChildren as List, depth + 1));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text('点击文件查看/编辑 · 长按节点可重命名/删除/运行',
                    style: TextStyle(fontSize: 12)),
              ),
              IconButton(
                tooltip: '刷新',
                icon: const Icon(Icons.refresh),
                onPressed: _reload,
              ),
              PopupMenuButton<String>(
                tooltip: '更多',
                onSelected: (v) {
                  switch (v) {
                    case 'newfile':
                      _createFile('');
                      break;
                    case 'newdir':
                      _createDir('');
                      break;
                    case 'upload':
                      _upload();
                      break;
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'newfile', child: Text('新建文件')),
                  PopupMenuItem(value: 'newdir', child: Text('新建目录')),
                  PopupMenuItem(value: 'upload', child: Text('上传脚本')),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureView<List<dynamic>>(
            future: _future,
            onRetry: _reload,
            builder: (context, list) {
              final rows = _rows(list, 0);
              if (rows.isEmpty) return const EmptyHint('scripts 目录为空');
              return RefreshIndicator(
                onRefresh: () async {
                  _reload();
                  try {
                    await _future;
                  } catch (_) {}
                },
                child: ListView(children: rows),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ 代码编辑页

class ScriptEditPage extends StatefulWidget {
  final String path;
  final String title;
  const ScriptEditPage({super.key, required this.path, required this.title});
  @override
  State<ScriptEditPage> createState() => _ScriptEditPageState();
}

class _ScriptEditPageState extends State<ScriptEditPage> {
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
      final txt = await store.api.scriptContent(widget.path);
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

  String get _histKey => 'ql_script_hist_${widget.path}';

  Future<List<Map<String, dynamic>>> _loadHist() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_histKey);
      if (raw == null || raw.isEmpty) return [];
      final d = jsonDecode(raw);
      if (d is List) {
        return d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// 保存前把当前内容压进本地历史，最多保留 10 版。
  Future<void> _pushHist(String content) async {
    if (content.isEmpty) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final list = await _loadHist();
      if (list.isNotEmpty && (list.first['c'] ?? '').toString() == content) return;
      list.insert(0, {'t': DateTime.now().millisecondsSinceEpoch, 'c': content});
      while (list.length > 10) {
        list.removeLast();
      }
      await sp.setString(_histKey, jsonEncode(list));
    } catch (_) {}
  }

  Future<void> _showHistory() async {
    final list = await _loadHist();
    if (!mounted) return;
    if (list.isEmpty) {
      toast(context, '暂无本地历史版本（保存一次后才会记录）');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.6),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('本地历史版本（${list.length}/10）',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              for (var i = 0; i < list.length; i++)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.history, size: 20),
                  title: Text(fmtTime(list[i]['t']), style: const TextStyle(fontSize: 14)),
                  subtitle: Text('${(list[i]['c'] ?? '').toString().length} 字符',
                      style: const TextStyle(fontSize: 12)),
                  trailing: TextButton(
                    onPressed: () {
                      Navigator.of(c).pop();
                      if (!mounted) return;
                      setState(() {
                        _ctrl.text = (list[i]['c'] ?? '').toString();
                        _dirty = true;
                      });
                      toast(context, '已载入历史版本，点右上角保存写回面板');
                    },
                    child: const Text('恢复'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _pushHist(_ctrl.text);
      await store.api.saveScript(widget.path, _ctrl.text);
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

  Future<void> _run() async {
    try {
      await store.api.runScript(widget.path, content: _ctrl.text);
      if (!mounted) return;
      toast(context, '已触发运行（会把编辑器当前内容写入临时文件再执行）');
    } catch (e) {
      if (!mounted) return;
      toast(context, '运行失败: $e');
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _ctrl.text));
    if (!mounted) return;
    toast(context, '已复制脚本内容');
  }

  int get _lineCount {
    if (_ctrl.text.isEmpty) return 1;
    return '\n'.allMatches(_ctrl.text).length + 1;
  }

  String _dirOf(String p) {
    final n = p.replaceAll('\\', '/');
    final i = n.lastIndexOf('/');
    return i < 0 ? '' : n.substring(0, i);
  }

  String _baseOf(String p) {
    final n = p.replaceAll('\\', '/');
    final i = n.lastIndexOf('/');
    return i < 0 ? n : n.substring(i + 1);
  }

  /// 下载：POST /api/scripts/download 拿原始字节，落到 App 文档目录。
  Future<void> _download() async {
    try {
      final bytes = await store.api.scriptDownload(_dirOf(widget.path), _baseOf(widget.path));
      final dir = await getApplicationDocumentsDirectory();
      final out = File('${dir.path}/${_baseOf(widget.path)}');
      await out.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      toast(context, '已保存到 ${out.path}');
    } catch (e) {
      if (!mounted) return;
      toast(context, '下载失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: const TextStyle(fontSize: 16)),
            Text('${widget.path}${_dirty ? ' · 未保存' : ''} · $_lineCount 行',
                style: const TextStyle(fontSize: 11)),
          ],
        ),
        actions: [
          IconButton(tooltip: '运行', icon: const Icon(Icons.play_arrow), onPressed: _run),
          IconButton(
            tooltip: '保存',
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            onPressed: (_saving || _loading || _error != null) ? null : _save,
          ),
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (v) {
              switch (v) {
                case 'history':
                  _showHistory();
                  break;
                case 'copy':
                  _copy();
                  break;
                case 'download':
                  _download();
                  break;
                case 'hl':
                  setState(() => _ctrl.toggleHighlight());
                  break;
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'history', child: Text('本地历史版本')),
              const PopupMenuItem(value: 'copy', child: Text('复制全部内容')),
              const PopupMenuItem(value: 'download', child: Text('下载到本机')),
              PopupMenuItem(value: 'hl', child: Text(_ctrl.highlight ? '关闭语法高亮' : '开启语法高亮')),
            ],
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
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4),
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
