import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/widgets.dart';
import 'app_page.dart';
import 'dep_page.dart';
import 'log_page.dart';
import 'login_page.dart';
import 'more_page.dart';
import 'notification_page.dart';
import 'script_page.dart';
import 'security_page.dart';
import 'sub_page.dart';
import 'system_page.dart';

/// 账号切换 / 管理弹层：不限个数。
void openAccountSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(builder: (c, setLocal) {
      final list = store.accounts;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text('切换账号（${list.length} 个，不设上限）',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              for (var i = 0; i < list.length; i++)
                ListTile(
                  dense: true,
                  leading: Icon(
                    i == store.current ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: i == store.current ? kQlGreen : null,
                  ),
                  title: Text(list[i].name.isEmpty ? list[i].url : list[i].name),
                  subtitle: Text('${list[i].username}@${list[i].url}',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final ok = await confirmDialog(c, '删除账号',
                          '确定删除「${list[i].name.isEmpty ? list[i].url : list[i].name}」吗？');
                      if (!ok) return;
                      await store.removeAt(i);
                      if (c.mounted) Navigator.of(c).pop();
                    },
                  ),
                  onTap: () async {
                    await store.switchTo(i);
                    if (c.mounted) Navigator.of(c).pop();
                  },
                ),
              const Divider(height: 1),
              ListTile(
                dense: true,
                leading: const Icon(Icons.add),
                title: const Text('添加账号'),
                onTap: () {
                  Navigator.of(c).pop();
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginPage()));
                },
              ),
            ],
          ),
        ),
      );
    }),
  );
}

