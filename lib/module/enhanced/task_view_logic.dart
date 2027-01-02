import 'dart:convert';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'cron_helper.dart';

class ViewRule {
  String prop;
  String op;
  String value;

  ViewRule({this.prop = 'name', this.op = 'contains', this.value = ''});

  Map<String, dynamic> toJson() => {'prop': prop, 'op': op, 'value': value};

  factory ViewRule.fromJson(Map<String, dynamic> j) => ViewRule(
        prop: (j['prop'] ?? 'name').toString(),
        op: (j['op'] ?? 'contains').toString(),
        value: (j['value'] ?? '').toString(),
      );
}

class ViewSort {
  String key;
  bool desc;

  ViewSort({this.key = 'time', this.desc = false});

  Map<String, dynamic> toJson() => {'key': key, 'desc': desc};

  factory ViewSort.fromJson(Map<String, dynamic> j) =>
      ViewSort(key: (j['key'] ?? 'time').toString(), desc: j['desc'] == true);
}

class SavedView {
  String id;
  String name;
  bool hidden;
  bool builtin;
  String relation; // all / any
  List<ViewRule> rules;
  List<ViewSort> sorts;

  SavedView({
    required this.id,
    required this.name,
    this.hidden = false,
    this.builtin = false,
    this.relation = 'all',
    List<ViewRule>? rules,
    List<ViewSort>? sorts,
  })  : rules = rules ?? [],
        sorts = sorts ?? [];

  SavedView copy() => SavedView(
        id: id,
        name: name,
        hidden: hidden,
        builtin: builtin,
        relation: relation,
        rules: rules.map((r) => ViewRule(prop: r.prop, op: r.op, value: r.value)).toList(),
        sorts: sorts.map((s) => ViewSort(key: s.key, desc: s.desc)).toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'hidden': hidden,
        'builtin': builtin,
        'relation': relation,
        'rules': rules.map((e) => e.toJson()).toList(),
        'sorts': sorts.map((e) => e.toJson()).toList(),
      };

