import 'package:flutter/material.dart';

import '../core/net_permission.dart';
import '../core/ql_api.dart';
import '../core/store.dart';
import '../core/ui.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _urlCtrl = TextEditingController(text: 'http://1.1.1.1:5700');
  final _userCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    nudgeLocalNetworkPermission();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _pwdCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  String _defaultName(String url) {
    final host = Uri.tryParse(url)?.host ?? url;
    return host.isEmpty ? url : host;
  }

  Future<void> _save(Account a) async {
    await store.addAccount(a);
    if (!mounted) return;
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _doLogin() async {
    final url = QlApi.normalizeUrl(_urlCtrl.text);
    final username = _userCtrl.text.trim();
    final password = _pwdCtrl.text;
    if (url.isEmpty || username.isEmpty || password.isEmpty) {
      toast(context, '请填写面板地址、用户名、密码');
      return;
    }
    setState(() => _busy = true);
    try {
      final api = QlApi(baseUrl: url);
      Map<String, dynamic> data;
      try {
        data = await api.login(username, password);
      } on QlException catch (e) {
        if (e.code != 420) rethrow;
        // 420 = 面板开启了两步验证，需要输入 6 位验证码再走 two-factor/login
        if (!mounted) return;
        final code = await promptDialog(context, '两步验证',
            hint: '输入认证器上的 6 位验证码', maxLines: 1);
        if (code == null || code.trim().isEmpty) return;
        data = await api.twoFactorLogin(code.trim(), username, password);
      }
      final tok = (data['token'] ?? data['jwt'] ?? '').toString();
      if (tok.isEmpty) {
        throw QlException('登录成功但未返回 token');
      }
      String name = _nameCtrl.text.trim();
      if (name.isEmpty) name = _defaultName(url);
      await _save(Account(name: name, url: url, token: tok, username: username));
    } catch (e) {
      if (!mounted) return;
      toast(context, '登录失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _tokenLogin() async {
    final url = QlApi.normalizeUrl(_urlCtrl.text);
    if (url.isEmpty) {
      toast(context, '请先填写面板地址');
      return;
    }
    final tok = await promptDialog(context, '粘贴 Token',
        hint: '面板抓包里的 token，不含 Bearer 前缀', maxLines: 3);
    if (tok == null || tok.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final api = QlApi(baseUrl: url, token: tok.trim());
      final u = await api.user();
      String name = _nameCtrl.text.trim();
      if (name.isEmpty) name = _defaultName(url);
      await _save(Account(
          name: name, url: url, token: tok.trim(), username: (u['username'] ?? '').toString()));
    } catch (e) {
      if (!mounted) return;
      toast(context, 'Token 无效: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// OpenAPI 应用登录：用 client_id / client_secret 换 token（GET /api/auth/token）
  Future<void> _openApiLogin() async {
    final url = QlApi.normalizeUrl(_urlCtrl.text);
    if (url.isEmpty) {
      toast(context, '请先填写面板地址');
      return;
    }
    final idCtrl = TextEditingController();
    final secCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ClientID / ClientSecret 登录'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('在面板「系统设置 → 应用设置」里创建应用后拿到的 Client ID 与 Secret。',
                style: TextStyle(fontSize: 12)),
            const SizedBox(height: 10),
            TextField(
              controller: idCtrl,
              decoration: const InputDecoration(
                  labelText: 'Client ID', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: secCtrl,
              decoration: const InputDecoration(
                  labelText: 'Client Secret', border: OutlineInputBorder(), isDense: true),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('登录')),
        ],
      ),
    );
    if (ok != true) return;
    final cid = idCtrl.text.trim();
    final sec = secCtrl.text.trim();
    if (cid.isEmpty || sec.isEmpty) {
      toast(context, 'Client ID / Secret 都不能为空');
      return;
    }
    setState(() => _busy = true);
    try {
      final api = QlApi(baseUrl: url);
      final tok = await api.authToken(cid, sec);
      String name = _nameCtrl.text.trim();
      if (name.isEmpty) name = _defaultName(url);
      await _save(Account(
          name: name, url: url, token: tok, username: 'openapi:${cid.substring(0, cid.length > 8 ? 8 : cid.length)}'));
    } catch (e) {
      if (!mounted) return;
      toast(context, '登录失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
          children: [
            Icon(Icons.dns, size: 56, color: cs.primary),
            const SizedBox(height: 12),
            const Center(
              child: Text('青龙助手', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text('多面板 · 无账号上限', style: TextStyle(color: Theme.of(context).hintColor)),
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: '面板地址（支持中文域名）',
                hintText: 'http://1.1.1.1:5700',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.link),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _userCtrl,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: '用户名',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _pwdCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: '密码',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: '备注名（可选）',
                hintText: '不填则用面板域名',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.label_outline),
              ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _busy ? null : _doLogin,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: _busy
                  ? const SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('登录'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _busy ? null : _tokenLogin,
                    child: const Text('粘贴 Token'),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: _busy ? null : _openApiLogin,
                    child: const Text('ClientID/Secret'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '· 面板开了两步验证：登录时自动弹验证码输入框\n'
              '· 中文域名会自动转 xn-- 再请求\n'
              '· UA 固定带 iOS，token 记在面板的移动端槽位，不挤掉电脑端登录',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.6, color: Theme.of(context).hintColor),
            ),
          ],
        ),
      ),
    );
  }
}
