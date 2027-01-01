import 'package:qinglong_app/base/http/api.dart';
import 'package:qinglong_app/module/task/task_bean.dart';

/// 分页拉取全部任务，兼容不同面板版本返回结构。
Future<List<TaskBean>> loadAllTasks(Api api, {int maxCount = 3000}) async {
  final List<TaskBean> out = [];
  const int pageSize = 200;
  int page = 1;
  while (out.length < maxCount) {
    final res = await api.crons2_13_09(page: page, size: pageSize, search: '');
    if (res.success && res.bean != null && (res.bean!.data?.isNotEmpty ?? false)) {
      final batch = res.bean!.data!;
      out.addAll(batch);
      final total = res.bean?.total;
      if (batch.length < pageSize) break;
      if (total != null && out.length >= total) break;
      page++;
      if (page > 20) break;
      continue;
    }
    if (out.isEmpty) {
      final fallback = await api.crons();
      if (fallback.success && fallback.bean != null) return fallback.bean!;
    }
    break;
  }
  // 去重
  final Map<String, TaskBean> dedup = {};
  for (final t in out) {
    dedup['${t.sId ?? ''}_${t.id ?? ''}'] = t;
  }
  return dedup.values.toList();
}
