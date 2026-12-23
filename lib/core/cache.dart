/// 极简内存缓存：给重接口做 stale-while-revalidate（先显旧数据，后台再刷新）。
class MemCache {
  static final Map<String, dynamic> _m = {};

  static T? get<T>(String key) {
    final v = _m[key];
    return v is T ? v : null;
  }

  static void put(String key, dynamic value) {
    _m[key] = value;
  }

  static void clear() => _m.clear();
}
