import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/base/http/url.dart';
import 'package:qinglong_app/base/userinfo_viewmodel.dart';
import 'package:qinglong_app/main.dart' show getIt;
import 'package:qinglong_app/module/home/system_bean.dart';
import 'package:qinglong_app/module/others/task_log/task_log_detail_page.dart';
import 'package:qinglong_app/module/task/TaskBean2.dart';
import 'package:qinglong_app/module/task/task_viewmodel.dart';

class _Panel extends Http {
  _Panel() : super('https://example.invalid', 0);
  final pages = <Completer<HttpResponse<TaskBean2>>>[];
  final logQueries = <Map<String, String?>>[];
  @override
  Future<HttpResponse<T>> get<T>(
    String uri,
    Map<String, String?>? json, {
    bool compute = true,
    String serializationName = 'data',
  }) async {
    final pending = Completer<HttpResponse<TaskBean2>>();
    pages.add(pending);
    return (await pending.future) as HttpResponse<T>;
  }

  void reply(List<int> ids, {int total = 3}) {
    pages.last.complete(
      HttpResponse(
        success: true,
        code: 200,
        bean: TaskBean2.fromJson({
          'total': total,
          'data': [
            for (final id in ids)
              {
                'id': id,
                'status': 1,
                'name': '任务$id',
                'isDisabled': id == 4 ? 1 : 0,
              },
          ],
        }),
      ),
    );
  }

  @override
  Future<HttpResponse<Map<String, dynamic>>> getMap(
    String uri,
    Map<String, String?>? json,
  ) async {
    logQueries.add(json!);
    if (logQueries.length == 2) {
      return HttpResponse(success: false, code: 503, message: '暂时不可用');
    }
    final older = json['offset'] == '0';
    return HttpResponse(
      success: true,
      code: 200,
      bean: {
        'code': 200,
        'data': older ? '开始' : '结束',
        'offset': older ? 0 : 6,
        'nextOffset': older ? 6 : 12,
        'total': 12,
      },
    );
  }
}

void main() {
  late _Panel panel;
  final modelKey = GlobalKey();
  Future<BuildContext> mount(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: SizedBox(key: modelKey)));
    return modelKey.currentContext!;
  }

  setUp(() {
    panel = _Panel();
    getIt.registerSingleton<Http>(panel, instanceName: '0');
    getIt.registerSingleton<Url>(Url(0), instanceName: '0');
    getIt.registerSingleton<UserInfoViewModel>(
      UserInfoViewModel(),
      instanceName: '0',
    );
    getIt.registerSingleton<SystemBean>(
      SystemBean(version: '2.25.0'),
      instanceName: '0',
    );
  });
  tearDown(() => getIt.reset());
  testWidgets('慢分页返回时不污染同标签下的新搜索，也不打断新请求', (tester) async {
    final ctx = await mount(tester);
    final vm = TaskViewModel();
    final first = vm.loadData(ctx, false, 'a');
    panel.reply([1]);
    await first;
    final old = vm.loadMore(ctx);
    final oldReply = panel.pages.last;
    final search = vm.loadData(ctx, false, 'b');
    panel.reply([7]);
    await search;
    final newer = vm.loadMore(ctx);
    oldReply.complete(
      HttpResponse(
        success: true,
        code: 200,
        bean: TaskBean2.fromJson({
          'data': [
            {'id': 2},
          ],
        }),
      ),
    );
    await old;
    expect(vm.loadingMore, isTrue);
    panel.reply([7, 8, 9]);
    await newer;
    expect(vm.list.map((e) => e.id), [7, 8, 9]);
    expect(vm.hasMore, isFalse);
  });
  testWidgets('分页失败保留首屏，重试空页后停止请求', (tester) async {
    final ctx = await mount(tester);
    final vm = TaskViewModel();
    final first = vm.loadData(ctx);
    panel.reply([1]);
    await first;
    final next = vm.loadMore(ctx);
    panel.pages.last.complete(HttpResponse(success: false, code: 503));
    await next;
    expect(vm.pageFailed && vm.hasMore, isTrue);
    expect(vm.list.single.id, 1);
    final again = vm.loadMore(ctx);
    panel.reply([]);
    await again;
    expect(vm.hasMore, isFalse);
    expect(vm.pageFailed, isFalse);
    await vm.loadMore(ctx);
    expect(panel.pages.length, 3);
  });
  testWidgets('旧版客户端筛选剔除禁用任务', (tester) async {
    getIt<SystemBean>(instanceName: '0').version = '2.15.0';
    final ctx = await mount(tester);
    final vm = TaskViewModel();
    final first = vm.loadData(ctx);
    panel.reply([1, 4]);
    await first;
    expect(vm.idle.single.id, 1);
    expect(vm.disabled.single.id, 4);
  });
  testWidgets('日志翻页失败保留原文，点重试后可以前后翻页', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LogReader(file: 'x.log', path: 'demo'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('结束'), findsOneWidget);
    await tester.tap(find.text('上一页'));
    await tester.pumpAndSettle();
    expect(find.text('暂时不可用'), findsOneWidget);
    expect(find.text('结束'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('开始'), findsOneWidget);
    expect(panel.logQueries.last['limit'], '6');
    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    expect(panel.logQueries.last['offset'], '6');
    expect(find.text('结束'), findsOneWidget);
  });
}
