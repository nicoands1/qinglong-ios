import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/store.dart';
import '../core/ui.dart';
import 'log_page.dart';

/// 单个任务的日志与运行实例：
/// 实时日志 `GET /api/crons/:id/log?offset=&limit=&tail=`
/// 历史日志 `GET /api/crons/:id/logs` → {filename, directory, time}
/// 运行实例 `GET /api/crons/:id/instances` · 停止 `POST /api/crons/:id/instances/:iid/stop`
class CronLogPage extends StatelessWidget {
  final String cronId;
  final String name;
  const CronLogPage({super.key, required this.cronId, required this.name});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(name, style: const TextStyle(fontSize: 16), overflow: TextOverflow.ellipsis),
          bottom: const TabBar(tabs: [
            Tab(text: '实时日志'),
            Tab(text: '历史日志'),
            Tab(text: '运行实例'),
          ]),
        ),
        body: TabBarView(children: [
          _LiveLogTab(cronId: cronId),
          _HistoryTab(cronId: cronId),
          _InstancesTab(cronId: cronId),
        ]),
      ),
    );
  }
}

class _LiveLogTab extends StatefulWidget {
  final String cronId;
  const _LiveLogTab({required this.cronId});
  @override
  State<_LiveLogTab> createState() => _LiveLogTabState();
}

class _LiveLogTabState extends State<_LiveLogTab> {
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
      final c = await store.api.cronLog(widget.cronId, tail: true, limit: 200000);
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
      final c = await store.api.cronLog(widget.cronId,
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

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _buf.toString()));
    if (!mounted) return;
    toast(context, '已复制日志');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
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
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '已读 $_total 字节${_follow ? ' · 跟随中(3s)' : ''}',
                  style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
                ),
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
              IconButton(tooltip: '复制', icon: const Icon(Icons.copy), onPressed: _copy),
              IconButton(tooltip: '重载', icon: const Icon(Icons.refresh), onPressed: _first),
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
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.45),
            ),
          ),
        ),
      ],
    );
  }
}

class _HistoryTab extends StatefulWidget {
  final String cronId;
  const _HistoryTab({required this.cronId});
  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = store.api.cronLogFiles(widget.cronId);
  }

  void _reload() {
    setState(() {
      _future = store.api.cronLogFiles(widget.cronId);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureView<List<Map<String, dynamic>>>(
      future: _future,
      onRetry: _reload,
      builder: (context, list) {
        if (list.isEmpty) return const EmptyHint('暂无历史日志');
        return ListView.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (c, i) {
            final m = list[i];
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
                    builder: (_) => LogDetailPage(path: dir, file: file, title: file)));
              },
            );
          },
        );
      },
    );
  }
}

class _InstancesTab extends StatefulWidget {
  final String cronId;
  const _InstancesTab({required this.cronId});
  @override
  State<_InstancesTab> createState() => _InstancesTabState();
}

class _InstancesTabState extends State<_InstancesTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = store.api.cronInstances(widget.cronId);
  }

  void _reload() {
    setState(() {
      _future = store.api.cronInstances(widget.cronId);
    });
  }

  bool _running(Map<String, dynamic> m) {
    final f = m['finished_at'];
    return f == null || '$f' == '0' || '$f' == 'null';
  }

  Future<void> _stop(Map<String, dynamic> m) async {
    try {
      await store.api.stopCronInstance(widget.cronId, '${m['id']}');
      if (!mounted) return;
      toast(context, '已发送停止指令');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureView<List<Map<String, dynamic>>>(
      future: _future,
      onRetry: _reload,
      builder: (context, list) {
        if (list.isEmpty) return const EmptyHint('暂无运行实例记录');
        return ListView.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (c, i) {
            final m = list[i];
            final running = _running(m);
            return ListTile(
              dense: true,
              leading: Icon(running ? Icons.play_circle : Icons.check_circle_outline,
                  color: running ? Colors.green : Colors.grey, size: 22),
              title: Text('实例 #${m['id']} · PID ${m['pid'] ?? '-'}',
                  style: const TextStyle(fontSize: 14)),
              subtitle: Text(
                '开始 ${fmtTime(m['started_at'])}'
                '${running ? '' : ' · 结束 ${fmtTime(m['finished_at'])}'}'
                '${m['exit_code'] != null ? ' · 退出码 ${m['exit_code']}' : ''}',
                style: const TextStyle(fontSize: 12),
              ),
              trailing: running
                  ? OutlinedButton(onPressed: () => _stop(m), child: const Text('停止'))
                  : null,
            );
          },
        );
      },
    );
  }
}
