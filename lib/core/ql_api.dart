import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'punycode.dart';

/// 青龙面板接口封装（对齐 whyour/qinglong v2.22 ~ v2.25 的路由与 body 形态）。
///
/// 关键约定（对照 Xx1aoy1/qinglong-ios 的 APIClient + 各 Service 校正）：
/// 1. 所有接口返回 `{code, message, data}`，code == 200 视为成功；
/// 2. 鉴权头 `Authorization: Bearer <jwt>`；
/// 3. 面板按 User-Agent 判定平台（ios|iphone|ipad|ipod），UA 必须带 iOS 才会
///    落进 mobile token 槽位，避免和电脑端互踢；
/// 4. 批量操作的 body 是 **裸 ids 数组**（`[1,2,3]`），不是 `{"ids":[...]}`；
/// 5. 新建 env / dependence 的 body 是 **数组**（面板支持一次建多条）；
/// 6. 日志详情是 `GET /api/logs/detail?path=&file=&offset=&limit=&tail=`，
///    返回带 offset / nextOffset / total / truncated 的分片结构。
class QlException implements Exception {
  final String message;
  final int code;
  QlException(this.message, [this.code = 0]);
  @override
  String toString() => message;
}

class LogChunk {
  final String content;
  final int offset;
  final int nextOffset;
  final int total;
  final bool truncated;
  final String status;

  const LogChunk({
    required this.content,
    required this.offset,
    required this.nextOffset,
    required this.total,
    required this.truncated,
    required this.status,
  });

  factory LogChunk.from(dynamic d) {
    if (d is String) {
      return LogChunk(
          content: d, offset: 0, nextOffset: d.length, total: d.length, truncated: false, status: '');
    }
    if (d is Map) {
      final m = Map<String, dynamic>.from(d);
      final content = (m['content'] ?? m['data'] ?? m['log'] ?? m['text'] ?? '').toString();
      int asInt(dynamic v, int def) {
        if (v is int) return v;
        if (v is num) return v.toInt();
        return int.tryParse('$v') ?? def;
      }

      return LogChunk(
        content: content,
        offset: asInt(m['offset'], 0),
        nextOffset: asInt(m['nextOffset'] ?? m['next_offset'], content.length),
        total: asInt(m['total'], content.length),
        truncated: m['truncated'] == true || m['truncated'] == 'true' || m['truncated'] == 1,
        status: (m['logStatus'] ?? m['status'] ?? '').toString(),
      );
    }
    return LogChunk(content: '$d', offset: 0, nextOffset: 0, total: 0, truncated: false, status: '');
  }
}

class QlApi {
  String baseUrl;
  String token;
  String userAgent;

  QlApi({
    required String baseUrl,
    this.token = '',
    this.userAgent =
        'QinglongAssistant/1.0.0 (iPhone; iOS 17.0) Mobile/15E148',
  }) : baseUrl = normalizeUrl(baseUrl);

