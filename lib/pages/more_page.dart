import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/store.dart';
import '../core/ui.dart';
import 'app_page.dart';
import 'config_page.dart';
import 'dep_page.dart';
import 'log_page.dart';
import 'login_page.dart';
import 'notification_page.dart';
import 'security_page.dart';
import 'sub_page.dart';
import 'system_page.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  void _push(BuildContext context, Widget w) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  }

  Future<void> _pickTheme(BuildContext context) async {
    final cur = store.themeIndex;
    final r = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('主题'),
        children: [
          for (final it in const [(0, '跟随系统'), (1, '浅色'), (2, '深色')])
            RadioListTile<int>(
              value: it.$1,
              groupValue: cur,
              title: Text(it.$2),
              onChanged: (v) => Navigator.of(c).pop(v),
            ),
        ],
      ),
    );
    if (r != null) await store.setTheme(r);
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await confirmDialog(context, '确认退出当前账号',
        '仅清掉当前面板的登录态，历史账号仍保留在切换列表里，可随时重新登录。');
    if (!ok) return;
    await store.logoutCurrent();
  }

  void _about(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: '青龙助手',
      applicationVersion: '1.0.1',
      applicationLegalese: '基于青龙面板公开 API 的第三方客户端（重建版）',
      children: const [
        SizedBox(height: 12),
        Text(
          '· 账号数量 / 历史记录不设上限\n'
          '· 多面板切换、批量操作、cron 生成器、JSON 备份\n'
          '· 接口: /api/user /api/system /api/envs /api/crons /api/scripts\n'
          '  /api/subscriptions /api/configs /api/dependencies /api/apps /api/logs',
          style: TextStyle(fontSize: 12, height: 1.6),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = store.account;
    return ListView(
      children: [
        if (a != null)
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(a.name.isEmpty ? a.url : a.name,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${a.username} @ ${a.url}'),
            trailing: TextButton(
              onPressed: () => _logout(context),
              child: const Text('退出'),
            ),
          ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.rss_feed),
          title: const Text('订阅管理'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const SubPage()),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: const Text('配置文件'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const ConfigPage()),
        ),
        ListTile(
          leading: const Icon(Icons.extension_outlined),
          title: const Text('依赖管理'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const DepPage()),
        ),
        ListTile(
          leading: const Icon(Icons.article_outlined),
          title: const Text('任务日志'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const LogPage()),
        ),
        ListTile(
          leading: const Icon(Icons.key_outlined),
          title: const Text('OpenAPI 应用'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const AppPage()),
        ),
        ListTile(
          leading: const Icon(Icons.notifications_active_outlined),
          title: const Text('通知设置（测试推送）'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const NotificationPage()),
        ),
        ListTile(
          leading: const Icon(Icons.verified_user_outlined),
          title: const Text('安全与两步验证'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const SecurityPage()),
        ),
        ListTile(
          leading: const Icon(Icons.settings_suggest_outlined),
          title: const Text('系统运维（面板设置/命令调试/系统日志）'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const SystemPage()),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.backup_outlined),
          title: const Text('备份与恢复（JSON）'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const BackupPage()),
        ),
        ListTile(
          leading: const Icon(Icons.palette_outlined),
          title: const Text('主题'),
          subtitle: Text(const ['跟随系统', '浅色', '深色'][store.themeIndex.clamp(0, 2)]),
          onTap: () => _pickTheme(context),
        ),
        ListTile(
          leading: const Icon(Icons.person_add_alt),
          title: const Text('添加账号'),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const LoginPage())),
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('关于'),
          onTap: () => _about(context),
        ),
        const SizedBox(height: 24),
        Center(
          child: Text('接口全部指向你自己填写的青龙面板，无第三方中转',
              style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
        ),
      ],
    );
  }
}

/// 避免与 main.dart 循环依赖：通过全局跳转打开登录页。
// ------------------------------------------------------------------ 备份页

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fill();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _fill() {
    final data = store.accounts.map((a) => a.toJson()).toList();
    _ctrl.text = const JsonEncoder.withIndent('  ').convert(data);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _ctrl.text));
    if (!mounted) return;
    toast(context, '已复制到剪贴板，妥善保存');
  }

  Future<void> _import() async {
    try {
      final d = jsonDecode(_ctrl.text.trim());
      if (d is! List) throw const FormatException('顶层必须是数组');
      final list = d
          .whereType<Map>()
          .map((e) => Account.fromJson(Map<String, dynamic>.from(e)))
          .where((a) => a.url.isNotEmpty && a.token.isNotEmpty)
          .toList();
      if (list.isEmpty) {
        throw const FormatException('没有有效账号（需要 url 与 token）');
      }
      await store.importAccounts(list);
      if (!mounted) return;
      _fill();
      toast(context, '已导入 ${list.length} 个账号');
    } catch (e) {
      if (!mounted) return;
      toast(context, '导入失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('备份与恢复')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _fill,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('重新生成'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copy,
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('复制备份'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _import,
                    icon: const Icon(Icons.restore, size: 18),
                    label: const Text('导入恢复'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TextField(
                controller: _ctrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '账号 JSON：导入时把备份内容粘贴到这里再点「导入恢复」',
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '导出内容含各面板 token（等价于登录态），请勿外传。',
              style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
            ),
          ],
        ),
      ),
    );
  }
}
