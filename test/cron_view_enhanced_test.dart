import 'package:flutter_test/flutter_test.dart';
import 'package:qinglong_app/module/enhanced/cron_helper.dart';
import 'package:qinglong_app/module/enhanced/task_view_logic.dart';
import 'package:qinglong_app/module/task/task_bean.dart';

TaskBean _mkTask(String name, String cmd, String cron, {int disabled = 0, int status = 1, List<String> labels = const []}) {
  final t = TaskBean.fromJson({
    'name': name,
    'command': cmd,
    'schedule': cron,
    'isDisabled': disabled,
    'status': status,
    '_id': name,
    'labels': labels,
  });
  return t;
}

void main() {
  test('秒级时间戳与毫秒级时间戳都换算为正确日期', () {
    final d = DateTime.fromMillisecondsSinceEpoch(epochToMs(1798842000));
    expect(d.year, 2027);
    expect(d.day, 2);
    expect(d.hour, 6);
    expect(epochToMs(1798842000000), 1798842000000);
  });

  group('CronHelper', () {
    test('5段每天8点 计算未来三次均为8点且相隔一天', () {
      final from = DateTime(2027, 1, 2, 9, 0, 0);
      final r = CronHelper.nextRuns('0 8 * * *', count: 3, from: from);
      expect(r.length, 3);
      expect(r[0], DateTime(2027, 1, 3, 8, 0));
      expect(r[2], DateTime(2027, 1, 5, 8, 0));
      expect(CronHelper.explain('0 8 * * *').contains('08:00'), isTrue);
    });

    test('步长与6段秒级规则解析', () {
      expect(CronHelper.explain('*/15 * * * *').contains('15'), isTrue);
      final from = DateTime(2027, 1, 2, 10, 0, 0);
      final r = CronHelper.nextRuns('30 0 9 * * *', count: 1, from: from);
      expect(r.first, DateTime(2027, 1, 3, 9, 0, 30));
    });

    test('每周一执行', () {
      final from = DateTime(2027, 1, 3, 0, 0, 0); // 周日
      final r = CronHelper.nextRuns('0 9 * * 1', count: 1, from: from);
      expect(r.first.weekday, DateTime.monday);
      expect(r.first.hour, 9);
    });

    test('非法表达式抛出异常', () {
      expect(() => CronHelper.nextRuns('99 99 * *'), throwsA(isA<FormatException>()));
    });
  });

  group('TaskViewLogic', () {
    final tasks = [
      _mkTask('电信签到A', 'task a.py', '0 8 * * *', labels: ['电信', '带抽奖']),
      _mkTask('电信日常B', 'task b.py', '0 9 * * *', labels: ['电信']),
      _mkTask('小抽奖', 'task c.py', '0 10 * * *', labels: ['小蚕']),
      _mkTask('禁用任务', 'task d.py', '0 11 * * *', disabled: 1, labels: ['电信']),
    ];

    test('默认排序：置顶在前、禁用沉底、正常任务在前', () {
      final list = [
        _mkTask('B禁用', 'c', '0 1 * * *', disabled: 1)..isPinned = 0,
        _mkTask('Z正常', 'c', '0 1 * * *', disabled: 0)..isPinned = 0,
        _mkTask('A正常', 'c', '0 1 * * *', disabled: 0)..isPinned = 0,
        _mkTask('置顶任务', 'c', '0 1 * * *', disabled: 0)..isPinned = 1,
        _mkTask('A禁用', 'c', '0 1 * * *', disabled: 1)..isPinned = 0,
      ];
      final r = filterAndSortTasks(all: list);
      expect(r.map((e) => e.name).toList(), ['置顶任务', 'A正常', 'Z正常', 'A禁用', 'B禁用']);
    });

    test('标签同时匹配 电信+带抽奖 时只有A命中', () {
      final v = SavedView(id: 'v1', name: '组合', relation: 'all', rules: [
        ViewRule(prop: 'labels', op: 'equals', value: '电信'),
        ViewRule(prop: 'labels', op: 'equals', value: '带抽奖'),
      ]);
      final r = filterAndSortTasks(all: tasks, view: v);
      expect(r.map((e) => e.name).toList(), ['电信签到A']);
    });

    test('任何满足(或)命中两条电信任务但排除已禁用状态页', () {
      final v = SavedView(id: 'v2', name: '电信', rules: [ViewRule(prop: 'name', op: 'contains', value: '电信')]);
      final r = filterAndSortTasks(all: tasks, view: v, statusTab: 2);
      expect(r.length, 2);
      expect(r.every((t) => taskStatusLabel(t) == '空闲中'), isTrue);
    });

    test('修改任务标签后视图匹配实时变化', () {
      tasks[1].labels = ['微信code'];
      final v = SavedView(id: 'v3', name: '电信', rules: [ViewRule(prop: 'labels', op: 'equals', value: '电信')]);
      final r = filterAndSortTasks(all: tasks, view: v, statusTab: 2);
      expect(r.any((e) => e.name == '电信日常B'), isFalse);
    });

    test('视图 JSON 序列化往返', () {
      final v = SavedView(id: 'v4', name: '测试', rules: [ViewRule(prop: 'command', op: 'contains', value: 'py')], sorts: [ViewSort(key: 'time', desc: true)]);
      final decoded = decodeViews(encodeViews([v]));
      expect(decoded.single.name, '测试');
      expect(decoded.single.sorts.single.desc, isTrue);
    });
  });
  test('多定时规则合并取最近一次执行时间（截图三规则场景）', () {
    final t = _mkTask('multi', 'task m.py', '0 20 0 * * ?');
    t.extraSchedules = ['0 20 9 * * ?', '0 20 20 * * ?'];
    final scheds = taskSchedulesOf(t);
    expect(scheds.length, 3);
    final n1 = CronHelper.nextRunOfAny(scheds, from: DateTime(2027, 1, 2, 8, 0, 0));
    expect(n1, DateTime(2027, 1, 2, 9, 20, 0));
    final n2 = CronHelper.nextRunOfAny(scheds, from: DateTime(2027, 1, 2, 10, 0, 0));
    expect(n2, DateTime(2027, 1, 2, 20, 20, 0));
  });
}
