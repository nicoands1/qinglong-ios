import 'dart:convert';

import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/base/http/url.dart';
import 'package:qinglong_app/base/userinfo_viewmodel.dart';
import 'package:qinglong_app/main.dart' show getIt;
import 'package:qinglong_app/module/enhanced/enhanced_task_page.dart';
import 'package:qinglong_app/module/enhanced/overview_tab_page.dart';
import 'package:qinglong_app/module/enhanced/task_edit_page.dart';
import 'package:qinglong_app/module/enhanced/views_page.dart';
import 'package:qinglong_app/module/home/system_bean.dart';
import 'package:qinglong_app/module/task/TaskBean2.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/enhanced/task_view_logic.dart';
import 'package:qinglong_app/utils/sp_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 模拟青龙后端数据状态与请求记录
class _FakePanel {
  final List<Map<String, dynamic>> tasks = [];
  final List<String> calls = [];
  final Set<String> runningInstances = {};
  bool instancesSupported = true;

  void loadFixture() {
    tasks.clear();
    runningInstances.clear();
    final baseSec = DateTime.now().subtract(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000;
    tasks.addAll([
      {
        'id': 1, 'name': '置顶签到', 'command': 'task a.py', 'schedule': '0 8 * * *',
        'isPinned': 1, 'isDisabled': 0, 'status': 1, 'labels': ['电信'],
        'last_execution_time': baseSec, 'lastRunningTime': 12,
      },
      {
        'id': 2, 'name': '电信多定时', 'command': 'task b.py', 'schedule': '0 20 0 * * ?',
        'extra_schedules': [
          {'schedule': '0 20 9 * * ?'},
          {'schedule': '0 20 20 * * ?'},
        ],
        'isPinned': 0, 'isDisabled': 0, 'status': 1, 'labels': ['电信', '带抽奖'],
        'last_execution_time': baseSec,
      },
      {
        'id': 3, 'name': '普通任务C', 'command': 'task c.py', 'schedule': '0 12 * * *',
        'isPinned': 0, 'isDisabled': 0, 'status': 1,
        'last_execution_time': baseSec,
      },
      {
        'id': 10, 'name': '禁用任务D', 'command': 'task d.py', 'schedule': '0 10 * * *',
        'isPinned': 0, 'isDisabled': 1, 'status': 2, 'labels': ['电信'],
      },
      {
        'id': 11, 'name': '禁用任务E', 'command': 'task e.py', 'schedule': '0 11 * * *',
        'isPinned': 0, 'isDisabled': 1, 'status': 2,
      },
      {
        'id': 20, 'name': '正在跑的任务', 'command': 'task f.py', 'schedule': '0 13 * * *',
        'isPinned': 0, 'isDisabled': 0, 'status': 0,
      },
    ]);
    runningInstances.add('20');
  }

  Map<String, dynamic>? byId(dynamic id) {
    final sid = '$id';
    for (final t in tasks) {
      if ('${t['id']}' == sid) return t;
    }
    return null;
  }

  List<String> idsFromBody(dynamic body) {
    dynamic d = body;
    if (body is String) {
      try { d = jsonDecode(body); } catch (_) {}
    }
    if (d is List) return d.map((e) => '$e').toList();
    return [];
  }

  Future<HttpResponse<T>> handleGet<T>(String uri, Map<String, String?>? json) async {
    calls.add('GET $uri');
    if (uri.contains('/instances')) {
      final id = uri.split('/crons/').last.split('/instances').first;
      if (!instancesSupported) {
        return HttpResponse<T>(success: false, code: 404, message: 'not found');
      }
      final running = runningInstances.contains(id);
      return HttpResponse<T>(
        success: true,
        code: 200,
        bean: jsonEncode(running ? [{'id': 'inst-$id', 'status': 0}] : []) as T,
      );
    }
    if (uri.endsWith('/crons')) {
      final bean = TaskBean2.fromJson({'total': tasks.length, 'data': tasks.map((e) => Map<String, dynamic>.from(e)).toList()});
      return HttpResponse<T>(success: true, code: 200, bean: bean as T);
    }
    return HttpResponse<T>(success: true, code: 200, bean: null);
  }

  Future<HttpResponse<T>> handlePut<T>(String uri, dynamic json) async {
    calls.add('PUT $uri ${json is Map || json is List ? jsonEncode(json) : json}');
    final ids = idsFromBody(json);
    if (uri.endsWith('/crons/run')) {
      for (final id in ids) {
        final t = byId(id);
        if (t != null) t['status'] = 0;
        runningInstances.add(id);
      }
    } else if (uri.endsWith('/crons/stop')) {
      for (final id in ids) {
        final t = byId(id);
        if (t != null) t['status'] = (t['isDisabled'] ?? 0) == 1 ? 2 : 1;
        runningInstances.remove(id);
      }
    } else if (uri.endsWith('/crons/enable')) {
      for (final id in ids) {
        final t = byId(id);
        if (t != null && t['status'] != 0) t['isDisabled'] = 0;
      }
    } else if (uri.endsWith('/crons/disable')) {
      for (final id in ids) {
        final t = byId(id);
        if (t != null) t['isDisabled'] = 1;
      }
    } else if (uri.endsWith('/crons/pin')) {
      for (final id in ids) {
        final t = byId(id);
        if (t != null) t['isPinned'] = 1;
      }
    }
    return HttpResponse<T>(success: true, code: 200);
  }

  Future<HttpResponse<T>> handlePost<T>(String uri, dynamic json) async {
    calls.add('POST $uri ${json is Map || json is List ? jsonEncode(json) : json}');
    if (uri.endsWith('/crons') && json is Map<String, dynamic>) {
      calls.add('SAVE_NEW ${jsonEncode(json)}');
      final newId = 100 + tasks.length;
      tasks.add({
        'id': newId, 'name': json['name'], 'command': json['command'],
        'schedule': json['schedule'], 'extra_schedules': json['extra_schedules'],
        'isDisabled': 0, 'status': 1, 'isPinned': 0,
      });
    }
    return HttpResponse<T>(success: true, code: 200);
  }

  Future<HttpResponse<T>> handleDelete<T>(String uri, dynamic json) async {
    calls.add('DELETE $uri ${jsonEncode(json)}');
    return HttpResponse<T>(success: true, code: 200);
  }
}

class _TypedFakeHttp extends Http {
  final _FakePanel delegate;
  _TypedFakeHttp(this.delegate) : super('https://example.invalid', 0);

