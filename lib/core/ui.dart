import 'package:flutter/material.dart';

void toast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
}

Future<bool> confirmDialog(BuildContext context, String title, [String? message]) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('确定')),
      ],
    ),
  );
  return r == true;
}

Future<String?> promptDialog(
  BuildContext context,
  String title, {
  String? initial,
  String? hint,
  int maxLines = 1,
}) async {
  final ctrl = TextEditingController(text: initial ?? '');
  final r = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: maxLines,
        decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.of(c).pop(ctrl.text), child: const Text('确定')),
      ],
    ),
  );
  ctrl.dispose();
  return r;
}

/// 统一的加载 / 出错 / 内容 三态视图。
class FutureView<T> extends StatelessWidget {
  final Future<T> future;
  final Widget Function(BuildContext, T) builder;
  final VoidCallback? onRetry;

  const FutureView({
    super.key,
    required this.future,
    required this.builder,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off, size: 42),
                  const SizedBox(height: 12),
                  Text('${snap.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  if (onRetry != null)
                    FilledButton(onPressed: onRetry, child: const Text('重试')),
                ],
              ),
            ),
          );
        }
        return builder(context, snap.data as T);
      },
    );
  }
}

String fmtTime(dynamic ts) {
  if (ts == null) return '-';
  int? ms;
  if (ts is int) {
    ms = ts;
  } else if (ts is num) {
    ms = ts.toInt();
  } else {
    ms = int.tryParse('$ts');
  }
  if (ms == null || ms <= 0) return '-';
  if (ms < 100000000000) ms = ms * 1000;
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}


/// 任务"上次运行"：面板返回的 last_running_time 是小整数（距上次运行的秒数，如 28800=8 小时前），
/// 不是时间戳；小于 1e9 按"距今秒数"渲染，否则按时间戳走 fmtTime。
String fmtLastRun(dynamic v) {
  if (v == null) return '-';
  final n = v is num ? v.toDouble() : double.tryParse('$v');
  if (n == null || n <= 0) return '-';
  if (n < 1000000000) {
    final secs = n.round();
    if (secs < 60) return '$secs 秒前';
    if (secs < 3600) return '${secs ~/ 60} 分钟前';
    if (secs < 86400) return '${(secs / 3600).toStringAsFixed(1)} 小时前';
    return '${(secs / 86400).toStringAsFixed(1)} 天前';
  }
  return fmtTime(n);
}

/// 在列表页使用的空状态
class EmptyHint extends StatelessWidget {
  final String text;
  const EmptyHint(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, style: TextStyle(color: Theme.of(context).hintColor)),
      ),
    );
  }
}
