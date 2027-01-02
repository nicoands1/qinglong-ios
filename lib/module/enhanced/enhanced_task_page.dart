import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:qinglong_app/base/ql_app_bar.dart';
import 'package:qinglong_app/base/theme.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/utils/extension.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/intime_log/intime_log_page.dart';
import 'package:qinglong_app/module/enhanced/cron_helper.dart';
import 'package:qinglong_app/module/enhanced/qlx_style.dart';
import 'package:qinglong_app/module/enhanced/task_extra_store.dart';
import 'package:qinglong_app/module/enhanced/task_loader.dart';
import 'package:qinglong_app/module/enhanced/task_view_logic.dart';
import 'package:qinglong_app/module/enhanced/task_edit_page.dart';
import 'package:qinglong_app/module/enhanced/views_page.dart';

class EnhancedTaskPage extends ConsumerStatefulWidget {
  final bool loading;
  const EnhancedTaskPage({super.key, this.loading = false});

  @override
  EnhancedTaskPageState createState() => EnhancedTaskPageState();
}

class EnhancedTaskPageState extends ConsumerState<EnhancedTaskPage> {
  List<TaskBean> allTasks = [];
  List<SavedView> customViews = [];
  Map<String, String> notes = {};
  Map<String, String> localLabels = {};
  final Set<String> selected = {};
  Set<String> builtinIds = {};

  bool busy = false;
  bool _silentRefreshing = false;
  Timer? _statusTimer;
  final Set<String> _trackedRunning = {};
  final Set<String> _stopPending = {};
  bool _instancesSupported = true;
  int _instanceFailCount = 0;
  int _pollTicks = 0;
  String? errorMsg;
  bool editMode = false;
  int statusTab = 0;
  int showLimit = 30;
  String searchText = '';
  String activeViewId = '';
  String sortKey = 'default';
  bool sortDesc = false;

  final ScrollController _scrollCtrl = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();

  String get scope {
    final host = SingleAccountPageState.ofUserInfo(context).host ?? '';
    return host;
  }

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(() {
      if (_scrollCtrl.hasClients && _scrollCtrl.position.extentAfter < 500) {
        if (showLimit < allTasks.length) setState(() => showLimit += 30);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initData();
    });
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    await _loadLocal();
    await refreshTasks();
  }

  Future<void> _loadLocal() async {
    final s = scope;
    setState(() {
      customViews = TaskExtraStore.loadViews(s);
      notes = TaskExtraStore.loadNotes(s);
      localLabels = TaskExtraStore.loadLocalLabels(s);
      activeViewId = TaskExtraStore.activeViewId(s);
    });
  }

  Future<void> refreshTasks({bool silent = false}) async {
    if (silent) {
      if (_silentRefreshing || !mounted) return;
      _silentRefreshing = true;
    } else {
      if (busy || !mounted) return;
      setState(() {
        busy = true;
        errorMsg = null;
      });
    }
    try {
      final list = await loadAllTasks(SingleAccountPageState.ofApi(context));
      if (!mounted) return;
      setState(() {
        allTasks = list;
        // 重新同步已追踪的本地运行状态，避免全量接口延迟把刚启动的状态覆盖回空闲
        for (final t in allTasks) {
          final sid = t.sId ?? '${t.id}';
          if (_trackedRunning.contains(sid)) {
            t.status = 0;
          }
        }
        busy = false;
        _silentRefreshing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        _silentRefreshing = false;
        if (!silent) errorMsg = '加载失败: $e';
      });
    }
  }


