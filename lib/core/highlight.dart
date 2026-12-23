import 'package:flutter/material.dart';

/// 零依赖语法高亮控制器：用一组正则把 字符串 / 注释 / 关键字 / 数字 上色。
/// 只做「够用」的高亮（JS/TS/Python/Shell/JSON 通用词表），不引第三方包；
/// 文本过长（>60KB）或输入法组字中自动退回原生渲染，避免掉帧与中文输入异常。
class CodeHighlightingController extends TextEditingController {
  bool highlight;

  CodeHighlightingController({super.text, this.highlight = true});

  static final RegExp _token = RegExp(
    r'''(?<str>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`)'''
    r'''|(?<com>(?:^|\s)(?://|#)[^\n]*)'''
    r'''|(?<kw>\b(?:function|const|let|var|if|else|for|while|return|import|from|def|class|async|await|try|except|catch|finally|new|true|false|null|None|True|False|export|default|switch|case|break|continue|not|and|or|elif|pass|lambda|with|as|yield|throw|typeof|void|in|is|echo|fi|then|do|done)\b)'''
    r'''|(?<num>\b\d+(?:\.\d+)?\b)''',
    multiLine: true,
  );

  void toggleHighlight() {
    highlight = !highlight;
    // ignore: invalid_use_of_protected_member
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final text = value.text;
    if (!highlight || text.isEmpty || text.length > 60000) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    if (value.composing.isValid && !value.composing.isCollapsed) {
      // 中文输入法组字过程中不接管，否则候选框位置会错
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final base = style ?? const TextStyle();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cStr = dark ? const Color(0xFFCE9178) : const Color(0xFF0A7B3E);
    final cCom = dark ? const Color(0xFF6A9955) : const Color(0xFF8A8A8A);
    final cKw = dark ? const Color(0xFF569CD6) : const Color(0xFF0033B3);
    final cNum = dark ? const Color(0xFFB5CEA8) : const Color(0xFF1750EB);

    final spans = <InlineSpan>[];
    var idx = 0;
    for (final m in _token.allMatches(text)) {
      if (m.start > idx) {
        spans.add(TextSpan(text: text.substring(idx, m.start), style: base));
      }
      final raw = text.substring(m.start, m.end);
      Color? c;
      if (m.namedGroup('str') != null) {
        c = cStr;
      } else if (m.namedGroup('com') != null) {
        c = cCom;
      } else if (m.namedGroup('kw') != null) {
        c = cKw;
      } else if (m.namedGroup('num') != null) {
        c = cNum;
      }
      spans.add(TextSpan(text: raw, style: c == null ? base : base.copyWith(color: c)));
      idx = m.end;
    }
    if (idx < text.length) {
      spans.add(TextSpan(text: text.substring(idx), style: base));
    }
    return TextSpan(style: base, children: spans);
  }
}
