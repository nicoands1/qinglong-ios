import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qinglong_app/utils/extension.dart';
import 'package:qinglong_app/utils/sp_utils.dart';
import 'package:qinglong_app/module/enhanced/qlx_style.dart';

/// 高性能日志文本视图：按行虚拟化懒加载（几万行不卡），支持搜索高亮、
/// 上一个/下一个命中、字号缩放、自动换行、定位首个错误、复制与保存 TXT。
class LogTextView extends StatefulWidget {
  final String text;
  final bool autoScroll;

  const LogTextView({super.key, required this.text, this.autoScroll = false});

  @override
  State<LogTextView> createState() => LogTextViewState();
}

class LogTextViewState extends State<LogTextView> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();

  late double fontSize;
  late bool wrap;
  bool showSearch = false;
  String query = '';
  int hitCursor = 0;
  List<String> lines = [];
  List<int> hitLines = [];

  @override
  void initState() {
    super.initState();
    fontSize = SpUtil.isInitialized() ? SpUtil.getDouble('qlx_log_font', defValue: 12.5) : 12.5;
    if (fontSize < 10 || fontSize > 24) fontSize = 12.5;
    wrap = !(SpUtil.isInitialized() ? SpUtil.getBool('qlx_log_nowrap', defValue: false) : false);
    _splitLines();
  }

  @override
  void didUpdateWidget(covariant LogTextView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _splitLines();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (widget.autoScroll && _scroll.hasClients && query.isEmpty) {
          _scrollToBottom();
        }
      });
    }
  }

  void _splitLines() {
    lines = widget.text.isEmpty ? [] : widget.text.split('\n');
    _recomputeHits();
  }

  void _recomputeHits() {
    hitLines = [];
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      for (int i = 0; i < lines.length; i++) {
        if (lines[i].toLowerCase().contains(q)) hitLines.add(i);
      }
    }
    if (hitCursor >= hitLines.length) hitCursor = 0;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  double get _lineHeight => fontSize * 1.55;

  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 180), curve: Curves.linear);
  }

  void _jumpToLine(int index) {
    if (index < 0 || index >= lines.length || !_scroll.hasClients) return;
    final double target;
    if (!wrap) {
      target = (index * _lineHeight).clamp(0.0, _scroll.position.maxScrollExtent);
    } else {
      target = (index * _lineHeight * 1.8).clamp(0.0, _scroll.position.maxScrollExtent);
    }
    _scroll.animateTo(target, duration: const Duration(milliseconds: 200), curve: Curves.easeOut).then((_) {
      if (!mounted || _searchCtrl.text.trim().isEmpty) {
        // 到达目标行附近
      }
    });
  }

  void _stepHit(int delta) {
    if (hitLines.isEmpty) return;
    setState(() {
      hitCursor = (hitCursor + delta) % hitLines.length;
      if (hitCursor < 0) hitCursor = hitLines.length - 1;
    });
    _jumpToLine(hitLines[hitCursor]);
  }

  void _jumpFirstError() {
    final reg = RegExp(r'(error|failed|exception|traceback|失败|异常)', caseSensitive: false);
    for (int i = 0; i < lines.length; i++) {
      if (reg.hasMatch(lines[i])) {
        _jumpToLine(i);
        '已定位到第 ${i + 1} 行'.toast();
        return;
      }
    }
    '未检测到错误关键字'.toast();
  }

  void _changeFont(double delta) {
    setState(() {
      fontSize = (fontSize + delta).clamp(10.0, 24.0);
    });
    if (SpUtil.isInitialized()) SpUtil.putDouble('qlx_log_font', fontSize);
  }

  Future<void> _copyAll() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    '已复制日志全文'.toast();
  }

  Future<void> _saveTxt() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final name = 'ql_log_${DateTime.now().millisecondsSinceEpoch}.txt';
      final file = File('${dir.path}/$name');
      await file.writeAsString(widget.text, flush: true);
      if (context.mounted) {
        SharePlus.instance.share(ShareParams(text: widget.text));
      }
      '已保存 $name，可直接分享'.toast();
    } catch (e) {
      '保存失败: $e'.toast();
    }
  }

  TextSpan _buildLineSpan(String line, bool isActiveHitLine) {
    final baseStyle = TextStyle(
      fontSize: fontSize,
      height: 1.45,
      fontFamily: 'monospace',
      color: isActiveHitLine ? const Color(0xFF1D4ED8) : null,
    );
    final q = query.trim();
    if (q.isEmpty || !line.toLowerCase().contains(q.toLowerCase())) {
      return TextSpan(text: line.isEmpty ? ' ' : line, style: baseStyle);
    }
    final spans = <TextSpan>[];
    final lowerLine = line.toLowerCase();
    final lowerQ = q.toLowerCase();
    int pos = 0;
    while (true) {
      final idx = lowerLine.indexOf(lowerQ, pos);
      if (idx < 0) {
        spans.add(TextSpan(text: line.substring(pos)));
        break;
      }
      if (idx > pos) spans.add(TextSpan(text: line.substring(pos, idx)));
      spans.add(TextSpan(
        text: line.substring(idx, idx + q.length),
        style: TextStyle(backgroundColor: isActiveHitLine ? Colors.orange.shade300 : Colors.yellow.shade300, color: Colors.black),
      ));
      pos = idx + q.length;
    }
    return TextSpan(children: spans, style: baseStyle);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF16181B) : const Color(0xFFF8FAFC);

    Widget buildItem(int i) {
      final isCur = hitLines.isNotEmpty && hitLines[hitCursor] == i;
      final content = Text.rich(
        _buildLineSpan(lines[i], isCur),
        softWrap: wrap,
        maxLines: wrap ? null : 1,
        overflow: wrap ? TextOverflow.visible : TextOverflow.clip,
      );
      if (!wrap) {
        return SizedBox(height: _lineHeight, child: content);
      }
      return Container(
        width: double.infinity,
        color: isCur ? kQlxGreen.withValues(alpha: 0.08) : Colors.transparent,
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: content,
      );
    }

    return Column(children: [
      // 工具栏
      Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(children: [
          Row(children: [
            Expanded(
              child: showSearch
                  ? SizedBox(
                      height: 32,
                      child: TextField(
                        controller: _searchCtrl,
                        autofocus: true,
                        onChanged: (v) => setState(() {
                          query = v;
                          _recomputeHits();
                        }),
                        decoration: InputDecoration(
                          hintText: '搜索日志关键词',
                          hintStyle: const TextStyle(fontSize: 12),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    )
                  : InkWell(
                      onTap: () => setState(() => showSearch = true),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Icon(Icons.search, size: 17, color: kQlxGreen),
                          SizedBox(width: 6),
                          Text('搜索日志', style: TextStyle(fontSize: 13, color: kQlxGreen)),
                        ]),
                      ),
                    ),
            ),
            if (showSearch) ...[
              Text(query.isEmpty ? '' : (hitLines.isEmpty ? '无匹配' : '${hitCursor + 1}/${hitLines.length}'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
              IconButton(tooltip: '上一个', padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32), icon: const Icon(Icons.keyboard_arrow_up, size: 20), onPressed: hitLines.isEmpty ? null : () => _stepHit(-1)),
              IconButton(tooltip: '下一个', padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32), icon: const Icon(Icons.keyboard_arrow_down, size: 20), onPressed: hitLines.isEmpty ? null : () => _stepHit(1)),
              IconButton(tooltip: '关闭搜索', padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 30, minHeight: 32), icon: const Icon(Icons.close, size: 18), onPressed: () {
                _searchCtrl.clear();
                setState(() {
                  showSearch = false;
                  query = '';
                  _recomputeHits();
                });
              }),
            ],
          ]),
          const SizedBox(height: 4),
          Row(children: [
            _toolBtn('A−', () => _changeFont(-1.5)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(fontSize.toStringAsFixed(1), style: const TextStyle(fontSize: 12, color: Colors.grey))),
            _toolBtn('A+', () => _changeFont(1.5)),
            const SizedBox(width: 6),
            _toolChip('自动换行', wrap, () {
              setState(() => wrap = !wrap);
              if (SpUtil.isInitialized()) SpUtil.putBool('qlx_log_nowrap', !wrap);
            }),
            _toolBtn('定位错误', _jumpFirstError),
            const Spacer(),
            IconButton(tooltip: '复制全文', padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 30, minHeight: 30), icon: const Icon(Icons.copy_outlined, size: 17), onPressed: widget.text.isEmpty ? null : _copyAll),
            IconButton(tooltip: '保存/分享 TXT', padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 30, minHeight: 30), icon: const Icon(Icons.ios_share, size: 17), onPressed: widget.text.isEmpty ? null : _saveTxt),
          ]),
        ]),
      ),
      Divider(height: 1, color: isDark ? Colors.white12 : Colors.black12),
      Expanded(
        child: Container(
          color: bg,
          child: lines.isEmpty
              ? const Center(child: Text('暂无日志内容', style: TextStyle(color: Colors.grey)))
              : Scrollbar(
                  controller: _scroll,
                  child: wrap
                      ? ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(10, 6, 10, 24),
                          itemCount: lines.length,
                          itemBuilder: (ctx, i) => buildItem(i),
                        )
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: _maxLineWidth(),
                            child: ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(10, 6, 10, 24),
                              itemCount: lines.length,
                              itemExtent: _lineHeight + 2,
                              itemBuilder: (ctx, i) => Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2),
                                child: buildItem(i),
                              ),
                            ),
                          ),
                        ),
                ),
        ),
      ),
    ]);
  }

  double _maxLineWidth() {
    int maxChars = 40;
    for (int i = 0; i < lines.length && i < 5000; i++) {
      if (lines[i].length > maxChars) maxChars = lines[i].length;
    }
    final w = (maxChars * fontSize * 0.62) + 40;
    final screen = MediaQuery.of(context).size.width;
    return w < screen ? screen : w.clamp(screen, 8000.0);
  }

  Widget _toolBtn(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Text(label, style: const TextStyle(fontSize: 12, color: kQlxGreen, fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _toolChip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(color: active ? kQlxGreen.withValues(alpha: 0.12) : Colors.transparent, borderRadius: BorderRadius.circular(6)),
        child: Text(label, style: TextStyle(fontSize: 11.5, color: active ? kQlxGreen : Colors.grey)),
      ),
    );
  }
}