  static String normalizeUrl(String input) {
    var s = input.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    // 中文 / 非 ASCII 域名 → punycode，避免 http 客户端直接抛错
    final uri = Uri.tryParse(s);
    if (uri != null && uri.host.isNotEmpty && !isAsciiHost(uri.host)) {
      s = uri.replace(host: toAsciiDomain(uri.host)).toString();
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json',
        'User-Agent': userAgent,
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  /// 统一请求：成功返回 data；code != 200 或 401 抛 QlException。
  /// [body] 可以是 Map / List / 任意可 jsonEncode 的值。
  Future<dynamic> request(
    String method,
    String path, {
    dynamic body,
    Map<String, String>? query,
    bool requiresAuth = true,
  }) async {
    Uri uri;
    try {
      uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    } catch (_) {
      throw QlException('面板地址不合法: $baseUrl');
    }
    final payload = body == null ? null : utf8.encode(jsonEncode(body));
    final headers = <String, String>{
      for (final e in _headers.entries)
        if (requiresAuth || e.key != 'Authorization') e.key: e.value,
    };
    http.Response resp;
    try {
      const t = Duration(seconds: 30);
      switch (method) {
        case 'GET':
          resp = await http.get(uri, headers: headers).timeout(t);
          break;
        case 'POST':
          resp = await http.post(uri, headers: headers, body: payload).timeout(t);
          break;
        case 'PUT':
          resp = await http.put(uri, headers: headers, body: payload).timeout(t);
          break;
        case 'DELETE':
          resp = await http.delete(uri, headers: headers, body: payload).timeout(t);
          break;
        default:
          throw QlException('不支持的请求方法: $method');
      }
    } on TimeoutException {
      throw QlException('请求超时，请检查面板地址与网络');
    } on QlException {
      rethrow;
    } catch (e) {
      throw QlException(friendlyNetError(e));
    }

    String text;
    try {
      text = utf8.decode(resp.bodyBytes);
    } catch (_) {
      text = resp.body;
    }
    dynamic json;
    try {
      json = jsonDecode(text);
    } catch (_) {
      if (resp.statusCode >= 200 && resp.statusCode < 300) return text;
      throw QlException('HTTP ${resp.statusCode}', resp.statusCode);
    }
    if (json is Map) {
      final rawCode = json['code'];
      final code = rawCode is int ? rawCode : int.tryParse('$rawCode') ?? 200;
      if (resp.statusCode == 401 || code == 401) {
        final msg = (json['message'] ?? '登录已失效，请重新登录').toString();
        throw QlException(msg, 401);
      }
      if (code != 200) {
        final msg = (json['message'] ?? json['msg'] ?? '请求失败($code)').toString();
        throw QlException(msg, code);
      }
      return json['data'];
    }
    return json;
  }

  /// 把 iOS/BSD 的 errno 翻成人话，直接告诉用户去哪开权限。
  static String friendlyNetError(Object e) {
    final s = '$e';
    if (s.contains('errno = 65') || s.contains('errno=65')) {
      return '连不上局域网（No route to host）。请到 设置→隐私与安全性→本地网络 打开「青龙助手」；'
          '列表里没有这一项时：设置→通用→传输或还原→还原→还原位置与隐私，再回本页点登录让系统重新弹窗并点“允许”';
    }
    if (s.contains('errno = 61') || s.contains('errno=61')) {
      return '连接被拒绝：确认面板端口填对、面板已启动，且容器端口映射暴露在 0.0.0.0（不是 127.0.0.1）';
    }
    if (s.contains('errno = 64') || s.contains('errno=64')) {
      return '主机不可达：手机和面板不在同一网段，或开了 VPN/代理拦了 192.168.x.x';
    }
    if (s.contains('errno = 60') || s.contains('errno=60')) {
      return '连接超时：地址能路由但面板没响应，检查端口、防火墙与容器状态';
    }
    if (s.contains('errno = 51') || s.contains('errno=51')) {
      return '网络不可达：手机当前没有可用的局域网连接，检查 Wi-Fi';
    }
    return '网络错误: $e';
  }

  // ---------------------------------------------------------------- 账号 / 系统

  Future<Map<String, dynamic>> login(String username, String password) async {
    final d = await request('POST', '/api/user/login',
        body: {'username': username, 'password': password}, requiresAuth: false);
    if (d is Map) return Map<String, dynamic>.from(d);
    throw QlException('登录返回格式异常');
  }

  /// 两步验证登录：注意是 PUT，body 为 {username, password, code}。
  Future<Map<String, dynamic>> twoFactorLogin(
      String code, String username, String password) async {
    final d = await request('PUT', '/api/user/two-factor/login',
        body: {'username': username, 'password': password, 'code': code},
        requiresAuth: false);
    if (d is Map) return Map<String, dynamic>.from(d);
    throw QlException('登录返回格式异常');
  }

  Future<Map<String, dynamic>> user() async {
    final d = await request('GET', '/api/user');
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  }

  /// `/api/system` 在未登录时也可访问，用于探测面板与版本。
  Future<Map<String, dynamic>> system() async {
    final d = await request('GET', '/api/system', requiresAuth: token.isNotEmpty);
    if (d is Map) return Map<String, dynamic>.from(d);
    return {'version': '$d'};
  }

  // ---------------------------------------------------------------- 列表

  /// 同时兼容「`{data:[...], total:n}` 分页对象」和「裸数组」两种返回。
  Future<Map<String, dynamic>> paged(
    String path, {
    String search = '',
    int page = 1,
    int size = 30,
    int timeoutSeconds = 30,
  }) async {
    final d = await request('GET', path, query: {
      'searchValue': search,
      'page': '$page',
      'size': '$size',
      't': '${DateTime.now().millisecondsSinceEpoch}',
    });
    List list = const [];
    int total = 0;
    if (d is Map) {
      final raw = d['data'] ?? d['list'] ?? d['items'];
      if (raw is List) list = raw;
      final t = d['total'];
      total = t is int ? t : int.tryParse('$t') ?? list.length;
    } else if (d is List) {
      list = d;
      total = d.length;
    }
    return {'list': list, 'total': total};
  }

  static dynamic _intOf(dynamic v) => v is int ? v : int.tryParse('$v') ?? v;

  /// 面板所有批量接口的 body 都是裸 ids 数组，这里统一把字符串 id 转成 int。
  static List<dynamic> _idsOf(List ids) => ids.map(_intOf).toList();

  // ---------------------------------------------------------------- 环境变量

  Future<void> createEnv(String name, String value, String remarks) async {
    // POST /api/envs 接收数组：[{name, value, remarks}]
    await request('POST', '/api/envs', body: [
      {'name': name, 'value': value, 'remarks': remarks},
    ]);
  }

  Future<void> updateEnv(dynamic id, String name, String value, String remarks) async {
    await request('PUT', '/api/envs',
        body: {'id': _intOf(id), 'name': name, 'value': value, 'remarks': remarks});
  }

  Future<void> deleteEnvs(List ids) async {
    await request('DELETE', '/api/envs', body: _idsOf(ids));
  }

  Future<void> setEnvEnabled(List ids, bool enable) async {
    if (!enable) {
      await request('PUT', '/api/envs/disable', body: _idsOf(ids));
      return;
    }
    try {
      await request('PUT', '/api/envs/enable', body: _idsOf(ids));
    } catch (_) {
      // 个别旧版面板是 enable2
      await request('PUT', '/api/envs/enable2', body: _idsOf(ids));
    }
  }

  Future<void> renameEnv(List ids, String name) async {
    await request('PUT', '/api/envs/name', body: {'ids': _idsOf(ids), 'name': name});
  }

  // ---------------------------------------------------------------- 定时任务

  Future<void> createCron(Map<String, dynamic> data) async {
    await request('POST', '/api/crons', body: data);
  }

  Future<void> updateCron(Map<String, dynamic> data) async {
    await request('PUT', '/api/crons', body: data);
  }

  Future<void> deleteCrons(List ids) async {
    await request('DELETE', '/api/crons', body: _idsOf(ids));
  }

  /// action: run / stop / enable / disable / pin / unpin
  Future<void> cronAction(String action, List ids) async {
    await request('PUT', '/api/crons/$action', body: _idsOf(ids));
  }

  /// 任务实时/历史日志分片。offset 为空、tail=true 时取末尾。
  Future<LogChunk> cronLog(dynamic id, {int? offset, int? limit, bool tail = true}) async {
    final d = await request('GET', '/api/crons/$id/log', query: {
      if (offset != null) 'offset': '$offset',
      if (limit != null) 'limit': '$limit',
      'tail': tail ? 'true' : 'false',
      '_t': '${DateTime.now().millisecondsSinceEpoch}',
    });
    return LogChunk.from(d);
  }

  // ---------------------------------------------------------------- 订阅

  Future<void> createSub(Map<String, dynamic> data) async {
    await request('POST', '/api/subscriptions', body: data);
  }

  Future<void> updateSub(Map<String, dynamic> data) async {
    await request('PUT', '/api/subscriptions', body: data);
  }

  Future<void> deleteSubs(List ids) async {
    await request('DELETE', '/api/subscriptions', body: _idsOf(ids));
  }

  /// action: run / stop / enable / disable
  Future<void> subAction(String action, List ids) async {
    await request('PUT', '/api/subscriptions/$action', body: _idsOf(ids));
  }

  // ---------------------------------------------------------------- 配置文件（文件式 API）

  /// `GET /api/configs/files` → 面板 config 目录下的文件清单（已过滤黑名单）。
  Future<List<Map<String, dynamic>>> configFiles() async {
    final d = await request('GET', '/api/configs/files');
    final list = d is List ? d : (d is Map && d['data'] is List ? d['data'] as List : <dynamic>[]);
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// `GET /api/configs/detail?path=` → 文本内容
  Future<String> configContent(String path) async {
    final d = await request('GET', '/api/configs/detail', query: {
      'path': path,
      '_t': '${DateTime.now().millisecondsSinceEpoch}',
    });
    if (d is String) return d;
    if (d is Map) return (d['content'] ?? d['data'] ?? '').toString();
    return '$d';
  }

  /// `POST /api/configs/save {name, content}`
  Future<void> configSave(String name, String content) async {
    await request('POST', '/api/configs/save', body: {'name': name, 'content': content});
  }

  // ---------------------------------------------------------------- 依赖

  Future<void> createDep(String name, String type) async {
    // 面板接收数组
    await request('POST', '/api/dependencies', body: [
      {'name': name, 'type': type, 'remark': '客户端添加'},
    ]);
  }

  Future<void> deleteDeps(List ids) async {
    await request('DELETE', '/api/dependencies', body: _idsOf(ids));
  }

  /// 重装 / 强制更新（PUT /api/dependencies/reinstall，裸 ids 数组）
  Future<void> reinstallDeps(List ids) async {
    await request('PUT', '/api/dependencies/reinstall', body: _idsOf(ids));
  }

  // ---------------------------------------------------------------- 脚本

  Future<List> scripts({String? path}) async {
    final d = await request('GET', '/api/scripts', query: {if (path != null) 'path': path});
    if (d is List) return d;
    if (d is Map && d['data'] is List) return d['data'] as List;
    return <dynamic>[];
  }

  /// 读文件：`GET /api/scripts/detail?path=<所在目录>&file=<文件名>`
  /// [fileKey] 传树节点 key（相对 scripts 根目录的路径，含文件名）。
  Future<String> scriptContent(String fileKey) async {
    final norm = fileKey.replaceAll('\\', '/');
    final i = norm.lastIndexOf('/');
    final dir = i < 0 ? '' : norm.substring(0, i);
    final file = i < 0 ? norm : norm.substring(i + 1);
    final d = await request('GET', '/api/scripts/detail',
        query: {'path': dir, 'file': file, '_t': '${DateTime.now().millisecondsSinceEpoch}'});
    if (d is String) return d;
    if (d is Map) return (d['content'] ?? d['data'] ?? '').toString();
    return '$d';
  }

  /// 保存：`PUT /api/scripts {filename, path, content}`；新建用 POST 同名接口。
  Future<void> saveScript(String fileKey, String content, {bool create = false}) async {
    final norm = fileKey.replaceAll('\\', '/');
    final i = norm.lastIndexOf('/');
    final dir = i < 0 ? '' : norm.substring(0, i);
    final file = i < 0 ? norm : norm.substring(i + 1);
    final body = {'filename': file, 'path': dir, 'content': content};
    await request(create ? 'POST' : 'PUT', '/api/scripts', body: body);
  }

  /// 直接运行脚本（会把 content 写进临时文件再执行）。
  Future<void> runScript(String fileKey, {String? content}) async {
    final norm = fileKey.replaceAll('\\', '/');
    final i = norm.lastIndexOf('/');
    final dir = i < 0 ? '' : norm.substring(0, i);
    final file = i < 0 ? norm : norm.substring(i + 1);
    await request('PUT', '/api/scripts/run', body: {
      'filename': file,
      'path': dir,
      if (content != null) 'content': content,
    });
  }

  // ---------------------------------------------------------------- 日志

  Future<List> logs() async {
    final d = await request('GET', '/api/logs');
    if (d is List) return d;
    if (d is Map && d['data'] is List) return d['data'] as List;
    return <dynamic>[];
  }

  /// 日志分片：`GET /api/logs/detail?path=&file=&offset=&limit=&tail=`
  Future<LogChunk> logDetail({
    required String path,
    required String file,
    int? offset,
    int? limit,
    bool tail = true,
  }) async {
    final d = await request('GET', '/api/logs/detail', query: {
      'path': path,
      'file': file,
      if (offset != null) 'offset': '$offset',
      if (limit != null) 'limit': '$limit',
      'tail': tail ? 'true' : 'false',
      '_t': '${DateTime.now().millisecondsSinceEpoch}',
    });
    return LogChunk.from(d);
  }

  Future<void> deleteLogs({required String path, required String file, String type = 'file'}) async {
    await request('DELETE', '/api/logs', body: {'filename': file, 'path': path, 'type': type});
  }

  // ---------------------------------------------------------------- OpenAPI 应用

  Future<void> createApp(String name, List<String> scopes) async {
    await request('POST', '/api/apps', body: {'name': name, 'scopes': scopes});
  }

  Future<void> deleteApps(List ids) async {
    await request('DELETE', '/api/apps', body: _idsOf(ids));
  }

  // ---------------------------------------------------------------- 安全 / 两步验证

  /// 修改用户名 / 密码（会让所有已登录会话失效）。
  Future<void> updateAccount(String username, String password) async {
    await request('PUT', '/api/user', body: {'username': username, 'password': password});
  }

  /// 两步验证初始化：GET /api/user/two-factor/init → {secret, ...}
  Future<Map<String, dynamic>> twoFactorInit() async {
    final d = await request('GET', '/api/user/two-factor/init');
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{'raw': '$d'};
  }

  Future<void> twoFactorActivate(String code) async {
    await request('PUT', '/api/user/two-factor/active', body: {'code': code});
  }

  Future<void> twoFactorDeactivate() async {
    await request('PUT', '/api/user/two-factor/deactivate', body: {});
  }

  Future<List<Map<String, dynamic>>> loginLogs() async {
    final d = await request('GET', '/api/user/login-log');
    final list = d is List ? d : (d is Map && d['data'] is List ? d['data'] as List : <dynamic>[]);
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// 通知配置（扁平对象，字段随面板版本变化，所以按「原始 key/value 泛化编辑」处理）。
  Future<Map<String, dynamic>> notification() async {
    final d = await request('GET', '/api/user/notification');
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  }

  /// 保存通知配置；面板保存时会立刻发一条测试通知，失败返回 400 + message。
  Future<void> saveNotification(Map<String, dynamic> data) async {
    await request('PUT', '/api/user/notification', body: data);
  }

  // ---------------------------------------------------------------- 单任务日志 / 运行实例

  Future<List<Map<String, dynamic>>> cronLogFiles(dynamic id) async {
    final d = await request('GET', '/api/crons/$id/logs');
    final list = d is List ? d : (d is Map && d['data'] is List ? d['data'] as List : <dynamic>[]);
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> cronInstances(dynamic id) async {
    final d = await request('GET', '/api/crons/$id/instances');
    final list = d is List ? d : (d is Map && d['data'] is List ? d['data'] as List : <dynamic>[]);
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> stopCronInstance(dynamic cronId, dynamic instanceId) async {
    await request('POST', '/api/crons/$cronId/instances/$instanceId/stop', body: {});
  }

  // ---------------------------------------------------------------- OpenAPI 令牌 / 应用

  /// 用 OpenAPI 应用的 client_id / client_secret 换 token（GET /api/auth/token）。
  Future<String> authToken(String clientId, String clientSecret) async {
    final d = await request('GET', '/api/auth/token',
        query: {'client_id': clientId, 'client_secret': clientSecret}, requiresAuth: false);
    final tok = d is Map ? (d['token'] ?? '').toString() : '';
    if (tok.isEmpty) throw QlException('未返回 token，检查 client_id / client_secret');
    return tok;
  }

  Future<void> updateApp(dynamic id, String name, List<String> scopes) async {
    await request('PUT', '/api/apps', body: {'id': _intOf(id), 'name': name, 'scopes': scopes});
  }

  Future<void> resetAppSecret(dynamic id) async {
    await request('PUT', '/api/apps/$id/reset-secret', body: {});
  }

  // ---------------------------------------------------------------- 订阅日志

  Future<LogChunk> subLog(dynamic id, {int? offset, int? limit, bool tail = true}) async {
    final d = await request('GET', '/api/subscriptions/$id/log', query: {
      if (offset != null) 'offset': '$offset',
      if (limit != null) 'limit': '$limit',
      'tail': tail ? 'true' : 'false',
      '_t': '${DateTime.now().millisecondsSinceEpoch}',
    });
    return LogChunk.from(d);
  }

  Future<List<Map<String, dynamic>>> subLogFiles(dynamic id) async {
    final d = await request('GET', '/api/subscriptions/$id/logs');
    final list = d is List ? d : (d is Map && d['data'] is List ? d['data'] as List : <dynamic>[]);
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // ---------------------------------------------------------------- 系统运维

  Future<Map<String, dynamic>> systemConfig() async {
    final d = await request('GET', '/api/system/config');
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  }

  /// 通用配置写入：endpoint 如 log-remove-frequency / cron-concurrency / timezone / panel-title ...
  Future<void> systemConfigPut(String endpoint, Map<String, dynamic> body) async {
    await request('PUT', '/api/system/config/$endpoint', body: body);
  }

  Future<void> cleanDependence(String type) async {
    await request('PUT', '/api/system/config/dependence-clean', body: {'type': type});
  }

  /// 检查面板更新（PUT /api/system/update-check）。
  Future<dynamic> checkUpdate() async {
    return request('PUT', '/api/system/update-check', body: {});
  }

  Future<void> reloadPanel(String type) async {
    await request('PUT', '/api/system/reload', body: {'type': type});
  }

  Future<void> sendNotify(String title, String content) async {
    await request('PUT', '/api/system/notify', body: {'title': title, 'content': content});
  }

  /// 命令调试：PUT /api/system/command-run {command}，返回纯文本输出。
  Future<String> commandRun(String command) async {
    final d = await request('PUT', '/api/system/command-run', body: {'command': command});
    if (d is String) return d;
    if (d is Map) return (d['output'] ?? d['data'] ?? d['content'] ?? d.toString()).toString();
    return '$d';
  }

  Future<void> commandStop(String command) async {
    await request('PUT', '/api/system/command-stop', body: {'command': command});
  }

  Future<String> systemLog() async {
    final d = await request('GET', '/api/system/log', query: {
      'limit': '2000',
      '_t': '${DateTime.now().millisecondsSinceEpoch}',
    });
    if (d is String) return d;
    if (d is Map) return (d['log'] ?? d['content'] ?? d['data'] ?? d.toString()).toString();
    return '$d';
  }

  Future<void> deleteSystemLog() async {
    await request('DELETE', '/api/system/log');
  }

  // ---------------------------------------------------------------- 脚本：新建 / 重命名 / 删除

  Future<void> scriptMkdir(String dir, String directory) async {
    await request('POST', '/api/scripts',
        body: {'filename': directory, 'path': dir, 'directory': directory});
  }

  Future<void> scriptRename(String dir, String filename, String newFilename) async {
    await request('PUT', '/api/scripts/rename',
        body: {'filename': filename, 'path': dir, 'newFilename': newFilename});
  }

  Future<void> scriptDelete(String dir, String filename, {String type = 'file'}) async {
    await request('DELETE', '/api/scripts',
        body: {'filename': filename, 'path': dir, 'type': type});
  }

  // ---------------------------------------------------------------- 原始字节（下载 / 导出）

  /// 发一次请求拿原始 Response（用于二进制下载、tgz 导出这类非 JSON 返回）。
  Future<http.Response> sendRaw(
    String method,
    String path, {
    dynamic body,
    Map<String, String>? query,
    String contentType = 'application/json',
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final headers = <String, String>{
      'Accept': '*/*',
      'User-Agent': userAgent,
      'Content-Type': contentType,
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    final payload = body == null ? null : utf8.encode(jsonEncode(body));
    late http.Response resp;
    try {
      const t = Duration(seconds: 120);
      switch (method) {
        case 'GET':
          resp = await http.get(uri, headers: headers).timeout(t);
          break;
        case 'POST':
          resp = await http.post(uri, headers: headers, body: payload).timeout(t);
          break;
        case 'PUT':
          resp = await http.put(uri, headers: headers, body: payload).timeout(t);
          break;
        default:
          resp = await http.delete(uri, headers: headers, body: payload).timeout(t);
      }
    } catch (e) {
      throw QlException('网络错误: $e');
    }
    final ct = resp.headers['content-type'] ?? '';
    if (ct.contains('application/json') && resp.bodyBytes.length < 262144) {
      try {
        final j = jsonDecode(utf8.decode(resp.bodyBytes));
        if (j is Map && j['code'] != null && '${j['code']}' != '200') {
          throw QlException((j['message'] ?? '请求失败(${j['code']})').toString(),
              int.tryParse('${j['code']}') ?? 0);
        }
      } catch (e) {
        if (e is QlException) rethrow;
      }
    }
    if (resp.statusCode == 401) throw QlException('登录已失效，请重新登录', 401);
    return resp;
  }

  Future<Uint8List> scriptDownload(String dir, String filename) async {
    final resp = await sendRaw('POST', '/api/scripts/download',
        body: {'filename': filename, 'path': dir});
    return Uint8List.fromList(resp.bodyBytes);
  }

  /// 上传脚本：multipart POST /api/scripts，字段 filename / path / file。
  Future<void> scriptUpload(String dir, String filename, Uint8List bytes) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/scripts'));
    req.headers.addAll({
      'Accept': 'application/json',
      'User-Agent': userAgent,
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    });
    req.fields['filename'] = filename;
    req.fields['path'] = dir;
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final streamed = await req.send().timeout(const Duration(seconds: 120));
    final resp = await http.Response.fromStream(streamed);
    if (resp.statusCode == 401) throw QlException('登录已失效，请重新登录', 401);
    try {
      final j = jsonDecode(utf8.decode(resp.bodyBytes));
      if (j is Map && j['code'] != null && '${j['code']}' != '200') {
        throw QlException((j['message'] ?? '上传失败').toString(), int.tryParse('${j['code']}') ?? 0);
      }
    } catch (e) {
      if (e is QlException) rethrow;
    }
  }

  /// 导出面板数据（tar.gz）：PUT /api/system/data/export {type:[...]}
  Future<Uint8List> exportData(List<String> types) async {
    final resp = await sendRaw('PUT', '/api/system/data/export', body: {'type': types});
    return Uint8List.fromList(resp.bodyBytes);
  }

  /// 导入面板数据（tar.gz）：multipart PUT /api/system/data/import，字段名 data。
  Future<void> importData(Uint8List bytes, {String filename = 'data.tgz'}) async {
    final req = http.MultipartRequest('PUT', Uri.parse('$baseUrl/api/system/data/import'));
    req.headers.addAll({
      'Accept': 'application/json',
      'User-Agent': userAgent,
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    });
    req.files.add(http.MultipartFile.fromBytes('data', bytes, filename: filename));
    final streamed = await req.send().timeout(const Duration(seconds: 180));
    final resp = await http.Response.fromStream(streamed);
    if (resp.statusCode == 401) throw QlException('登录已失效，请重新登录', 401);
    try {
      final j = jsonDecode(utf8.decode(resp.bodyBytes));
      if (j is Map && j['code'] != null && '${j['code']}' != '200') {
        throw QlException((j['message'] ?? '导入失败').toString(), int.tryParse('${j['code']}') ?? 0);
      }
    } catch (e) {
      if (e is QlException) rethrow;
    }
  }

  /// 命令调试真流式：PUT /api/system/command-run，逐块吐出服务端输出。
  Stream<String> commandRunStream(String command) async* {
    final client = http.Client();
    try {
      final req = http.Request('PUT', Uri.parse('$baseUrl/api/system/command-run'));
      req.headers.addAll({
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'text/plain, */*',
        'User-Agent': userAgent,
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      });
      req.bodyBytes = utf8.encode(jsonEncode({'command': command}));
      final resp = await client.send(req).timeout(const Duration(seconds: 30));
      if (resp.statusCode == 401) throw QlException('登录已失效，请重新登录', 401);
      yield* resp.stream.transform(utf8.decoder);
    } on QlException {
      rethrow;
    } catch (e) {
      throw QlException('执行失败: $e');
    } finally {
      client.close();
    }
  }

  // ---------------------------------------------------------------- 版本工具

  /// 比较面板版本号（忽略前缀 v/后缀），返回 a 是否 >= b。
  static bool versionAtLeast(String? version, String minVersion) {
    int? num(String s) {
      final m = RegExp(r'v?(\d+)\.(\d+)(?:\.(\d+))?').firstMatch(s.trim());
      if (m == null) return null;
      final major = int.parse(m.group(1)!);
      final minor = int.parse(m.group(2)!);
      final patch = int.tryParse(m.group(3) ?? '0') ?? 0;
      return major * 1000000 + minor * 1000 + patch;
    }

    final a = num(version ?? '');
    final b = num(minVersion);
    if (a == null || b == null) return false;
    return a >= b;
  }
}
