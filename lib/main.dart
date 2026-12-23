import 'package:flutter/material.dart';

import 'core/net_permission.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'pages/config_page.dart';
import 'pages/cron_page.dart';
import 'pages/env_page.dart';
import 'pages/login_page.dart';
import 'pages/profile_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  store = await AppStore.load();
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
        return MaterialApp(
          title: '青龙助手',
          debugShowCheckedModeBanner: false,
          theme: buildQlTheme(Brightness.light),
          darkTheme: buildQlTheme(Brightness.dark),
          themeMode: store.themeMode,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(store.fontScale)),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: store.loggedIn ? const HomeShell() : const LoginPage(),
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
    CronPage(),
    EnvPage(),
    ConfigPage(),
    ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.event_note_outlined),
            activeIcon: Icon(Icons.event_note, color: kQlGreen),
            label: '定时任务',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.tune),
            activeIcon: Icon(Icons.tune, color: kQlGreen),
            label: '环境变量',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.folder_outlined),
            activeIcon: Icon(Icons.folder, color: kQlGreen),
            label: '配置文件',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person, color: kQlGreen),
            label: '我的',
          ),
        ],
      ),
    );
  }
}
