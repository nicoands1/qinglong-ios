import 'dart:convert';
import 'package:qinglong_app/utils/sp_utils.dart';
import 'task_view_logic.dart';

/// 按面板地址隔离的本地存储：视图配置、任务备注、标签本地镜像。
class TaskExtraStore {
  static String _kViews(String scope) => 'qlx_views_$scope';
  static String _kNotes(String scope) => 'qlx_notes_$scope';
  static String _kLabels(String scope) => 'qlx_labels_$scope';
  static String _kActiveView(String scope) => 'qlx_active_view_$scope';

  static String decodeKey(String raw) {
    try {
      return utf8.decode(base64Url.decode(base64Url.normalize(raw)));
    } catch (_) {
      return raw.hashCode.toString();
    }
  }

  static String _safeScope(String scope) {
    return base64Url.encode(utf8.encode(scope)).replaceAll('=', '');
  }

  static List<SavedView> loadViews(String scope) {
    final raw = SpUtil.isInitialized() ? SpUtil.getString(_kViews(_safeScope(scope)), defValue: '') : '';
    return decodeViews(raw);
  }

  static Future<void> saveViews(String scope, List<SavedView> views) async {
    if (!SpUtil.isInitialized()) return;
    await SpUtil.putString(_kViews(_safeScope(scope)), encodeViews(views));
  }

  static Map<String, String> loadNotes(String scope) {
    if (!SpUtil.isInitialized()) return {};
    final raw = SpUtil.getString(_kNotes(_safeScope(scope)), defValue: '');
    try {
      final m = jsonDecode(raw) as Map;
      return m.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveNote(String scope, String taskKey, String note) async {
    if (!SpUtil.isInitialized()) return;
    final map = loadNotes(scope);
    if (note.trim().isEmpty) {
      map.remove(taskKey);
    } else {
      map[taskKey] = note.trim();
    }
    await SpUtil.putString(_kNotes(_safeScope(scope)), jsonEncode(map));
  }

  static Map<String, String> loadLocalLabels(String scope) {
    if (!SpUtil.isInitialized()) return {};
    final raw = SpUtil.getString(_kLabels(_safeScope(scope)), defValue: '');
    try {
      final m = jsonDecode(raw) as Map;
      return m.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveLocalLabel(String scope, String taskKey, String labels) async {
    if (!SpUtil.isInitialized()) return;
    final map = loadLocalLabels(scope);
    if (labels.trim().isEmpty) {
      map.remove(taskKey);
    } else {
      map[taskKey] = labels.trim();
    }
    await SpUtil.putString(_kLabels(_safeScope(scope)), jsonEncode(map));
  }

  static String activeViewId(String scope) {
    if (!SpUtil.isInitialized()) return '';
    return SpUtil.getString(_kActiveView(_safeScope(scope)), defValue: '');
  }

  static Future<void> setActiveViewId(String scope, String id) async {
    if (!SpUtil.isInitialized()) return;
    await SpUtil.putString(_kActiveView(_safeScope(scope)), id);
  }
}
