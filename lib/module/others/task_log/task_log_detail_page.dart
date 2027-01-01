import 'package:material_ui/material_ui.dart';
import 'package:qinglong_app/base/http/log_chunk.dart';
import 'package:qinglong_app/base/ql_app_bar.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:share_plus/share_plus.dart';

class TaskLogDetailPage extends StatelessWidget {
  final String title, path;
  const TaskLogDetailPage({super.key, required this.title, required this.path});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: QlAppBar(title: title),
    body: LogReader(file: title, path: path),
  );
}

/// 只驻留一页，直接使用服务端字节位置。翻页失败时保留上一页。
class LogReader extends StatefulWidget {
  final String file, path;
  const LogReader({super.key, required this.file, required this.path});
  @override
  State<LogReader> createState() => _LogReaderState();
}

class _LogReaderState extends State<LogReader> {
  final _scroll = ScrollController();
  LogChunk? _page;
  String? _error;
  bool _busy = false;
  int? _requestedOffset;
  int _limit = LogChunk.size;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({int? offset, int limit = LogChunk.size}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _requestedOffset = offset;
      _limit = limit;
    });
    try {
      final response = await SingleAccountPageState.ofApi(context)
          .readLogPage(widget.file, widget.path, offset: offset, limit: limit);
      if (!mounted) return;
      if (!response.success || response.bean == null) {
        _error = response.message ?? '无法读取日志';
      } else {
        _page = response.bean;
        if (_scroll.hasClients) _scroll.jumpTo(0);
      }
    } catch (_) {
      if (mounted) _error = '读取失败，请检查面板连接';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(_error!, style: TextStyle(color: colors.error)),
                  ),
                  TextButton(
                    onPressed: () =>
                        _load(offset: _requestedOffset, limit: _limit),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          if (page != null) ...[
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      page.total == 0
                          ? '日志为空'
                          : '${page.start + 1}–${page.end} / ${page.total} 字节',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新末尾',
                    onPressed: _busy ? null : () => _load(),
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: '分享当前页',
                    onPressed: page.text.isEmpty
                        ? null
                        : () {
                            final box = context.findRenderObject() as RenderBox;
                            SharePlus.instance.share(
                              ShareParams(
                                text: page.text,
                                sharePositionOrigin:
                                    box.localToGlobal(Offset.zero) & box.size,
                              ),
                            );
                          },
                    icon: const Icon(Icons.ios_share),
                  ),
                ],
              ),
            ),
            Expanded(
              child: page.text.isEmpty
                  ? const Center(child: Text('暂无日志内容'))
                  : Scrollbar(
                      controller: _scroll,
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        child: SizedBox(
                          width: double.infinity,
                          child: SelectableText(
                            page.text,
                            key: ValueKey(page),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              height: 1.5,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
            if (page.hasPrevious || page.hasNext) ...[
              const Divider(height: 1),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton(
                    onPressed: !_busy && page.hasPrevious
                        ? () => _load(offset: 0)
                        : null,
                    child: const Text('开头'),
                  ),
                  TextButton(
                    onPressed: !_busy && page.hasPrevious
                        ? () => _load(
                            offset: page.previousStart,
                            limit: page.start - page.previousStart,
                          )
                        : null,
                    child: const Text('上一页'),
                  ),
                  TextButton(
                    onPressed: !_busy && page.hasNext
                        ? () => _load(offset: page.end)
                        : null,
                    child: const Text('下一页'),
                  ),
                  TextButton(
                    onPressed: !_busy && page.hasNext ? () => _load() : null,
                    child: const Text('末尾'),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