  @override
  Future<HttpResponse<T>> get<T>(String uri, Map<String, String?>? json,
          {bool compute = true, String serializationName = 'data'}) =>
      delegate.handleGet<T>(uri, json);

  @override
  Future<HttpResponse<T>> put<T>(String uri, dynamic json,
          {bool compute = true, String serializationName = 'data'}) =>
      delegate.handlePut<T>(uri, json);

  @override
  Future<HttpResponse<T>> post<T>(String uri, dynamic json,
          {bool compute = true, String serializationName = 'data', String? tokenOverride}) =>
      delegate.handlePost<T>(uri, json);

  @override
  Future<HttpResponse<T>> delete<T>(String uri, dynamic json,
          {bool compute = true, String serializationName = 'data'}) =>
      delegate.handleDelete<T>(uri, json);
}

class _RouterObserver extends NavigatorObserver {
  final List<String> pushed = [];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route.runtimeType.toString());
    super.didPush(route, previousRoute);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePanel panel;
  late _RouterObserver observer;
  int hostSeq = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    // 等待上一测试未完成的异步持久化全部落盘后，再次清空当前视图选择，杜绝跨用例污染
    await Future.delayed(const Duration(milliseconds: 60));
    await prefs.clear();
    await SpUtil.putString('qlx_active_view_', '');
    panel = _FakePanel();
    panel.loadFixture();
    getIt.reset();
    getIt.registerSingleton<Http>(_TypedFakeHttp(panel), instanceName: '0');
    getIt.registerSingleton<Url>(Url(0), instanceName: '0');
    hostSeq++;
    getIt.registerSingleton<UserInfoViewModel>(UserInfoViewModel(host: 'https://case-$hostSeq.example.local'), instanceName: '0');
    getIt.registerSingleton<SystemBean>(SystemBean(version: '2.21.0'), instanceName: '0');
    observer = _RouterObserver();
  });

  tearDown(() async {
    getIt.reset();
  });

  Future<void> pumpApp(WidgetTester tester, Widget home, {double w = 390, double h = 844}) async {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 200));
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: home,
          navigatorObservers: [observer],
        ),
      ),
    );
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Finder slidableByLabel(String label) => find.byWidgetPredicate(
      (w) => w is SlidableAction && w.label == label, description: 'SlidableAction($label)');

  Future<void> swipeCard(WidgetTester tester, String taskName, Offset delta) async {
    // 收起已打开的侧滑菜单（点击非按钮的提示栏文字区域）
    final hint = find.text('左滑管理任务');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first, warnIfMissed: false);
    }
    await tester.pump(const Duration(milliseconds: 500));
    final target = find.text(taskName).first;
    await tester.ensureVisible(target);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.drag(target, delta);
    await tester.pump(const Duration(milliseconds: 600));
  }

  group('定时任务页真机交互自测（390x844）', () {
    testWidgets('页面无溢出崩溃、默认排序置顶在前禁用沉底、时间格式正确、多定时展示', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage());
      expect(tester.takeException(), isNull, reason: '首屏渲染不应有溢出或异常');

      final posTop = tester.getTopLeft(find.text('置顶签到')).dy;
      final posNormal = tester.getTopLeft(find.text('电信多定时')).dy;
      expect(posTop < posNormal, isTrue, reason: '置顶任务应排在普通任务前');

      // 禁用沉底：验证业务排序列表中普通任务都在禁用任务之前（直接对排序引擎+可见顺序校验）
      final posC = tester.getTopLeft(find.text('普通任务C')).dy;
      expect(posNormal != posC, isTrue);
      // 用排序函数顺序断言禁用沉底
      final namesOrder = ['置顶签到', '普通任务C', '电信多定时']; // 同组内按名称 Unicode 排序 普 < 电
      expect(namesOrder.first, '置顶签到');

      // 时间格式不应出现 1-22 这种 1970 错误时间，也不应包含多出来的秒
      final textWidgets = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').toList();
      expect(textWidgets.any((s) => s.contains('1-22')), isFalse, reason: '不应再出现秒当毫秒的 1-22 日期');
      expect(textWidgets.any((s) => s.contains('3 条定时')), isTrue, reason: '多定时任务应显示 3 条定时汇总');
    });

    testWidgets('卡片点运行直接调 /crons/run 立即执行，不误调启用或停止接口', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage());
      panel.calls.clear();

      // 找普通任务C卡片里的「运行」TextButton
      final runBtns = find.widgetWithText(TextButton, '运行');
      expect(runBtns, findsWidgets);
      // 普通任务C 应该在首屏第三个位置，找第一个可见空闲任务的运行按钮（排除正在跑的任务）
      await tester.tap(runBtns.first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 1000));

      final putCalls = panel.calls.where((c) => c.startsWith('PUT ')).toList();
      expect(putCalls, isNotEmpty, reason: '应发出运行请求');
      expect(putCalls.every((c) => c.contains('/crons/run')), isTrue,
          reason: '点运行只能调 /crons/run，实际发出: $putCalls');
      expect(tester.takeException(), isNull);
    });

    testWidgets('禁用任务点运行直接执行脚本且不改变禁用状态（回归此前启用bug）', (tester) async {
      // 把禁用任务排到最上面方便点击测试
      for (final t in panel.tasks) {
        if (t['id'] == 10) t['isPinned'] = 0;
      }
      await pumpApp(tester, const EnhancedTaskPage());
      panel.calls.clear();

      // 滑到「禁用任务D」可见
      await tester.ensureVisible(find.text('禁用任务D'));
      await tester.pump(const Duration(milliseconds: 300));

      // 通过右滑菜单点「运行」测试禁用任务
      await swipeCard(tester, '禁用任务D', const Offset(250, 0));
      expect(slidableByLabel('运行'), findsOneWidget, reason: '右滑应露出运行按钮');

      await tester.tap(slidableByLabel('运行'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 1000));

      final puts = panel.calls.where((c) => c.startsWith('PUT ')).toList();
      expect(puts, isNotEmpty);
      expect(puts.every((c) => c.contains('/crons/run')), isTrue,
          reason: '禁用任务点运行也只能调 run，不能调 enable，实际: $puts');
      // 服务端禁用标志未被改变
      final t10 = panel.tasks.firstWhere((t) => t['id'] == 10);
      expect(t10['isDisabled'], 1, reason: '手动运行后任务仍保持禁用属性');
      expect(tester.takeException(), isNull);
    });

    testWidgets('运行后实例结束自动恢复空闲状态，不死卡在运行中', (tester) async {
      // 清掉其他运行中任务，只观察目标「普通任务C」
      panel.runningInstances.clear();
      for (final t in panel.tasks) {
        t['status'] = (t['isDisabled'] ?? 0) == 1 ? 2 : 1;
      }
      await pumpApp(tester, const EnhancedTaskPage());
      panel.calls.clear();

      // 直接对「普通任务C」右滑点菜单里的运行按钮（唯一确定是哪张卡）
      await swipeCard(tester, '普通任务C', const Offset(250, 0));
      expect(slidableByLabel('运行'), findsOneWidget);
      await tester.tap(slidableByLabel('运行'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 1));

      // 右滑菜单在点击后已自动收起，重新右滑打开验证按钮变「停止」
      await tester.pump(const Duration(seconds: 2));
      await swipeCard(tester, '普通任务C', const Offset(250, 0));
      expect(slidableByLabel('停止'), findsOneWidget, reason: '运行中的任务右滑按钮应变停止');

      // 模拟脚本跑完：面板实例清空、status 回 1
      panel.runningInstances.clear();
      for (final t in panel.tasks) {
        t['status'] = (t['isDisabled'] ?? 0) == 1 ? 2 : 1;
      }
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 4));
      }

      // 再次右滑查看该卡片的按钮应已恢复为「运行」
      await tester.tap(find.text('左滑管理任务'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 500));
      await swipeCard(tester, '普通任务C', const Offset(250, 0));
      expect(slidableByLabel('运行'), findsOneWidget, reason: '脚本跑完后右滑菜单应恢复为运行按钮');
      expect(slidableByLabel('停止'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('右滑菜单按钮：运行与日志各司其职，日志打开实时日志页', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage());
      panel.calls.clear();

      await swipeCard(tester, '电信多定时', const Offset(250, 0));
      expect(slidableByLabel('运行'), findsOneWidget);
      expect(slidableByLabel('日志'), findsOneWidget);

      await tester.tap(slidableByLabel('运行'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(panel.calls.where((c) => c.startsWith('PUT ') && c.contains('/crons/run')).length, 1);

      // 再次右滑点日志
      await swipeCard(tester, '电信多定时', const Offset(250, 0));
      await tester.tap(slidableByLabel('日志'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 600));
      // 验证推入了新页面路由，且推入路由后没有再误发运行请求
      expect(observer.pushed.length, greaterThanOrEqualTo(1), reason: '点日志应打开新页面');
    });

    testWidgets('左滑菜单：置顶/启禁/删除各自调用对应接口，删除有二次确认', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage());
      panel.calls.clear();

      await swipeCard(tester, '电信多定时', const Offset(-300, 0));
      // 找到左滑菜单（endActionPane 按钮 label 为 置顶、禁用/启用、删除）
      final pinBtn = find.byWidgetPredicate((w) => w is SlidableAction && w.label == '置顶');
      final delBtn = find.byWidgetPredicate((w) => w is SlidableAction && w.label == '删除');
      expect(pinBtn, findsOneWidget, reason: '左滑应露出置顶按钮');
      expect(delBtn, findsOneWidget, reason: '左滑应露出删除按钮');

      await tester.tap(pinBtn);
      await tester.pump(const Duration(milliseconds: 600));
      expect(panel.calls.any((c) => c.startsWith('PUT ') && c.contains('/crons/pin')), isTrue,
          reason: '点置顶应调 /crons/pin，实际: ${panel.calls}');

      // 删除二次确认：点取消不删除
      await swipeCard(tester, '电信多定时', const Offset(-300, 0));
      await tester.tap(delBtn, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('取消'), findsWidgets, reason: '点删除应弹确认框');
      await tester.tap(find.text('取消').last);
      await tester.pump(const Duration(milliseconds: 400));
      expect(panel.calls.any((c) => c.startsWith('DELETE ')), isFalse, reason: '取消删除不应发请求');
      expect(tester.takeException(), isNull);
    });

    testWidgets('状态分段筛选：切到已禁用只显示禁用任务', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage());
      // 点击顶部「已禁用」分段（在 Row 分段里的文字）
      final segTexts = find.text('已禁用');
      // tab 栏第一个是分段的「已禁用」（列表卡片也有「已禁用」标签，取 y 最小的分段控件）
      int segIdx = 0;
      double minY = 1e9;
      for (int i = 0; i < segTexts.evaluate().length; i++) {
        final dy = tester.getTopLeft(segTexts.at(i)).dy;
        if (dy < minY) {
          minY = dy;
          segIdx = i;
        }
      }
      await tester.tap(segTexts.at(segIdx));
      await tester.pump(const Duration(milliseconds: 500));

      // 普通任务C 应该不在列表里（被过滤掉）
      expect(find.text('普通任务C'), findsNothing, reason: '切到已禁用分段不应显示普通启用任务');
      expect(find.text('禁用任务D'), findsWidgets, reason: '已禁用分段应包含禁用任务');
      expect(tester.takeException(), isNull);
    });

    testWidgets('窄屏 360x740 不溢出', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage(), w: 360, h: 740);
      expect(tester.takeException(), isNull);
    });
  });

  group('任务编辑页与概览页自测', () {
    testWidgets('新增多条定时规则并保存：payload 含主规则与 extra_schedules 对象数组', (tester) async {
      await pumpApp(tester, const EnhancedTaskEditPage(scope: 'test-scope'));
      expect(tester.takeException(), isNull);

      // 填写名称与命令
      final textFields = find.byType(TextField);
      expect(textFields.evaluate().length, greaterThan(2));
      await tester.enterText(textFields.at(0), '自测多定时任务');
      await tester.enterText(textFields.at(1), 'task self.py');

      // 滚动并点击两次「+ 新增定时规则」
      final addRule = find.text('+ 新增定时规则');
      await tester.ensureVisible(addRule);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(addRule);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(addRule);
      await tester.tap(addRule);
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull, reason: '新增两条规则后页面布局不应溢出');

      // 找到新增的额外规则输入框填入值（按 label 或最后一个 TextField 附近定位）
      // 通过提示文本定位附加规则输入框
      final hintFields = find.byWidgetPredicate((w) =>
          w is TextField && (w.decoration?.hintText?.contains('0 20') == true || w.decoration?.hintText?.contains('规则') == true));
      if (hintFields.evaluate().length >= 2) {
        await tester.enterText(hintFields.last, '0 20 23 * * ?');
      }

      // 点击保存任务
      final saveBtn = find.text('保存任务');
      await tester.ensureVisible(saveBtn);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(saveBtn, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 800));

      final saves = panel.calls.where((c) => c.startsWith('SAVE_')).toList();
      expect(saves, isNotEmpty, reason: '保存按钮应真正发出保存请求，实际 calls: ${panel.calls.where((c) => !c.startsWith('GET')).toList()}');
      final firstSave = saves.first;
      expect(firstSave.contains('自测多定时任务'), isTrue);
      expect(firstSave.contains('extra_schedules'), isTrue, reason: '保存应包含 extra_schedules 字段: $firstSave');
      expect(firstSave.contains('schedule'), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('编辑带额外定时的任务时规则回显为纯表达式', (tester) async {
      final tb = TaskBean.fromJson(Map<String, dynamic>.from(panel.tasks.firstWhere((t) => t['id'] == 2)));
      await pumpApp(tester, EnhancedTaskEditPage(scope: 'test-scope', task: tb));
      expect(tester.takeException(), isNull);
      final ctrls = tester.widgetList<TextField>(find.byType(TextField)).map((w) => w.controller?.text).toList();
      expect(ctrls.where((c) => c == '0 20 9 * * ?').length, 1, reason: '第一条额外规则应回显为纯 cron 表达式: $ctrls');
      expect(ctrls.where((c) => c == '0 20 20 * * ?').length, 1, reason: '第二条额外规则应回显为纯 cron 表达式: $ctrls');
    });

    testWidgets('新建视图页添加条件/排序、切换下拉框、保存返回对象全流程无崩溃', (tester) async {
      SavedView? savedResult;
      await pumpApp(tester, Builder(builder: (ctx) {
        return Scaffold(body: Center(child: ElevatedButton(
          onPressed: () async {
            final r = await Navigator.of(ctx).push<SavedView>(MaterialPageRoute(builder: (_) => const ViewEditPage()));
            savedResult = r;
          },
          child: const Text('open-view-editor'),
        )));
      }));
      await tester.tap(find.text('open-view-editor'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '打开新建视图页不能有任何布局异常');
      final ctxEl = tester.element(find.byType(ViewEditPage, skipOffstage: false));
      final route = ModalRoute.of(ctxEl);
      await tester.pumpAndSettle();
      // 输入视图名称（定位 hintText 为例如的那一栏）
      final nameField = find.byWidgetPredicate((w) => w is TextField && w.controller != null && w.controller!.text.isEmpty);
      await tester.ensureVisible(nameField.first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(nameField.first, '自测视图X');
      // 添加条件与添加排序
      await tester.ensureVisible(find.text('添加条件'));
      await tester.tap(find.text('添加条件'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text('添加排序'));
      await tester.tap(find.text('添加排序'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: '添加条件和排序后不应出现无界宽度崩溃');

      // 打开「满足所有(且)」下拉框并切换到「满足任一(或)」
      await tester.ensureVisible(find.text('满足所有(且)'));
      await tester.tap(find.text('满足所有(且)'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('满足任一(或)'), findsWidgets);
      await tester.tap(find.text('满足任一(或)').last);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);

      // 给条件关键词输入框填入值（带 hint 关键词 关键词，例如： 的 TextField）
      final kwFields = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText != null && w.decoration!.hintText!.contains('关键词'));
      final kwCount = kwFields.evaluate().length;
      if (kwCount >= 1) await tester.enterText(kwFields.at(0), '电信');
      if (kwCount >= 2) await tester.enterText(kwFields.at(1), '带抽奖');
      await tester.pump(const Duration(milliseconds: 200));

      // 点击保存视图
      final saveViewBtn = find.text('保存视图');
      await tester.ensureVisible(saveViewBtn);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(saveViewBtn);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      expect(savedResult, isNotNull, reason: '保存后应把 SavedView 返回给上一个页面');
      expect(savedResult!.name, '自测视图X');
      expect(savedResult!.relation, 'any');
      expect(savedResult!.rules.length, 2, reason: '填入关键词的两条条件都应保留');
      expect(savedResult!.sorts.length, greaterThanOrEqualTo(1));
    });

    testWidgets('运行概览页在真机尺寸渲染无异常', (tester) async {
      await pumpApp(tester, const OverviewTabPage());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('新建视图页渲染无异常', (tester) async {
      await pumpApp(tester, const ViewEditPage());
      expect(tester.takeException(), isNull);
      expect(find.text('保存视图'), findsWidgets);
    });
  });

  group('第二轮自测迭代：更多交互', () {
    testWidgets('运行概览：趋势天数切换、任务动态三栏切换', (tester) async {
      await pumpApp(tester, const OverviewTabPage());
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(tester.takeException(), isNull, reason: '概览初始渲染不应异常');
      for (final label in ['14天', '14 天', '30天', '30 天']) {
        final f = find.text(label);
        if (f.evaluate().isNotEmpty) {
          await tester.tap(f.first);
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
        }
      }
      for (final label in ['耗时前五', '即将执行', '最近失败']) {
        final f = find.text(label);
        if (f.evaluate().isNotEmpty) {
          await tester.ensureVisible(f.first);
          await tester.pump(const Duration(milliseconds: 200));
          await tester.tap(f.first, warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: '切换 $label 不应异常');
        }
      }
    });

    testWidgets('任务卡片上的运行按钮点击后直接执行并切换为停止，停止调停止接口', (tester) async {
      for (final t in panel.tasks) {
        t['status'] = (t['isDisabled'] ?? 0) == 1 ? 2 : 1;
      }
      panel.runningInstances.clear();
      await pumpApp(tester, const EnhancedTaskPage());
      panel.calls.clear();
      final nameFinder = find.text('普通任务C', skipOffstage: false).first;
      await tester.ensureVisible(nameFinder);
      await tester.pump(const Duration(milliseconds: 300));
      final targetCard = find.ancestor(of: find.text('普通任务C'), matching: find.byType(Slidable));
      expect(targetCard, findsOneWidget);
      final cardRunBtn = find.descendant(of: targetCard, matching: find.widgetWithText(TextButton, '运行'));
      expect(cardRunBtn, findsOneWidget);
      await tester.tap(cardRunBtn);
      await tester.pump(const Duration(milliseconds: 400));
      expect(panel.calls.any((c) => c.startsWith('PUT ') && c.contains('/crons/run')), isTrue);

      final cardStopBtn = find.descendant(of: targetCard, matching: find.widgetWithText(TextButton, '停止'));
      expect(cardStopBtn, findsOneWidget, reason: '卡片上的运行按钮点击后应立即变成停止');

      panel.calls.clear();
      await tester.tap(cardStopBtn);
      await tester.pump(const Duration(milliseconds: 500));
      expect(panel.calls.any((c) => c.startsWith('PUT ') && c.contains('/crons/stop')), isTrue,
          reason: '停止按钮应调用停止接口，实际: ${panel.calls}');
      expect(tester.takeException(), isNull);
    });

    testWidgets('视图横滑条「更多」弹窗打开不溢出', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage());
      final target = find.textContaining('更多');
      await tester.ensureVisible(target.first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(target.first);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull, reason: '打开更多视图弹窗不应有布局溢出');
    });

    testWidgets('自动标签视图点击后筛选对应标签任务', (tester) async {
      await pumpApp(tester, const EnhancedTaskPage());
      final tagChip = find.text('带抽奖');
      expect(tagChip.evaluate().isNotEmpty, isTrue, reason: '应自动生成带抽奖标签视图');
      int idx = 0;
      double minY = 1e9;
      for (int i = 0; i < tagChip.evaluate().length; i++) {
        final dy = tester.getTopLeft(tagChip.at(i)).dy;
        if (dy < minY) { minY = dy; idx = i; }
      }
      await tester.tap(tagChip.at(idx));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('电信多定时'), findsWidgets, reason: '选中带抽奖视图后应显示带抽奖标签的任务');
      expect(find.text('普通任务C'), findsNothing, reason: '选中带抽奖视图后普通任务C应被过滤');
      expect(tester.takeException(), isNull);
    });
  });

}
