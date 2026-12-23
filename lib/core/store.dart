import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ql_api.dart';

/// 面板账号。不限数量、不限历史记录。
class Account {
  String name;
  String url;
  String token;
  String username;
  int lastUsed;

  Account({
    required this.name,
    required this.url,
    required this.token,
    required this.username,
    this.lastUsed = 0,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'url': url,
        'token': token,
        'username': username,
        'lastUsed': lastUsed,
      };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        name: (j['name'] ?? '').toString(),
        url: (j['url'] ?? '').toString(),
        token: (j['token'] ?? '').toString(),
        username: (j['username'] ?? '').toString(),
        lastUsed: int.tryParse('${j['lastUsed'] ?? 0}') ?? 0,
      );
}

late AppStore store;

class AppStore extends ChangeNotifier {
  List<Account> accounts;
  int current;
  int themeIndex; // 0 跟随系统 / 1 浅色(默认) / 2 深色
  double fontScale;

  AppStore(this.accounts, this.current, this.themeIndex, [this.fontScale = 1.0]);

  Account? get account =>
      (current >= 0 && current < accounts.length) ? accounts[current] : null;

  bool get loggedIn => account != null && account!.token.isNotEmpty;

  QlApi get api => QlApi(baseUrl: account?.url ?? '', token: account?.token ?? '');

  ThemeMode get themeMode {
    switch (themeIndex) {
      case 0:
        return ThemeMode.system;
      case 2:
        return ThemeMode.dark;
      default:
        return ThemeMode.light;
    }
  }

  Future<void> _persist() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
        'ql_accounts', jsonEncode(accounts.map((e) => e.toJson()).toList()));
    await sp.setInt('ql_current', current);
    await sp.setInt('ql_theme', themeIndex);
    await sp.setDouble('ql_font_scale', fontScale);
  }

  Future<void> addAccount(Account a) async {
    a.lastUsed = DateTime.now().millisecondsSinceEpoch;
    final i = accounts.indexWhere((x) => x.url == a.url && x.username == a.username);
    if (i >= 0) {
      accounts[i] = a;
      current = i;
    } else {
      accounts.add(a);
      current = accounts.length - 1;
    }
    await _persist();
    notifyListeners();
  }

  Future<void> importAccounts(List<Account> list) async {
    for (final a in list) {
      final i = accounts.indexWhere((x) => x.url == a.url && x.username == a.username);
      if (i >= 0) {
        accounts[i] = a;
      } else {
        accounts.add(a);
      }
    }
    if (current < 0 && accounts.isNotEmpty) current = 0;
    await _persist();
    notifyListeners();
  }

  Future<void> switchTo(int i) async {
    if (i < 0 || i >= accounts.length) return;
    current = i;
    accounts[i].lastUsed = DateTime.now().millisecondsSinceEpoch;
    await _persist();
    notifyListeners();
  }

  Future<void> removeAt(int i) async {
    if (i < 0 || i >= accounts.length) return;
    accounts.removeAt(i);
    if (accounts.isEmpty) {
      current = -1;
    } else if (current >= accounts.length) {
      current = accounts.length - 1;
    } else if (i < current) {
      current -= 1;
    }
    await _persist();
    notifyListeners();
  }

  /// 只清当前面板的登录态，账号仍留在历史列表里。
  Future<void> logoutCurrent() async {
    final a = account;
    if (a == null) return;
    a.token = '';
    await _persist();
    notifyListeners();
  }

  Future<void> setTheme(int i) async {
    themeIndex = i;
    await _persist();
    notifyListeners();
  }

  Future<void> setFontScale(double s) async {
    fontScale = s.clamp(0.85, 1.3);
    await _persist();
    notifyListeners();
  }

  static Future<AppStore> load() async {
    final sp = await SharedPreferences.getInstance();
    var list = <Account>[];
    final raw = sp.getString('ql_accounts');
    if (raw != null && raw.isNotEmpty) {
      try {
        final d = jsonDecode(raw);
        if (d is List) {
          list = d
              .whereType<Map>()
              .map((e) => Account.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      } catch (_) {}
    }
    final cur = sp.getInt('ql_current') ?? 0;
    final theme = sp.getInt('ql_theme') ?? 1; // 默认浅色，和原版一致
    final scale = sp.getDouble('ql_font_scale') ?? 1.0;
    final idx = list.isEmpty ? -1 : (cur >= 0 && cur < list.length ? cur : 0);
    return AppStore(list, idx, theme, scale);
  }
}
