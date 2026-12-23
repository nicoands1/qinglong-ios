import 'package:flutter/material.dart';

import 'core/net_permission.dart';
import 'core/store.dart';
import 'core/ui.dart';
import 'pages/cron_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/env_page.dart';
import 'pages/login_page.dart';
import 'pages/more_page.dart';
import 'pages/script_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  store = await AppStore.load();
  // 启动就发一次 mDNS 组播，确保 iOS 本地网络权限弹窗一定会出现
  nudgeLocalNetworkPermission();
  runApp(const QlApp());
}

class QlApp extends StatelessWidget {
  const QlApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, __) {
        final seed = const Color(0xFF2F6BFF);
        return MaterialApp(
          title: '青龙助手',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.light),
          darkTheme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.dark),
          themeMode: store.themeMode,
          home: store.loggedIn
              ? HomeShell(key: ValueKey('${store.account?.url}|${store.account?.username}'))
              : const LoginPage(),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pages = <Widget>[
    DashboardPage(),
    CronPage(),
    EnvPage(),
    ScriptPage(),
    MorePage(),
  ];

  void _openAccountSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) {
        return StatefulBuilder(builder: (c, setLocal) {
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
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  for (var i = 0; i < list.length; i++)
                    ListTile(
                      leading: Icon(
                        i == store.current
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: i == store.current ? Theme.of(c).colorScheme.primary : null,
                      ),
                      title: Text(list[i].name.isEmpty ? list[i].url : list[i].name),
                      subtitle: Text('${list[i].username}@${list[i].url}',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final ok = await confirmDialog(
                              c, '删除账号', '确定删除「${list[i].name.isEmpty ? list[i].url : list[i].name}」吗？');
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
                    leading: const Icon(Icons.add),
                    title: const Text('添加账号'),
                    onTap: () {
                      Navigator.of(c).pop();
                      Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const LoginPage()));
                    },
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openAccountSheet,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  (store.account?.name.isNotEmpty ?? false)
                      ? store.account!.name
                      : (store.account?.url ?? '青龙助手'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: '切换账号',
            icon: const Icon(Icons.swap_horiz),
            onPressed: _openAccountSheet,
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: '首页'),
          NavigationDestination(icon: Icon(Icons.schedule_outlined), selectedIcon: Icon(Icons.schedule), label: '任务'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: '变量'),
          NavigationDestination(icon: Icon(Icons.code_outlined), selectedIcon: Icon(Icons.code), label: '脚本'),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: '更多'),
        ],
      ),
    );
  }
}