void _about(BuildContext context) {
  showAboutDialog(
    context: context,
    applicationName: '青龙助手',
    applicationVersion: '1.1.0',
    applicationLegalese: '基于青龙面板公开 API 的第三方客户端',
    children: const [
      SizedBox(height: 12),
      Text(
        '· 多面板 / 账号无上限\n'
        '· 订阅、脚本、依赖、日志、通知、两步验证、系统运维、JSON 备份\n'
        '· 数据只发往你自己填写的青龙面板，无第三方中转',
        style: TextStyle(fontSize: 12, height: 1.6),
      ),
    ],
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  void _push(BuildContext context, Widget w) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  }

  String _hostOf(String url) {
    final h = Uri.tryParse(url)?.host ?? url;
    return h.isEmpty ? url : h;
  }

  Future<void> _pickFont(BuildContext context) async {
    var v = store.fontScale;
    final r = await showDialog<double>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: const Text('字体大小'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${(v * 100).round()}%', style: const TextStyle(fontSize: 16)),
              Slider(
                value: v,
                min: 0.85,
                max: 1.3,
                divisions: 9,
                activeColor: kQlGreen,
                label: '${(v * 100).round()}%',
                onChanged: (x) => setLocal(() => v = x),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.of(c).pop(v), child: const Text('确定')),
          ],
        ),
      ),
    );
    if (r != null) await store.setFontScale(r);
  }

  Future<void> _pickTheme(BuildContext context) async {
    final cur = store.themeIndex;
    final r = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('主题'),
        children: [
          for (final it in const [(1, '浅色（原版样式）'), (2, '深色'), (0, '跟随系统')])
            RadioListTile<int>(
              value: it.$1,
              groupValue: cur,
              activeColor: kQlGreen,
              title: Text(it.$2),
              onChanged: (v) => Navigator.of(c).pop(v),
            ),
        ],
      ),
    );
    if (r != null) await store.setTheme(r);
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await confirmDialog(context, '退出当前账号',
        '只清掉当前面板的登录态，历史账号仍保留在切换列表里，可随时重新登录。');
    if (!ok) return;
    await store.logoutCurrent();
  }

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 5, 14, 5),
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF0F1F3)),
      ),
      child: child,
    );
  }

  Widget _item(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: kQlGreen, size: 26),
              const SizedBox(height: 7),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF2B2F33))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grid(List<List<Widget>> rows) {
    return Column(children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const SizedBox(height: 4),
        Row(children: rows[i]),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final a = store.account;
    final host = a == null ? '' : _hostOf(a.url);
    final title = (a == null || a.name.isEmpty) ? host : a.name;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Theme(
      data: buildQlTheme(Brightness.light),
      child: Scaffold(
      backgroundColor: dark ? const Color(0xFF14161A) : const Color(0xFFF4F5F7),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // 顶部渐绿头部：头像 + 账号 + 一句诗
          Container(
            padding: const EdgeInsets.fromLTRB(16, 58, 16, 22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? const [Color(0xFF1E3A31), Color(0xFF14161A)]
                    : const [Color(0xFFD9F2E6), Color(0xFFF4F5F7)],
              ),
            ),
            child: InkWell(
              onTap: () => openAccountSheet(context),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: kQlGreen,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text('青龙',
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text('青烟翠雾罩轻盈，飞絮游丝无定。',
                            style: TextStyle(
                                fontSize: 12,
                                color: dark ? Colors.white54 : const Color(0xFF8A9099))),
                      ],
                    ),
                  ),
                  Icon(Icons.swap_horiz,
                      size: 20, color: dark ? Colors.white54 : const Color(0xFF8A9099)),
                ],
              ),
            ),
          ),
          // 订阅 / 脚本 / 依赖
          _card(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              _item(Icons.rss_feed, '订阅管理', () => _push(context, const SubPage())),
              _item(Icons.description_outlined, '脚本管理', () => _push(context, const ScriptHostPage())),
              _item(Icons.widgets_outlined, '依赖管理', () => _push(context, const DepPage())),
            ]),
          ),
          _card(
            child: InkWell(
              onTap: () => _about(context),
              child: const Row(children: [
                Expanded(child: Text('APP功能介绍', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                Icon(Icons.chevron_right, size: 20, color: Color(0xFFC5CAD1)),
              ]),
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('多账号设置', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(children: [
                  _item(Icons.all_inclusive, '多账号数', () => openAccountSheet(context)),
                  const Expanded(child: SizedBox()),
                  const Expanded(child: SizedBox()),
                ]),
              ],
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('高级功能', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                _grid([
                  [
                    _item(Icons.manage_search, '扫描依赖', () => _push(context, const DepPage())),
                    _item(Icons.format_size, '字体大小', () => _pickFont(context)),
                    _item(Icons.cloud_upload_outlined, '文件备份', () => _push(context, const BackupPage())),
                    _item(Icons.swap_vert, '账号排序', () => openAccountSheet(context)),
                  ],
                ]),
              ],
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('基础功能', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                _grid([
                  [
                    _item(Icons.layers_outlined, '任务日志', () => _push(context, const LogPage())),
                    _item(Icons.assignment_outlined, '登录日志', () => _push(context, const LoginLogPage())),
                    _item(Icons.settings_outlined, '应用设置', () => _push(context, const AppPage())),
                    _item(Icons.mail_outline, '通知设置', () => _push(context, const NotificationPage())),
                  ],
                  [
                    _item(Icons.lock_outline, '修改密码', () => _push(context, const SecurityPage())),
                    _item(Icons.timer_outlined, '日志设置', () => _push(context, const SystemPage())),
                    _item(Icons.verified_user_outlined, '系统设置', () => _push(context, const SystemPage())),
                    _item(Icons.info_outline, '关于软件', () => _about(context)),
                  ],
                ]),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: TextButton(
              onPressed: () => _pickTheme(context),
              child: Text('主题 · ${const ['跟随系统', '浅色', '深色'][store.themeIndex.clamp(0, 2)]}',
                  style: TextStyle(color: dark ? Colors.white54 : const Color(0xFF9AA0A6), fontSize: 12)),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => _logout(context),
              child: Text('退出当前账号',
                  style: TextStyle(color: dark ? Colors.white38 : const Color(0xFFB0B5BC), fontSize: 12)),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    ));
  }
}

/// 脚本管理挂到路由里：包一层带标题的 Scaffold。
class ScriptHostPage extends StatelessWidget {
  const ScriptHostPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('脚本管理')),
      body: const ScriptPage(),
    );
  }
}
