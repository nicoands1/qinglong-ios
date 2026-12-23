import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/ui.dart';

/// 安全中心：两步验证（TOTP 初始化 / 激活 / 解绑）、改用户名密码、登录日志。
class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});
  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  bool _loading = true;
  String? _error;
  String _username = '';
  bool _twoFactor = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final u = await store.api.user();
      final un = (u['username'] ?? store.account?.username ?? '').toString();
      final tf = u['twoFactorActivated'] == true || u['twoFactorActivated'] == 1 || '${u['twoFactorActivated']}' == 'true';
      if (!mounted) return;
      setState(() {
        _loading = false;
        _username = un;
        _twoFactor = tf;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _enableTwoFactor() async {
    setState(() => _busy = true);
    try {
      final init = await store.api.twoFactorInit();
      if (!mounted) return;
      // 面板返回通常含 secret（可能还有 otpauth 链接 / 二维码字段），原样展示
      final secret = (init['secret'] ?? init['key'] ?? '').toString();
      final lines = <String>[];
      if (secret.isNotEmpty) lines.add('密钥 secret：$secret');
      for (final e in init.entries) {
        if (e.key == 'secret' || e.key == 'key') continue;
        final v = '${e.value}';
        if (v.isEmpty || v == 'null') continue;
        lines.add('${e.key}：${v.length > 200 ? '${v.substring(0, 200)}…' : v}');
      }
      if (!mounted) return;
      final codeCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('开启两步验证'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('1. 在认证器（Google Authenticator / 1Password / 微软 Authenticator）里添加账号，输入下面的密钥；\n'
                    '2. 输入认证器生成的 6 位验证码完成激活。',
                    style: TextStyle(fontSize: 12, height: 1.5)),
                const SizedBox(height: 10),
                SelectableText(lines.isEmpty ? '(面板未返回 secret，直接输入验证码即可)' : lines.join('\n'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                      labelText: '6 位验证码', border: OutlineInputBorder(), counterText: ''),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('激活')),
          ],
        ),
      );
      if (ok != true) return;
      final code = codeCtrl.text.trim();
      if (code.isEmpty) {
        if (mounted) toast(context, '验证码不能为空');
        return;
      }
      await store.api.twoFactorActivate(code);
      if (!mounted) return;
      toast(context, '两步验证已开启');
      _load();
    } catch (e) {
      if (!mounted) return;
      toast(context, '失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableTwoFactor() async {
    final ok = await confirmDialog(context, '关闭两步验证', '关闭后登录只校验用户名密码，确定吗？');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await store.api.twoFactorDeactivate();
      if (!mounted) return;
      toast(context, '已关闭两步验证');
      _load();
    } catch (e) {
      if (!mounted) return;
      toast(context, '失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeAccount() async {
    final userCtrl = TextEditingController(text: _username);
    final pwdCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('修改用户名 / 密码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: userCtrl,
              decoration: const InputDecoration(labelText: '用户名', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pwdCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: '新密码', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            const Text('修改后所有已登录会话（含本机）都会失效，需要重新登录。',
                style: TextStyle(fontSize: 11)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('保存')),
        ],
      ),
    );
    if (ok != true) return;
    final un = userCtrl.text.trim();
    final pw = pwdCtrl.text;
    if (un.isEmpty || pw.isEmpty) {
      if (mounted) toast(context, '用户名与密码都不能为空');
      return;
    }
    setState(() => _busy = true);
    try {
      await store.api.updateAccount(un, pw);
      if (!mounted) return;
      toast(context, '已修改，请重新登录');
      await store.logoutCurrent();
    } catch (e) {
      if (!mounted) return;
      toast(context, '失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('安全与两步验证'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off, size: 42),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('重试')),
                      ],
                    ),
                  ),
                )
              : ListView(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: const Text('当前账号'),
                      subtitle: Text(_username.isEmpty ? '-' : _username),
                    ),
                    ListTile(
                      leading: Icon(_twoFactor ? Icons.verified_user : Icons.gpp_maybe_outlined,
                          color: _twoFactor ? Colors.green : Colors.orange),
                      title: Text('两步验证：${_twoFactor ? '已开启' : '未开启'}'),
                      subtitle: const Text('TOTP，6 位动态码；开启后登录会多一步验证码'),
                      trailing: _busy
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : FilledButton(
                              onPressed: _twoFactor ? _disableTwoFactor : _enableTwoFactor,
                              child: Text(_twoFactor ? '关闭' : '开启'),
                            ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.password_outlined),
                      title: const Text('修改用户名 / 密码'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _changeAccount,
                    ),
                    ListTile(
                      leading: const Icon(Icons.history),
                      title: const Text('登录日志'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const LoginLogPage())),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        '接口：GET/PUT /api/user · GET /api/user/two-factor/init · PUT /api/user/two-factor/active · '
                        'PUT /api/user/two-factor/deactivate · GET /api/user/login-log',
                        style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, height: 1.5),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class LoginLogPage extends StatefulWidget {
  const LoginLogPage({super.key});
  @override
  State<LoginLogPage> createState() => _LoginLogPageState();
}

class _LoginLogPageState extends State<LoginLogPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = store.api.loginLogs();
  }

  void _reload() {
    setState(() {
      _future = store.api.loginLogs();
    });
  }

  String _line(Map<String, dynamic> m) {
    final parts = <String>[];
    for (final k in const ['ip', 'address', 'platform', 'system', 'status', 'username']) {
      final v = m[k];
      if (v != null && '$v'.isNotEmpty) parts.add('$k=$v');
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('登录日志'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _reload)],
      ),
      body: FutureView<List<Map<String, dynamic>>>(
        future: _future,
        onRetry: _reload,
        builder: (context, list) {
          if (list.isEmpty) return const EmptyHint('暂无登录记录');
          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              try {
                await _future;
              } catch (_) {}
            },
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (c, i) {
                final m = list[i];
                final t = m['time'] ?? m['timestamp'] ?? m['createdAt'] ?? m['created_at'];
                final line = _line(m);
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.login, size: 20),
                  title: Text(fmtTime(t), style: const TextStyle(fontSize: 14)),
                  subtitle: Text(line.isEmpty ? '${m['raw'] ?? m}' : line,
                      style: const TextStyle(fontSize: 12)),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
