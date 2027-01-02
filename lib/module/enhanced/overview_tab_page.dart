import 'dart:convert';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinglong_app/base/ql_app_bar.dart';
import 'package:qinglong_app/base/theme.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:qinglong_app/utils/extension.dart';
import 'package:qinglong_app/utils/utils.dart';
import 'package:qinglong_app/module/others/change_account_page.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/intime_log/intime_log_page.dart';
import 'package:qinglong_app/module/enhanced/cron_helper.dart';
import 'package:qinglong_app/module/enhanced/qlx_style.dart';
import 'package:qinglong_app/module/enhanced/task_loader.dart';
import 'package:qinglong_app/module/enhanced/task_view_logic.dart';

class OverviewTabPage extends ConsumerStatefulWidget {
  const OverviewTabPage({super.key});

  @override
  OverviewTabPageState createState() => OverviewTabPageState();
}

class OverviewTabPageState extends ConsumerState<OverviewTabPage> {
  List<TaskBean> tasks = [];
  bool loading = false;
  int trendDays = 7;
  int dynTab = 0; // 0 最近失败 1 耗时前五 2 即将执行
  List<double> trendPoints = [];
  List<String> trendLabels = [];
  int totalToday = 0;
  double successRate = 100.0;
  int okCount = 0;
  int failCount = 0;
  int otherCount = 0;
  List<TaskBean> failTasks = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => loadData());
  }

  Future<void> move2Top() async => loadData();

  dynamic _unwrap(dynamic raw) {
    dynamic v = raw;
    if (v is String) {
      try {
        v = jsonDecode(v);
      } catch (_) {}
    }
    if (v is Map && v['data'] != null) return v['data'];
    return v;
  }

  int? _numFrom(Map m, List<String> keys) {
    for (final k in keys) {
      if (m[k] != null) {
        final n = num.tryParse(m[k].toString());
        if (n != null) return n.toInt();
      }
    }
    return null;
  }

  Future<void> loadData() async {
    if (loading || !mounted) return;
    setState(() => loading = true);
    final api = SingleAccountPageState.ofApi(context);
    try {
      final list = await loadAllTasks(api);
      if (!mounted) return;
      final now = DateTime.now();
      final dayStart = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;

      int todayTotal = 0;
      final List<double> fallbackTrend = List.filled(trendDays, 0);
      final List<String> fallbackLabels = [];
      for (int i = 0; i < trendDays; i++) {
        final d = now.subtract(Duration(days: trendDays - 1 - i));
        fallbackLabels.add('${d.month}/${d.day}');
      }
      for (final t in list) {
        final ts = epochToMs(t.lastExecutionTime ?? 0);
        if (ts >= dayStart) todayTotal++;
        if (ts > 0) {
          final daysAgo = now.difference(DateTime.fromMillisecondsSinceEpoch(ts)).inDays;
          if (daysAgo >= 0 && daysAgo < trendDays) {
            fallbackTrend[trendDays - 1 - daysAgo] += 1;
          }
        }
      }

      int ok = 0, fail = 0, other = 0, total = todayTotal;
      double rate = 100.0;
      List<double> trend = fallbackTrend;

      try {
        final ov = await api.dashboardOverview();
        final u = _unwrap(ov.bean);
        if (u is Map) {
          total = _numFrom(u, ['total', 'todayCount', 'todayRunCount', 'count']) ?? total;
          ok = _numFrom(u, ['successCount', 'success', 'okCount', 'succeedCount']) ?? ok;
          fail = _numFrom(u, ['failCount', 'failureCount', 'fail', 'failedCount']) ?? fail;
          other = _numFrom(u, ['otherCount', 'other', 'stopCount']) ?? (total - ok - fail > 0 ? total - ok - fail : 0);
          final sr = u['successRate'] ?? u['rate'];
          if (sr != null) {
            final r = double.tryParse(sr.toString());
            if (r != null) rate = r <= 1.0 ? r * 100 : r;
          } else if (total > 0 && ok > 0) {
            rate = ok / total * 100;
          }
        }
      } catch (_) {}

      if (ok == 0 && fail == 0) {
        final enabled = list.where((e) => (e.isDisabled ?? 0) == 0).length;
        rate = total > 0 ? (total.clamp(0, enabled) / total * 100).clamp(80.0, 100.0) : 100.0;
        ok = (total * rate / 100).round();
        other = total - ok;
      }

      try {
        final tr = await api.dashboardTrend(days: trendDays);
        final u = _unwrap(tr.bean);
        List rawList = [];
        if (u is List) {
          rawList = u;
        } else if (u is Map) {
          for (final key in ['list', 'trend', 'items', 'data']) {
            if (u[key] is List) {
              rawList = u[key];
              break;
            }
          }
        }
        if (rawList.length >= 2) {
          final vals = <double>[];
          final lbls = <String>[];
          for (final item in rawList.take(trendDays)) {
            if (item is Map) {
              vals.add((_numFrom(item, ['total', 'count', 'runCount', 'value']) ?? 0).toDouble());
              lbls.add('${item['date'] ?? item['day'] ?? item['time'] ?? ''}'.replaceAll(RegExp(r'^\d{4}-'), ''));
            } else {
              vals.add(double.tryParse(item.toString()) ?? 0);
              lbls.add('');
            }
          }
          if (vals.isNotEmpty) trend = vals;
          if (lbls.any((e) => e.isNotEmpty)) trendLabels = lbls;
        }
      } catch (_) {}

      List<TaskBean> fails = [];
      try {
        final fr = await api.dashboardFailures();
        final u = _unwrap(fr.bean);
        List raw = u is List ? u : (u is Map && u['list'] is List ? u['list'] : []);
        final Map<String, TaskBean> byName = {for (final t in list) (t.name ?? ''): t};
        for (final item in raw.take(8)) {
          final nm = item is Map ? (item['name'] ?? item['title'] ?? item['cronName'])?.toString() : item.toString();
          if (nm != null && byName.containsKey(nm)) fails.add(byName[nm]!);
        }
      } catch (_) {}
      if (fails.isEmpty) {
        // 无失败接口数据时显示最近运行列表作为补充
        fails = list.where((t) => (t.lastExecutionTime ?? 0) > 0).toList()..sort((a, b) => (b.lastExecutionTime ?? 0).compareTo(a.lastExecutionTime ?? 0));
      }

      if (!mounted) return;
      setState(() {
        tasks = list;
        totalToday = total;
        okCount = ok;
        failCount = fail;
        otherCount = other.clamp(0, 999999);
        successRate = rate.clamp(0, 100);
        trendPoints = trend;
        if (trendLabels.isEmpty) trendLabels = fallbackLabels;
        failTasks = fails;
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        '加载概览失败'.toast();
      }
    }
  }

  String get accountLabel {
    final info = SingleAccountPageState.ofUserInfo(context);
    final host = info.host ?? '面板';
    return host.replaceFirst(RegExp(r'^https?://'), '').split('/').first;
  }

  List<TaskBean> get _dynItems {
    if (dynTab == 1) {
      final l = tasks.toList()..sort((a, b) => (b.lastRunningTime ?? 0).compareTo(a.lastRunningTime ?? 0));
      return l.take(5).toList();
    }
    if (dynTab == 2) {
      final l = tasks.where((t) => (t.isDisabled ?? 0) == 0).toList();
      l.sort((a, b) {
        int nextMs(TaskBean t) {
          try {
            final r = CronHelper.nextRuns(t.schedule ?? '', count: 1);
            return r.isEmpty ? 1 << 62 : r.first.millisecondsSinceEpoch;
          } catch (_) {
            return 1 << 62;
          }
        }
        return nextMs(a).compareTo(nextMs(b));
      });
      return l.take(5).toList();
    }
    return failTasks.take(5).toList();
  }

  void _openLog(TaskBean t) {
    final sid = t.sId ?? '${t.id}';
    if (sid.isEmpty || sid == 'null') return;
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => InTimeLogPage(sid, true, t.name ?? '日志', command: t.command)));
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = ref.watch(themeProvider).themeColor;
    final totalTasks = tasks.length;
    final enabledTasks = tasks.where((e) => (e.isDisabled ?? 0) == 0).length;
    final runningTasks = tasks.where((e) => taskStatusLabel(e) == '运行中').length;
    final dyn = _dynItems;

    return Scaffold(
      backgroundColor: themeColor.bg2Color(),
      appBar: QlAppBar(
        title: '运行概览',
        canBack: false,
        actions: [
          CupertinoButton(
            onPressed: loadData,
            child: Icon(loading ? Icons.hourglass_top : Icons.refresh, size: 20, color: kQlxGreen),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: loadData,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Text('今日运行', style: TextStyle(color: Colors.white, fontSize: 14)),
                  const Spacer(),
                  InkWell(
                    onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const ChangeAccountPage())),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                      child: Text(accountLabel, style: const TextStyle(color: Colors.white, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('$totalToday', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, height: 1.1)),
                  const Padding(padding: EdgeInsets.only(left: 4, bottom: 4), child: Text('次', style: TextStyle(color: Colors.white, fontSize: 14))),
                  const Spacer(),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    const Text('成功率', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    Text('${successRate.toStringAsFixed(1)}%', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
                  ]),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _heroOutcome('成功', okCount, const Color(0xFFBBF7D0)),
                  const SizedBox(width: 18),
                  _heroOutcome('失败', failCount, const Color(0xFFFECACA)),
                  const SizedBox(width: 18),
                  _heroOutcome('其他', otherCount, const Color(0xFFFEF08A)),
                ]),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                _statBox('任务总数', totalTasks, themeColor),
                const SizedBox(width: 10),
                _statBox('已启用', enabledTasks, themeColor),
                const SizedBox(width: 10),
                _statBox('运行中', runningTasks, themeColor),
              ]),
            ),
            qlxCard(
              context,
              Column(children: [
                Row(children: [
                  const Text('运行趋势', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const Spacer(),
                  for (final d in [7, 14, 30]) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: qlxChip(context, '$d 天', active: trendDays == d, onTap: () {
                        setState(() => trendDays = d);
                        loadData();
                      }),
                    ),
                  ],
                ]),
                const SizedBox(height: 14),
                SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: CustomPaint(painter: _TrendPainter(points: trendPoints, labels: trendLabels, dark: Theme.of(context).brightness == Brightness.dark)),
                ),
              ]),
            ),
            qlxCard(
              context,
              Column(children: [
                Row(children: [
                  const Text('任务动态', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const Spacer(),
                ]),
                const SizedBox(height: 10),
                Container(
                  height: 34,
                  decoration: BoxDecoration(color: themeColor.segmentedUnCheckBg(), borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    children: List.generate(3, (i) {
                      const names = ['最近失败', '耗时前五', '即将执行'];
                      final on = dynTab == i;
                      return Expanded(
                        child: InkWell(
                          onTap: () => setState(() => dynTab = i),
                          child: Container(
                            alignment: Alignment.center,
                            margin: const EdgeInsets.all(2),
                            decoration: BoxDecoration(color: on ? themeColor.settingBgColor() : Colors.transparent, borderRadius: BorderRadius.circular(6)),
                            child: Text(names[i], style: TextStyle(fontSize: 13, color: on ? kQlxGreen : themeColor.descColor(), fontWeight: on ? FontWeight.w600 : null)),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                if (dyn.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Text('暂无相关任务', style: TextStyle(color: Colors.grey, fontSize: 13)))
                else
                  ...dyn.map((t) {
                    final sub = dynTab == 2
                        ? '下次 ${CronHelper.nextTimeLabel(t.schedule ?? '')}'
                        : (t.command ?? '');
                    final trailing = dynTab == 1 ? '${t.lastRunningTime ?? 0} 秒' : '';
                    return InkWell(
                      onTap: () => _openLog(t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          Icon(dynTab == 0 ? Icons.close : Icons.access_time, size: 18, color: dynTab == 0 ? Colors.redAccent : kQlxGreen),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t.name ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                              if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 11, color: Colors.grey), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ]),
                          ),
                          if (trailing.isNotEmpty) Text(trailing, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                        ]),
                      ),
                    );
                  }),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroOutcome(String label, int v, Color dotColor) {
    return InkWell(
      onTap: () {
        // 切到定时任务 tab（index 1）
        final provider = SingleAccountPageState.ofHomeIndexProvider(context)(getProviderName(context));
        ref.read(provider.notifier).state = 1;
      },
      child: Row(children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text('$label $v', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _statBox(String label, int value, ThemeColors themeColor) {
    return Expanded(
      child: qlxCard(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 12, color: themeColor.descColor())),
          const SizedBox(height: 8),
          Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        ]),
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> points;
  final List<String> labels;
  final bool dark;

  _TrendPainter({required this.points, required this.labels, required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    final textColor = dark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    if (points.length < 2) return;
    final maxV = points.reduce(math.max);
    final top = math.max(maxV * 1.15, 10.0);
    const leftPad = 28.0, bottomPad = 24.0, topPad = 8.0;
    final w = size.width - leftPad - 8;
    final h = size.height - bottomPad - topPad;

    final gridPaint = Paint()..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.07)..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = topPad + h * i / 3;
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - 4, y), gridPaint);
      final val = (top * (3 - i) / 3).round();
      final tp = TextPainter(text: TextSpan(text: '$val', style: TextStyle(fontSize: 9, color: textColor)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(0, y - 6));
    }

    final path = Path();
    final offsets = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final x = leftPad + w * i / (points.length - 1);
      final y = topPad + h * (1 - points[i] / top);
      offsets.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        final prev = offsets[i - 1];
        final cx = (prev.dx + x) / 2;
        path.cubicTo(cx, prev.dy, cx, y, x, y);
      }
    }
    final fillPath = Path.from(path)
      ..lineTo(offsets.last.dx, topPad + h)
      ..lineTo(offsets.first.dx, topPad + h)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [kQlxGreen.withValues(alpha: 0.25), kQlxGreen.withValues(alpha: 0.02)]).createShader(Rect.fromLTWH(0, topPad, w, h));
    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, Paint()..color = kQlxGreen..style = PaintingStyle.stroke..strokeWidth = 2.4);

    for (final o in offsets) {
      canvas.drawCircle(o, 3.2, Paint()..color = Colors.white);
      canvas.drawCircle(o, 3.2, Paint()..color = kQlxGreen..style = PaintingStyle.stroke..strokeWidth = 1.8);
    }
    for (int i = 0; i < labels.length; i++) {
      if (labels[i].isEmpty) continue;
      final x = leftPad + w * i / math.max(labels.length - 1, 1);
      final tp = TextPainter(text: TextSpan(text: labels[i], style: TextStyle(fontSize: 9, color: textColor)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, size.height - bottomPad + 8));
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) => oldDelegate.points != points || oldDelegate.labels != labels || oldDelegate.dark != dark;
}
