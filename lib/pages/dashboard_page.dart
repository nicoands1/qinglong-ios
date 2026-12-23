import 'package:flutter/material.dart';

import '../core/ql_api.dart';
import '../core/store.dart';
import '../core/ui.dart';

class DashData {
  final String version;
  final int envs;
  final int crons;
  final int subs;
  final int scripts;
  final String user;

  const DashData({
    required this.version,
    required this.envs,
    required this.crons,
    required this.subs,
    required this.scripts,
    required this.user,
  });
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<DashData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  int _countFiles(List nodes) {
    var n = 0;
    for (final x in nodes) {
      if (x is! Map) continue;
      final ch = x['children'];
      if (ch is List && ch.isNotEmpty) {
        n += _countFiles(ch);
      } else {
        n += 1;
      }
    }
    return n;
  }

  Future<DashData> _load() async {
    final api = store.api;
    final sys = await api.system();
    final envs = await api.paged('/api/envs', size: 1);
    final crons = await api.paged('/api/crons', size: 1);
    var subsTotal = 0;
    try {
      final s = await api.paged('/api/subscriptions', size: 1);
      subsTotal = s['total'] as int;
    } catch (_) {}
    var scriptCount = 0;
    try {
      scriptCount = _countFiles(await api.scripts());
    } catch (_) {}
    var user = store.account?.username ?? '';
    try {
      final u = await api.user();
      final un = (u['username'] ?? '').toString();
      if (un.isNotEmpty) user = un;
    } catch (_) {}
    return DashData(
      version: (sys['version'] ?? '-').toString(),
      envs: envs['total'] as int,
      crons: crons['total'] as int,
      subs: subsTotal,
      scripts: scriptCount,
      user: user,
    );
  }

  Widget _stat(BuildContext context, String label, int value, IconData icon) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  Text(label, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        try {
          await _future;
        } catch (_) {}
      },
      child: FutureView<DashData>(
        future: _future,
        onRetry: _reload,
        builder: (context, d) {
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.dns, color: cs.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              store.account?.name ?? '',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text('地址: ${store.account?.url ?? ''}'),
                      const SizedBox(height: 4),
                      Text('账号: ${d.user}'),
                      const SizedBox(height: 4),
                      Text('面板版本: ${d.version}'),
                      if (!QlApi.versionAtLeast(d.version, '2.22'))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '面板低于 2.22：部分接口（脚本树、日志分片、依赖重装）形态不同，可能报错；建议先升级面板到 v2.22+（当前最新 v2.25.0）。',
                            style: TextStyle(fontSize: 12, color: cs.error, height: 1.4),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.9,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  _stat(context, '定时任务', d.crons, Icons.schedule),
                  _stat(context, '环境变量', d.envs, Icons.tune),
                  _stat(context, '订阅', d.subs, Icons.rss_feed),
                  _stat(context, '脚本', d.scripts, Icons.code),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('说明',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(
                        '· 下拉刷新本页数据；点顶部标题或右上角图标可切换 / 添加面板（数量不限）。\n'
                        '· 变量页支持全选、批量启禁用、删除、导出到剪贴板与导入。\n'
                        '· 任务页长按进入多选，支持批量运行 / 停止 / 启禁用 / 删除。\n'
                        '· 新增 / 编辑任务内置 6 位 cron 生成器，不再依赖外部链接。\n'
                        '· 更多页可导出整机账号为 JSON、导入恢复，不依赖 iCloud。',
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: Theme.of(context).hintColor),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
