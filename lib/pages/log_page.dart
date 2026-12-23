import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ql_api.dart';
import '../core/store.dart';
import '../core/ui.dart';

class LogPage extends StatefulWidget {
  const LogPage({super.key});
  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  late Future<List<dynamic>> _future;
  final Set<String> _collapsed = {};

  @override
  void initState() {
    super.initState();
    _future = store.api.logs();
  }

  void _reload() {
    setState(() {
      _future = store.api.logs();
    });
  }

  void _open(String dir, String file, String title) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => LogDetailPage(path: dir, file: file, title: title)));
  }

  List<Widget> _rows(List nodes, int depth, String parentDir) {
    final out = <Widget>[];
    for (final n in nodes) {
      if (n is String) {
        out.add(ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 12.0 + depth * 18, right: 10),
          leading: const Icon(Icons.description_outlined, size: 20),
          title: Text(n, overflow: TextOverflow.ellipsis),
          onTap: () => _open(parentDir, n, n),
        ));
        continue;
      }
      if (n is! Map) continue;
      final m = Map<String, dynamic>.from(n);
      final title = (m['title'] ?? m['name'] ?? '').toString();
      final key = (m['key'] ?? m['value'] ?? m['path'] ?? title).toString();
      final dir = (m['parent'] ?? m['path'] ?? parentDir).toString();
      final rawChildren = m['children'];
      final isDir =
          m['isDirectory'] == true || (rawChildren is List && rawChildren.isNotEmpty);
      final nodeKey = '$key@$depth';
      final open = !_collapsed.contains(nodeKey);
      out.add(ListTile(
        dense: true,
        contentPadding: EdgeInsets.only(left: 12.0 + depth * 18, right: 10),
        leading: Icon(
            isDir ? (open ? Icons.folder_open : Icons.folder) : Icons.description_outlined,
            size: 20),
        title: Text(title, overflow: TextOverflow.ellipsis),
        onTap: () {
          if (isDir) {
            setState(() {
              if (open) {
                _collapsed.add(nodeKey);
              } else {
                _collapsed.remove(nodeKey);
              }
            });
          } else {
            // 节点 key 通常是 "目录/文件名" 形式；拆成 path + file
            final idx = key.lastIndexOf('/');
            final d = idx < 0 ? dir : key.substring(0, idx);
            final f = idx < 0 ? key : key.substring(idx + 1);
            _open(d, f, title);
          }
        },
      ));
      if (isDir && open) out.addAll(_rows(rawChildren as List, depth + 1, key));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('任务日志'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _reload)],
      ),
      body: FutureView<List<dynamic>>(
        future: _future,
        onRetry: _reload,
        builder: (context, list) {
          final rows = _rows(list, 0, '');
          if (rows.isEmpty) return const EmptyHint('暂无日志文件');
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
    );
  }
}

/// 日志详情：走 /api/logs/detail 分片协议，支持 offset 增量跟随与 tail 模式。
class LogDetailPage extends StatefulWidget {
  final String path;
  final String file;
  final String title;
  const LogDetailPage({super.key, required this.path, required this.file, required this.title});
  @override
  State<LogDetailPage> createState() => _LogDetailPageState();
}

class _LogDetailPageState extends State<LogDetailPage> {
  final ScrollController _scroll = ScrollController();
  final StringBuffer _buf = StringBuffer();
  int _nextOffset = 0;
  int _total = 0;
  bool _follow = true;
  bool _loading = true;
  String? _error;
  Timer? _timer;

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
      final c = await store.api.logDetail(
          path: widget.path, file: widget.file, tail: true, limit: 200000);
      if (!mounted) return;
      _buf.clear();
      _buf.write(c.content);
      _nextOffset = c.nextOffset;
      _total = c.total;
      setState(() => _loading = false);
      if (_follow) _startTimer();
      _jumpBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _poll() async {
    if (_error != null) return;
    try {
      final c = await store.api.logDetail(
          path: widget.path,
          file: widget.file,
          offset: _nextOffset,
          tail: false,
          limit: 100000);
      if (!mounted) return;
      if (c.content.isNotEmpty) {
        _buf.write(c.content);
        _nextOffset = c.nextOffset;
        _total = c.total;
        setState(() {});
        _jumpBottom();
      }
    } catch (_) {
      // 轮询失败静默，下一次再试
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _jumpBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _buf.toString()));
    if (!mounted) return;
    toast(context, '已复制日志');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: _follow ? '暂停跟随' : '自动跟随',
            icon: Icon(_follow ? Icons.pause_circle_outline : Icons.play_circle_outline),
            onPressed: () {
              setState(() => _follow = !_follow);
              if (_follow) {
                _startTimer();
                _poll();
              } else {
                _stopTimer();
              }
            },
          ),
          IconButton(tooltip: '复制', icon: const Icon(Icons.copy), onPressed: _copy),
          IconButton(tooltip: '刷新', icon: const Icon(Icons.refresh), onPressed: _first),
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
                              '${widget.path.isEmpty ? '' : '${widget.path}/'}${widget.file} · 已读 $_total 字节'
                              '${_follow ? ' · 跟随中(3s)' : ''}',
                              style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
                              overflow: TextOverflow.ellipsis,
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
                          _buf.isEmpty ? '(空)' : _buf.toString(),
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
