import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinglong_app/base/theme.dart';

const Color kQlxGreen = Color(0xFF16A34A);
const Color kQlxDeepGreen = Color(0xFF0E9F5B);

Widget qlxCard(BuildContext context, Widget child, {EdgeInsets? padding, EdgeInsets? margin}) {
  return Consumer(
    builder: (context, ref, _) {
      final themeColor = ref.watch(themeProvider).themeColor;
      return Container(
        margin: margin ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        padding: padding ?? const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: themeColor.settingBgColor(),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: themeColor.settingBordorColor().withValues(alpha: 0.5), width: 0.6),
        ),
        child: child,
      );
    },
  );
}

Widget qlxChip(BuildContext context, String text, {bool active = false, VoidCallback? onTap}) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: active ? kQlxGreen.withValues(alpha: 0.14) : (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2A2C30) : const Color(0xFFF3F4F6)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: active ? kQlxGreen : Colors.grey.shade700,
          fontWeight: active ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
    ),
  );
}