  factory SavedView.fromJson(Map<String, dynamic> j) => SavedView(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        hidden: j['hidden'] == true,
        builtin: j['builtin'] == true,
        relation: (j['relation'] ?? 'all').toString(),
        rules: ((j['rules'] as List?) ?? [])
            .map((e) => ViewRule.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        sorts: ((j['sorts'] as List?) ?? [])
            .map((e) => ViewSort.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

const Map<String, String> viewPropLabels = {
  'name': '名称',
  'command': '命令',
  'schedule': '定时规则',
  'status': '状态',
  'labels': '标签',
  'note': '备注',
};

const Map<String, String> viewOpLabels = {
  'contains': '包含',
  'notContains': '不包含',
  'equals': '等于',
};

const Map<String, String> viewSortLabels = {
  'default': '默认排序',
  'name': '任务名称',
  'time': '最近运行时间',
  'next': '下次执行时间',
  'elapsed': '上次运行耗时',
  'schedule': '定时规则',
  'command': '执行命令',
};

/// 青龙部分接口返回秒级时间戳，部分返回毫秒：自动识别并统一为毫秒。
int epochToMs(int ts) {
  if (ts <= 0) return 0;
  return ts < 100000000000 ? ts * 1000 : ts;
}

String taskStatusLabel(TaskBean t) {
  final st = t.status ?? 1;
  if (st == 0) return '运行中';
  if (st == 3) return '排队中';
  if ((t.isDisabled ?? 0) == 1) return '已禁用';
  return '空闲中';
}

String taskKeyOf(TaskBean t) => (t.sId != null && t.sId!.isNotEmpty) ? t.sId! : '${t.id ?? t.name}';

List<String> effectiveLabels(TaskBean t, Map<String, String> localLabels) {
  final Set<String> out = {};
  {
    for (final l in t.labels) {
      if (l.trim().isNotEmpty) out.add(l.trim());
    }
  }
  final String extra = localLabels[taskKeyOf(t)] ?? '';
  for (final l in extra.split(RegExp(r'[,，、]'))) {
    if (l.trim().isNotEmpty) out.add(l.trim());
  }
  return out.toList();
}

bool _matchRule(TaskBean t, ViewRule r, Map<String, String> notes, Map<String, String> localLabels) {
  if (r.value.trim().isEmpty) return true;
  String actual = '';
  switch (r.prop) {
    case 'command':
      actual = t.command ?? '';
      break;
    case 'schedule':
      actual = t.schedule ?? '';
      break;
    case 'status':
      actual = taskStatusLabel(t);
      break;
    case 'labels':
      final ls = effectiveLabels(t, localLabels);
      if (r.op == 'equals') return ls.contains(r.value.trim());
      if (r.op == 'notContains') return !ls.any((e) => e.toLowerCase().contains(r.value.trim().toLowerCase()));
      return ls.any((e) => e.toLowerCase().contains(r.value.trim().toLowerCase()));
    case 'note':
      actual = notes[taskKeyOf(t)] ?? '';
      break;
    default:
      actual = t.name ?? '';
  }
  final a = actual.toLowerCase();
  final b = r.value.trim().toLowerCase();
  switch (r.op) {
    case 'notContains':
      return !a.contains(b);
    case 'equals':
      return a.trim() == b;
    default:
      return a.contains(b);
  }
}

int _cmpInt(num a, num b) => a.compareTo(b);

List<TaskBean> filterAndSortTasks({
  required List<TaskBean> all,
  SavedView? view,
  int statusTab = 0,
  String search = '',
  String sortKey = 'default',
  bool sortDesc = false,
  Map<String, String> notes = const {},
  Map<String, String> localLabels = const {},
}) {
  final q = search.trim().toLowerCase();
  final Iterable<TaskBean> filtered = all.where((t) {
    if (statusTab != 0) {
      final label = taskStatusLabel(t);
      if (statusTab == 1 && label != '运行中' && label != '排队中') return false;
      if (statusTab == 2 && label != '空闲中') return false;
      if (statusTab == 3 && label != '已禁用') return false;
    }
    if (q.isNotEmpty) {
      final hay = '${t.name ?? ''} ${t.command ?? ''} ${effectiveLabels(t, localLabels).join(' ')} ${notes[taskKeyOf(t)] ?? ''}'.toLowerCase();
      if (!hay.contains(q)) return false;
    }
    if (view != null && view.rules.isNotEmpty) {
      if (view.relation == 'any') {
        if (!view.rules.any((r) => _matchRule(t, r, notes, localLabels))) return false;
      } else {
        if (!view.rules.every((r) => _matchRule(t, r, notes, localLabels))) return false;
      }
    }
    return true;
  });

  final list = filtered.toList();
  if (view != null && view.sorts.isNotEmpty) {
    list.sort((a, b) {
      for (final s in view.sorts) {
        final c = _compareBy(a, b, s.key, notes, localLabels);
        if (c != 0) return s.desc ? -c : c;
      }
      return 0;
    });
    return list;
  }
  if (sortKey != 'default') {
    list.sort((a, b) {
      final c = _compareBy(a, b, sortKey, notes, localLabels);
      return sortDesc ? -c : c;
    });
    return list;
  }
  list.sort((a, b) {
    final pa = (a.isPinned ?? 0) == 1 ? 1 : 0;
    final pb = (b.isPinned ?? 0) == 1 ? 1 : 0;
    if (pa != pb) return pb.compareTo(pa);
    final da = (a.isDisabled ?? 0) == 1 ? 1 : 0;
    final db = (b.isDisabled ?? 0) == 1 ? 1 : 0;
    if (da != db) return da.compareTo(db);
    return (a.name ?? '').compareTo(b.name ?? '');
  });
  return list;
}

int _compareBy(TaskBean a, TaskBean b, String key, Map<String, String> notes, Map<String, String> localLabels) {
  switch (key) {
    case 'name':
      return (a.name ?? '').compareTo(b.name ?? '');
    case 'command':
      return (a.command ?? '').compareTo(b.command ?? '');
    case 'schedule':
      return (a.schedule ?? '').compareTo(b.schedule ?? '');
    case 'labels':
      return effectiveLabels(a, localLabels).join(',').compareTo(effectiveLabels(b, localLabels).join(','));
    case 'time':
      return _cmpInt(a.lastExecutionTime ?? 0, b.lastExecutionTime ?? 0);
    case 'elapsed':
      return _cmpInt(a.lastRunningTime ?? 0, b.lastRunningTime ?? 0);
    case 'next':
      return _cmpInt(_nextMs(a), _nextMs(b));
    default:
      return 0;
  }
}

List<String> taskSchedulesOf(TaskBean t) {
  final out = <String>[];
  if ((t.schedule ?? '').trim().isNotEmpty) out.add(t.schedule!.trim());
  for (final s in t.extraSchedules) {
    if (s.trim().isNotEmpty) out.add(s.trim());
  }
  return out;
}

String nextLabelForTask(TaskBean t) {
  final disabled = (t.isDisabled ?? 0) == 1;
  return CronHelper.nextTimeLabelOfSchedules(taskSchedulesOf(t), disabled: disabled);
}

int _nextMs(TaskBean t) {
  if ((t.isDisabled ?? 0) == 1) return 9 * 1000 * 1000 * 1000 * 1000;
  final next = CronHelper.nextRunOfAny(taskSchedulesOf(t));
  return next == null ? 9 * 1000 * 1000 * 1000 * 1000 : next.millisecondsSinceEpoch;
}

/// 内置快捷视图 + 根据任务标签自动生成的预置示例视图（如「电信」「带抽奖」）。
List<SavedView> builtinViews() => [
      SavedView(
        id: 'builtin_next',
        name: '即将执行',
        builtin: true,
        sorts: [ViewSort(key: 'next', desc: false)],
      ),
      SavedView(
        id: 'builtin_disabled',
        name: '已禁用',
        builtin: true,
        rules: [ViewRule(prop: 'status', op: 'equals', value: '已禁用')],
      ),
    ];

List<SavedView> autoLabelViews(List<TaskBean> tasks, Map<String, String> localLabels) {
  final Map<String, int> freq = {};
  for (final t in tasks) {
    for (final l in effectiveLabels(t, localLabels)) {
      freq[l] = (freq[l] ?? 0) + 1;
    }
  }
  final entries = freq.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return entries.take(5).map((e) {
    return SavedView(
      id: 'autolabel_${e.key}',
      name: e.key,
      rules: [ViewRule(prop: 'labels', op: 'equals', value: e.key)],
      sorts: [ViewSort(key: 'name', desc: false)],
    );
  }).toList();
}

String encodeViews(List<SavedView> views) => jsonEncode(views.map((e) => e.toJson()).toList());

List<SavedView> decodeViews(String text) {
  if (text.trim().isEmpty) return [];
  try {
    final list = jsonDecode(text) as List;
    return list.map((e) => SavedView.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  } catch (_) {
    return [];
  }
}
