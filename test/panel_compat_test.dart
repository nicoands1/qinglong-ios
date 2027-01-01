import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinglong_app/base/http/api.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/base/http/log_chunk.dart';
import 'package:qinglong_app/base/http/url.dart';
import 'package:qinglong_app/base/userinfo_viewmodel.dart';
import 'package:qinglong_app/main.dart' show getIt;
import 'package:qinglong_app/module/home/system_bean.dart';
import 'package:qinglong_app/utils/idn.dart';

void main() {
  test('复制登录地址时保留反向代理子路径，去除多余尾斜杠、查询和片段', () {
    expect(
      panelBaseUrl(' HTTPS://QL.Example.com:5700/home/ql/login/?a=1#b '),
      'https://ql.example.com:5700/home/ql',
    );
    expect(panelBaseUrl('http://[::1]:5700///'), 'http://[::1]:5700');
    expect(
      panelBaseUrl('https://例子.中国/ql/#/login'),
      'https://xn--fsqu00a.xn--fiqs8s/ql',
    );
  });
  test('拒绝空主机、非法端口、带账号的 URL 及其他协议', () {
    for (final url in [
      'http://',
      'https:///abc',
      'https://user@site.test',
      'http://a:0',
      'http://a:65536',
      'https://host:abc',
      'ftp://host',
      'http://foo bar',
    ]) {
      expect(() => panelBaseUrl(url), throwsFormatException, reason: url);
    }
  });
  test('带 v 前缀的版本也使用新接口', () {
    expect(SystemBean(version: 'v2.25.0-rc.3').versionCode, 22500);
  });
  test('订阅返回的真实目录优先，兼容旧版别名', () {
    expect(
      subscriptionLogFile({
        'filename': '定时#1.log',
        'directory': 'repo/123',
      }, 'alias'),
      (file: '定时#1.log', directory: 'repo/123'),
    );
    expect(subscriptionLogFile({'name': 'x.log'}, 'alias').directory, 'alias');
  });
  test('日志使用文件字节位置，兼容旧版全文并拒绝无法前进的分页', () {
    expect(LogChunk.parse({'data': '青龙'}).total, 6);
    final page = LogChunk.parse({
      'data': '龙',
      'offset': 9,
      'nextOffset': 18,
      'total': 20,
    });
    expect(page.hasNext && page.hasPrevious, isTrue);
    expect(page.end, 18);
    expect(
      () => LogChunk.parse({
        'data': '',
        'offset': 8,
        'nextOffset': 8,
        'total': 9,
      }),
      throwsFormatException,
    );
  });

  group('仅使用本机模拟面板', () {
    late HttpServer server;
    final requests = <HttpRequest>[];
    late SystemBean system;
    final api = Api(0);
    setUp(() async {
      requests.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        requests.add(req);
        await req.drain<void>();
        final response = req.response;
        response.headers.contentType = ContentType.json;
        final path = req.uri.path;
        Object body = {'code': 404};
        if (path == '/ql/api/user/login') {
          body = {'code': '420', 'message': '需要两步验证'};
        }
        if (path == '/ql/api/user/two-factor/login') {
          body = {
            'code': 200,
            'data': {'token': 'test-only'},
          };
        }
        if (path == '/ql/api/crons') {
          body = {
            'code': 200,
            'data': {
              'total': 1,
              'data': [
                {'id': 20, 'name': '任务', 'status': 1},
              ],
            },
          };
        }
        if (path == '/ql/api/logs/detail') {
          body = req.uri.queryParameters['file'] == 'denied'
              ? {'code': 403, 'message': '无权读取'}
              : {
                  'code': 200,
                  'data': '中文',
                  'offset': 12,
                  'nextOffset': 18,
                  'total': 18,
                };
        }
        if (path.startsWith('/ql/api/logs/') && !path.endsWith('/detail')) {
          body = {'code': 200, 'data': '旧日志'};
        }
        response.write(jsonEncode(body));
        await response.close();
      });
      system = SystemBean(version: 'v2.25.0');
      getIt.registerSingleton<SystemBean>(system, instanceName: '0');
      getIt.registerSingleton<UserInfoViewModel>(
        UserInfoViewModel(token: 'old-test-value'),
        instanceName: '0',
      );
      getIt.registerSingleton<Url>(Url(0), instanceName: '0');
      getIt.registerSingleton<Http>(
        Http(panelBaseUrl('http://127.0.0.1:${server.port}/ql/login/'), 0),
        instanceName: '0',
      );
    });
    tearDown(() async {
      await server.close(force: true);
      await getIt.reset();
    });
    test('登录和两步验证保持子路径，不带前一个账号的凭证', () async {
      expect((await api.login('user', 'test')).code, 420);
      expect(
        (await api.loginTwo('user', 'test', '000000')).bean?.token,
        'test-only',
      );
      expect(requests.map((r) => r.method), ['POST', 'PUT']);
      expect(
        requests.every((r) => r.headers.value('authorization') == null),
        isTrue,
      );
    });
    test('搜索词和状态筛选独立传输，正常读取分页任务', () async {
      final result = await api.crons2_13_09(
        page: 2,
        size: 20,
        search: '中文 #+&',
        filters: {
          'status': [1],
        },
      );
      expect(result.bean?.data?.single.sId, '20');
      final query = requests.single.uri.queryParameters;
      expect(query['searchValue'], '中文 #+&');
      expect(query['page'], '2');
      expect(query['filters'], '{"status":[1]}');
    });
    test('日志末页与指定位置不混发参数，并保留业务错误', () async {
      final result = await api.readLogPage('青龙 #.log', '子目录+&');
      expect(result.bean?.start, 12);
      final first = requests.single.uri.queryParameters;
      expect(first['file'], '青龙 #.log');
      expect(first['path'], '子目录+&');
      expect(first['tail'], 'true');
      expect(first.containsKey('offset'), isFalse);
      final denied = await api.readLogPage('denied', '', offset: 0);
      expect(denied.success, isFalse);
      expect(denied.message, '无权读取');
      expect(requests.last.uri.queryParameters['offset'], '0');
      expect(requests.last.uri.queryParameters.containsKey('tail'), isFalse);
    });
    test('旧版日志不丢失特殊字符和多层路径', () async {
      system.version = '2.20.0';
      final result = await api.readLogPage('中 #?1.log', '旧目录/a+b&c');
      expect(result.bean?.text, '旧日志');
      expect(requests.single.uri.pathSegments.last, '中 #?1.log');
      expect(requests.single.uri.queryParameters['path'], '旧目录/a+b&c');
    });
  });
}