  Future<void> move2Top() async {
    if (_scrollCtrl.hasClients) {
      await _scrollCtrl.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.linear);
    } else {
      await refreshTasks();
    }
  }

  SavedView? get activeView {
    if (activeViewId.isEmpty) return null;
    for (final v in [...customViews, ..._builtinsAndAuto()]) {
      if (v.id == activeViewId) return v;
    }
    return null;
  }

  List<SavedView> _builtinsAndAuto() => [...builtinViews(), ...autoLabelViews(allTasks, localLabels)];

  List<SavedView> get stripViews {
    final seen = <String>{};
    final out = <SavedView>[];
    for (final v in [...customViews.where((e) => !e.hidden), ..._builtinsAndAuto()]) {
      if (seen.add(v.id)) out.add(v);
    }
    return out;
  }

  void _selectView(String id) {
    setState(() {
      activeViewId = id;
      showLimit = 30;
    });
    TaskExtraStore.setActiveViewId(scope, id);
  }

  Future<void> _openAdd() async {
    final changed = await Navigator.of(context).push<bool>(CupertinoPageRoute(builder: (_) => EnhancedTaskEditPage(scope: scope)));
    if (changed == true) refreshTasks();
  }

  Future<void> _openEdit(TaskBean t) async {
    final changed = await Navigator.of(context).push<bool>(CupertinoPageRoute(builder: (_) => EnhancedTaskEditPage(task: t, scope: scope)));
    if (changed == true) refreshTasks();
  }

  void _openLog(TaskBean t) {
    final sid = t.sId ?? (t.id?.toString() ?? '');
    if (sid.isEmpty) return;
    Navigator.of(context)
        .push(CupertinoPageRoute(builder: (_) => InTimeLogPage(sid, true, t.name ?? '日志', command: t.command)))
        .then((_) {
      if (mounted) {
        setState(() {});
        refreshTasks();
      }
    });
  }

  Future<void> _doRun(TaskBean t) async {
    final api = SingleAccountPageState.ofApi(context);
    final sid = t.sId ?? '${t.id}';
    final ids = [sid];
    final st = taskStatusLabel(t);
    if (st == '运行中' || st == '排队中') {
      final prevStatus = t.status;
      setState(() {
        t.status = (t.isDisabled ?? 0) == 1 ? 2 : 1;
        _trackedRunning.remove(sid);
      });
      final r = await api.stopTasks(ids);
      (r.success ? '已下发停止指令' : (r.message ?? '停止失败')).toast();
      if (!r.success) {
        setState(() {
          t.status = prevStatus;
          _trackedRunning.add(sid);
        });
      }
      _startStatusPolling();
    } else {
      final prevStatus = t.status;
      // 乐观更新：点击后立刻显示运行中，并进入实例轮询确认真实运行状态
      setState(() {
        t.status = 0;
        _trackedRunning.add(sid);
      });
      final r = await api.startTasks(ids);
      (r.success ? '已下发运行指令' : (r.message ?? '运行失败')).toast();
      if (!r.success) {
        setState(() {
          t.status = prevStatus;
          _trackedRunning.remove(sid);
        });
      }
      _startStatusPolling();
    }
  }

  void _startStatusPolling() {
    _pollTicks = 0;
    _pollRunningStatus();
    _statusTimer ??= Timer.periodic(const Duration(seconds: 3), (_) => _pollRunningStatus());
  }

  Future<void> _pollRunningStatus() async {
    if (!mounted) {
      _statusTimer?.cancel();
      return;
    }
    _pollTicks++;

    // 每 30 秒或刚有任务结束时做一次全量静默刷新（更新最后运行时间、耗时等）
    if (_pollTicks == 1 || _pollTicks % 10 == 0) {
      await refreshTasks(silent: true);
      if (!mounted) return;
    }

    final api = SingleAccountPageState.ofApi(context);
    final candidates = <TaskBean>[];
    for (final t in allTasks) {
      final sid = t.sId ?? '${t.id}';
      final st = t.status ?? 1;
      if (_trackedRunning.contains(sid) || st == 0 || st == 3) {
        if (candidates.length < 20) candidates.add(t);
      }
    }

    bool needRefresh = false;
    if (!_instancesSupported) {
      if (_pollTicks % 2 == 0) await refreshTasks(silent: true);
    } else {
      for (final t in candidates) {
        final sid = t.sId ?? '${t.id}';
        try {
          final r = await api.cronInstances(sid).timeout(const Duration(seconds: 8));
          if (!r.success) {
            _instanceFailCount++;
            if (_instanceFailCount >= 3) _instancesSupported = false;
            continue;
          }
          final decoded = jsonDecode(r.bean ?? '[]');
          final list = decoded is List ? decoded.whereType<Map>().toList() : <Map>[];
          final active = list.any((m) => (m['status'] as num?)?.toInt() == 0);
          if (active) {
            if (t.status != 0) {
              t.status = 0;
              needRefresh = true;
            }
            _trackedRunning.add(sid);
          } else {
            // 无运行中实例：只有该任务曾被追踪且已下发运行超过 6 秒，才认定跑完，防止刚下发还没建实例被误清
            if (_trackedRunning.remove(sid)) {
              t.status = (t.isDisabled ?? 0) == 1 ? 2 : 1;
              needRefresh = true;
            }
          }
        } catch (_) {
          // 网络超时不立即改状态，交给 30 秒全量刷新兜底
        }
      }
    }

    // 给实例建立留出 6 秒宽限期后再清理空追踪
    if (needRefresh) {
      setState(() {});
      if (_pollTicks >= 3) await refreshTasks(silent: true);
    }
    if (mounted && _trackedRunning.isEmpty && !allTasks.any((t) => (t.status ?? 1) == 0 || (t.status ?? 1) == 3)) {
      _statusTimer?.cancel();
      _statusTimer = null;
    }
  }

  Future<void> _runIds(List<String> ids, String action) async {
    if (ids.isEmpty) {
      '请先选择任务'.toast();
      return;
    }
    final api = SingleAccountPageState.ofApi(context);
    HttpResponse<NullResponse>? r;
    switch (action) {
      case 'run':
        r = await api.startTasks(ids);
        break;
      case 'stop':
        r = await api.stopTasks(ids);
        break;
      case 'enable':
        r = await api.enableTask(ids);
        break;
      case 'disable':
        r = await api.disableTask(ids);
        break;
      case 'pin':
        r = await api.pinTask(ids);
        break;
      case 'del':
        final ok = await _confirm('确认删除选中的 ${ids.length} 个任务吗？');
        if (!ok) return;
        r = await api.delTask(ids);
        break;
    }
    if (r != null) {
      (r.success ? '已执行' : (r.message ?? '操作失败')).toast();
      setState(() {
        selected.clear();
        if (action == 'del') editMode = false;
      });
      refreshTasks();
    }
  }

  Future<bool> _confirm(String msg) async {
    return await showCupertinoDialog<bool>(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: const Text('提示'),
            content: Text(msg),
            actions: [
              CupertinoDialogAction(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
              CupertinoDialogAction(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('确定', style: TextStyle(color: Colors.red))),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _showMoreMenu() async {
    final options = stripViews;
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.62,
          child: Column(children: [
            const Padding(padding: EdgeInsets.all(14), child: Text('切换与管理视图', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Expanded(
              child: ListView(children: [
                ListTile(
                  leading: const Icon(Icons.grid_view_outlined, color: kQlxGreen),
                  title: const Text('全部任务'),
                  trailing: activeViewId.isEmpty ? const Icon(Icons.check, color: kQlxGreen) : null,
                  onTap: () => Navigator.of(ctx).pop('pick:'),
                ),
                ...options.map((v) => ListTile(
                      title: Text(v.name),
                      subtitle: Text(v.rules.isEmpty ? '内置视图' : '${v.rules.length} 条规则', style: const TextStyle(fontSize: 11)),
                      trailing: activeViewId == v.id ? const Icon(Icons.check, color: kQlxGreen) : null,
                      onTap: () => Navigator.of(ctx).pop('pick:${v.id}'),
                    )),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline, color: kQlxGreen),
                  title: const Text('新建视图'),
                  onTap: () => Navigator.of(ctx).pop('new'),
                ),
                ListTile(
                  leading: const Icon(Icons.tune_outlined),
                  title: const Text('管理视图（显示/隐藏/排序/编辑）'),
                  onTap: () => Navigator.of(ctx).pop('manage'),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action.startsWith('pick:')) {
      _selectView(action.substring(5));
    } else if (action == 'new') {
      final v = await Navigator.of(context).push<SavedView>(CupertinoPageRoute(builder: (_) => const ViewEditPage()));
      if (v != null) {
        customViews.add(v);
        await TaskExtraStore.saveViews(scope, customViews);
        setState(() {});
        _selectView(v.id);
      }
    } else if (action == 'manage') {
      final allCustomAndAuto = [...customViews];
      final res = await Navigator.of(context).push<List<SavedView>>(CupertinoPageRoute(builder: (_) => ViewsManagePage(views: allCustomAndAuto)));
      if (res != null) {
        customViews = res;
        await TaskExtraStore.saveViews(scope, res);
        setState(() {});
      }
    }
  }

  List<TaskBean> get _filtered => filterAndSortTasks(
        all: allTasks,
        view: activeView,
        statusTab: statusTab,
        search: searchText,
        sortKey: sortKey,
        sortDesc: sortDesc,
        notes: notes,
        localLabels: localLabels,
      );

  Color _statusColor(String s) {
    switch (s) {
      case '运行中':
        return const Color(0xFF0E9F5B);
      case '排队中':
        return const Color(0xFFD97706);
      case '已禁用':
        return const Color(0xFF9CA3AF);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  Widget _statusPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.bolt, size: 11, color: color),
        const SizedBox(width: 2),
        Text(text, style: TextStyle(fontSize: 10.5, color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _labelsWrap(List<String> labels) {
    const palette = [Color(0xFF2563EB), Color(0xFFD97706), Color(0xFF16A34A), Color(0xFFDC2626)];
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: labels.take(4).map((l) {
        final c = palette[l.hashCode.abs() % palette.length];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
          child: Text(l, style: TextStyle(fontSize: 10, color: c)),
        );
      }).toList(),
    );
  }

  Widget _buildCard(TaskBean t) {
    final themeColor = ref.watch(themeProvider).themeColor;
    final st = taskStatusLabel(t);
    final isRunning = st == '运行中' || st == '排队中';
    final sid = t.sId ?? '${t.id}';
    final note = notes[taskKeyOf(t)] ?? '';
    final labels = effectiveLabels(t, localLabels);

    final card = Container(
      decoration: BoxDecoration(
        color: themeColor.settingBgColor(),
        borderRadius: BorderRadius.circular(10),
      ),
      child: InkWell(
        onTap: () {
          if (editMode) {
            setState(() {
              if (selected.contains(sid)) {
                selected.remove(sid);
              } else {
                selected.add(sid);
              }
            });
          } else {
            _openEdit(t);
          }
        },
        onLongPress: () {
          setState(() {
            editMode = true;
            selected.add(sid);
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (editMode)
              Padding(
                padding: const EdgeInsets.only(right: 8, top: 8),
                child: Icon(selected.contains(sid) ? Icons.check_circle : Icons.radio_button_unchecked, size: 20, color: selected.contains(sid) ? kQlxGreen : Colors.grey),
              ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(t.name ?? '', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: themeColor.titleColor()), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if ((t.isPinned ?? 0) == 1) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.push_pin, size: 13, color: Color(0xFFD97706))),
                  const SizedBox(width: 6),
                  _statusPill(st, _statusColor(st)),
                  const Spacer(),
                  Text(_timeLine(t), style: TextStyle(fontSize: 11, color: themeColor.descColor())),
                ]),
                const SizedBox(height: 4),
                Text(t.schedule ?? '', style: TextStyle(fontSize: 13, color: themeColor.titleColor())),
                const SizedBox(height: 3),
                Text(t.command ?? '', style: TextStyle(fontSize: 12.5, color: themeColor.descColor()), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (labels.isNotEmpty || note.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                    if (labels.isNotEmpty) _labelsWrap(labels),
                    if (note.isNotEmpty) Text(note, style: TextStyle(fontSize: 11, color: themeColor.hintColor()), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ],
                const SizedBox(height: 4),
                Text('下次 ${nextLabelForTask(t)}', style: TextStyle(fontSize: 11, color: themeColor.hintColor())),
                if (taskSchedulesOf(t).length > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${taskSchedulesOf(t).length} 条定时：${taskSchedulesOf(t).join(' / ')}', style: TextStyle(fontSize: 10.5, color: themeColor.hintColor())),
                  ),
              ]),
            ),
            const SizedBox(width: 8),
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => _doRun(t),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), minimumSize: Size.zero, foregroundColor: isRunning ? Colors.redAccent : kQlxGreen),
                icon: Icon(isRunning ? Icons.stop : Icons.play_arrow, size: 16),
                label: Text(isRunning ? '停止' : '运行', style: const TextStyle(fontSize: 13)),
              ),
            ]),
          ]),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Slidable(
        enabled: !editMode,
        key: ValueKey('task_$sid'),
        endActionPane: ActionPane(
          motion: const StretchMotion(),
          extentRatio: 0.72,
          children: [
            SlidableAction(
              backgroundColor: const Color(0xFF5D5E70),
              label: '编辑',
              icon: Icons.edit_outlined,
              onPressed: (_) => _openEdit(t),
            ),
            SlidableAction(
              backgroundColor: const Color(0xFFD97706),
              label: (t.isPinned ?? 0) == 0 ? '置顶' : '取消',
              icon: Icons.push_pin_outlined,
              onPressed: (_) => _runIds([sid], 'pin'),
            ),
            SlidableAction(
              backgroundColor: const Color(0xFF8B5CF6),
              label: (t.isDisabled ?? 0) == 1 ? '启用' : '禁用',
              icon: Icons.power_settings_new,
              onPressed: (_) => _runIds([sid], (t.isDisabled ?? 0) == 1 ? 'enable' : 'disable'),
            ),
            SlidableAction(
              backgroundColor: const Color(0xFFEF4444),
              label: '删除',
              icon: Icons.delete_outline,
              onPressed: (_) => _runIds([sid], 'del'),
            ),
          ],
        ),
        startActionPane: ActionPane(
          motion: const StretchMotion(),
          extentRatio: 0.42,
          dismissible: DismissiblePane(
            dismissThreshold: 0.72,
            onDismissed: () {
              _openLog(t);
            },
          ),
          children: [
            SlidableAction(
              backgroundColor: isRunning ? const Color(0xFFD25535) : const Color(0xFF16A34A),
              label: isRunning ? '停止' : '运行',
              icon: isRunning ? Icons.stop_circle_outlined : Icons.play_circle_outline,
              onPressed: (_) => _doRun(t),
            ),
            SlidableAction(
              backgroundColor: const Color(0xFF606467),
              label: '日志',
              icon: Icons.format_list_bulleted,
              onPressed: (_) => _openLog(t),
            ),
          ],
        ),
        child: card,
      ),
    );
  }

  String _timeLine(TaskBean t) {
    final int ms = epochToMs(t.lastExecutionTime ?? 0);
    if (ms == 0) return '未运行';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    final mo = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '$mo-$dd $hh:$mm';
  }


  @override
  Widget build(BuildContext context) {
    final themeColor = ref.watch(themeProvider).themeColor;
    final list = _filtered;
    final strip = stripViews;

    return Scaffold(
      backgroundColor: themeColor.bg2Color(),
      appBar: QlAppBar(
        title: editMode && selected.isNotEmpty ? '已选 ${selected.length} 项' : '定时任务',
        canBack: false,
        backWidget: CupertinoButton(
          onPressed: () => setState(() {
            editMode = !editMode;
            if (!editMode) selected.clear();
          }),
          child: Text(editMode ? '完成' : '编辑', style: const TextStyle(color: kQlxGreen, fontSize: 15)),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh, size: 20, color: kQlxGreen), onPressed: refreshTasks),
          IconButton(icon: const Icon(Icons.add, color: kQlxGreen), onPressed: _openAdd),
        ],
      ),
      bottomNavigationBar: editMode ? _buildBatchBar(themeColor) : null,
      body: Column(children: [
        // 视图横滑条 + 更多
        Container(
          color: themeColor.settingBgColor(),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            Expanded(
              child: SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () => _selectView(''),
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: activeViewId.isEmpty ? kQlxGreen : Colors.transparent, width: 2)),
                          ),
                          child: Text('全部任务', style: TextStyle(fontSize: 14, color: activeViewId.isEmpty ? kQlxGreen : themeColor.titleColor(), fontWeight: activeViewId.isEmpty ? FontWeight.w700 : FontWeight.normal)),
                        ),
                      ),
                    ),
                    ...strip.map((v) {
                      final on = v.id == activeViewId;
                      return Padding(
                        padding: const EdgeInsets.only(right: 18),
                        child: InkWell(
                          onTap: () => _selectView(v.id),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? kQlxGreen : Colors.transparent, width: 2))),
                            child: Text(v.name, style: TextStyle(fontSize: 14, color: on ? kQlxGreen : themeColor.titleColor(), fontWeight: on ? FontWeight.w600 : FontWeight.normal)),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            InkWell(
              onTap: _showMoreMenu,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('更多', style: TextStyle(fontSize: 14)),
                  Icon(Icons.keyboard_arrow_down, size: 18),
                ]),
              ),
            ),
          ]),
        ),
        // 搜索 + 排序
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => searchText = v),
                decoration: InputDecoration(
                  hintText: '搜索任务或命令',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20, color: Colors.grey),
                  filled: true,
                  fillColor: themeColor.searchBgColor(),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => showTaskSortSheet(context, currentKey: sortKey, currentDesc: sortDesc, onSelected: (s) => setState(() {
                    sortKey = s.key;
                    sortDesc = s.desc;
                    activeViewId = '';
                    showLimit = 30;
                  })),
              icon: const Icon(Icons.sort, size: 18, color: kQlxGreen),
              label: const Text('排序', style: TextStyle(color: kQlxGreen)),
            ),
          ]),
        ),
        // 状态分段
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Container(
            height: 36,
            decoration: BoxDecoration(color: themeColor.segmentedUnCheckBg(), borderRadius: BorderRadius.circular(10)),
            child: Row(
              children: List.generate(4, (i) {
                const names = ['全部', '运行中', '空闲中', '已禁用'];
                final on = statusTab == i;
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => statusTab = i),
                    child: Container(
                      alignment: Alignment.center,
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(color: on ? themeColor.settingBgColor() : Colors.transparent, borderRadius: BorderRadius.circular(8)),
                      child: Text(names[i], style: TextStyle(fontSize: 13, color: on ? themeColor.titleColor() : themeColor.descColor(), fontWeight: on ? FontWeight.w600 : FontWeight.normal)),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('左滑管理任务'),
            Text('右滑运行与日志（滑到底直接看日志）→', style: TextStyle(fontSize: 11, color: kQlxGreen)),
          ]),
        ),
        Expanded(
          child: SlidableAutoCloseBehavior(
            child: RefreshIndicator(
              onRefresh: refreshTasks,
              child: list.isEmpty && busy
                  ? const Center(child: CircularProgressIndicator(color: kQlxGreen))
                  : list.isEmpty
                      ? ListView(children: [
                          const SizedBox(height: 120),
                          Center(child: Text(errorMsg ?? (allTasks.isEmpty ? '暂无任务，点右上角 + 新建' : '没有符合条件的任务'), style: const TextStyle(color: Colors.grey))),
                        ])
                      : ListView.builder(
                          controller: _scrollCtrl,
                          itemCount: list.length > showLimit ? showLimit + 1 : list.length,
                          itemBuilder: (context, i) {
                            if (i >= showLimit) {
                              return Center(child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: TextButton(onPressed: () => setState(() => showLimit += 30), child: Text('加载更多（${list.length}）')),
                              ));
                            }
                            return _buildCard(list[i]);
                          },
                        ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildBatchBar(dynamic themeColor) {
    final ids = selected.toList();
    return Container(
      color: themeColor.settingBgColor(),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [
          TextButton(onPressed: () {
            final all = _filtered;
            setState(() {
              if (selected.length == all.length) {
                selected.clear();
              } else {
                selected.addAll(all.map((e) => e.sId ?? '${e.id}'));
              }
            });
          }, child: const Text('全选')),
          TextButton(onPressed: () => _runIds(ids, 'run'), child: const Text('运行', style: TextStyle(color: kQlxGreen))),
          TextButton(onPressed: () => _runIds(ids, 'stop'), child: const Text('停止')),
          TextButton(onPressed: () => _runIds(ids, 'enable'), child: const Text('启用')),
          TextButton(onPressed: () => _runIds(ids, 'disable'), child: const Text('禁用')),
          TextButton(onPressed: () => _runIds(ids, 'pin'), child: const Text('置顶')),
          TextButton(onPressed: () => _runIds(ids, 'del'), child: const Text('删除', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }
}
