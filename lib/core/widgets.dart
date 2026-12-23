import 'package:flutter/material.dart';

import 'theme.dart';

/// 分段切换（全部 / 运行中 / 未使用 / 已禁用 那种）
class QlSegTabs extends StatelessWidget {
  final List<String> tabs;
  final int index;
  final ValueChanged<int> onChanged;
  const QlSegTabs({super.key, required this.tabs, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF23272C) : const Color(0xFFEDEFF2);
    final on = dark ? const Color(0xFF1B1F24) : Colors.white;
    return Container(
      height: 36,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  alignment: Alignment.center,
                  decoration: i == index
                      ? BoxDecoration(color: on, borderRadius: BorderRadius.circular(6))
                      : null,
                  child: Text(
                    tabs[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: i == index ? FontWeight.w600 : FontWeight.w400,
                      color: i == index
                          ? (dark ? Colors.white : const Color(0xFF1A1A1A))
                          : (dark ? Colors.white60 : const Color(0xFF5A6068)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 小标签：已启用(绿描边) / 已禁用(红描边) / 运行中(绿实心)
class QlTag extends StatelessWidget {
  final String text;
  final bool solid;
  final Color color;
  const QlTag(this.text, {super.key, this.solid = false, this.color = kQlGreen});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: solid ? color : Colors.transparent,
        border: Border.all(color: color, width: 0.8),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, height: 1.25, color: solid ? Colors.white : color),
      ),
    );
  }
}

/// 首页那种圆角搜索框（灰底、无描边）
class QlSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onChanged;
  const QlSearchBar({
    super.key,
    required this.controller,
    this.hint = '搜索',
    this.onSubmitted,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      textAlign: TextAlign.center,
      onSubmitted: onSubmitted,
      onChanged: (_) => onChanged?.call(),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: TextStyle(
            fontSize: 14, color: dark ? Colors.white38 : const Color(0xFF9AA0A6)),
        fillColor: dark ? const Color(0xFF1F2328) : Colors.white,
        prefixIcon: Icon(Icons.search,
            size: 20, color: dark ? Colors.white38 : const Color(0xFF9AA0A6)),
        prefixIconConstraints: const BoxConstraints(minWidth: 38),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: dark ? const Color(0xFF262B31) : const Color(0xFFE8EAED)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: kQlGreen, width: 1),
        ),
      ),
    );
  }
}

DateTime? parseTs(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is int) {
    final ms = v < 100000000000 ? v * 1000 : v;
    if (ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }
  if (v is num) return parseTs(v.toInt());
  final s = '$v'.trim();
  if (s.isEmpty || s == 'null') return null;
  final n = int.tryParse(s);
  if (n != null) return parseTs(n);
  return DateTime.tryParse(s)?.toLocal();
}

/// 列表右侧时间：今天只显 HH:mm，昨天显「昨天 HH:mm」，其他显 M/d HH:mm
String fmtShort(dynamic v) {
  final d = parseTs(v);
  if (d == null) return '';
  String two(int x) => x.toString().padLeft(2, '0');
  final hm = '${two(d.hour)}:${two(d.minute)}';
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
  final y = now.subtract(const Duration(days: 1));
  if (d.year == y.year && d.month == y.month && d.day == y.day) return '昨天 $hm';
  return '${d.month}/${d.day} $hm';
}

/// 白底列表容器色
Color qlCardColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1A1D21) : Colors.white;
