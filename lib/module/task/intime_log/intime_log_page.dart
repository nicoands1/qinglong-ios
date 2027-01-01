import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/base/ql_app_bar.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:qinglong_app/base/sp_const.dart';
import 'package:qinglong_app/base/ui/lazy_load_state.dart';
import 'package:qinglong_app/base/ui/loading_widget.dart';
import 'package:qinglong_app/module/scan_page.dart';
import 'package:qinglong_app/utils/extension.dart';
import 'package:qinglong_app/utils/sp_utils.dart';
import 'package:share_plus/share_plus.dart';

import '../../../base/commit_button.dart';
import '../../../base/http/api.dart';
import '../../enhanced/log_text_view.dart';

class InTimeLogPage extends ConsumerStatefulWidget {
  final String cronId;
  final bool needTimer;
  final String title;
  final String? command;

  const InTimeLogPage(
    this.cronId,
    this.needTimer,
    this.title, {
    super.key,
    this.command,
  });

  @override
  InTimeLogPageState createState() => InTimeLogPageState();
}

class InTimeLogPageState extends ConsumerState<InTimeLogPage>
    with LazyLoadState<InTimeLogPage> {
  Timer? _timer;

  String? content;

  bool isRequest = false;
  bool canRequest = true;
  bool alwaysAuthScroll = false;

  bool showVIPReminder = false;
  bool hasToastedFailed = false;

  Future<void> getLogData() async {
    if (!canRequest || isRequest || !mounted) return;
    isRequest = true;
    final HttpResponse<String> response = await SingleAccountPageState.ofApi(context)
        .inTimeLog(widget.cronId);

    if (!mounted) return;
    isRequest = false;
    if (response.success) {
      final String next = response.bean ?? '';
      hasToastedFailed = false;
      // 日志未变化时不触发 setState，避免每 2 秒全量重绘导致长日志卡顿
      if (next == content && content != null) return;
      content = next;
      if (next.isEmpty) {
        setState(() {});
        return;
      }

      final String? found = ScanPageState.foundReg(widget.command ?? "", next);
      if (found != null &&
          found.isNotEmpty &&
          widget.command != null &&
          (widget.command!.endsWith(".js") ||
              widget.command!.endsWith(".ts") ||
              widget.command!.endsWith(".py")) &&
          SpUtil.getInt(spVIP, defValue: typeNormal) != typeNormal) {
        final Api api = Api(SingleAccountPageState.of(context)?.index ?? 0);
        final result = await ScanPageState.autoInstallFounded(
          api,
          found,
          widget.command!,
        );
        if (result == true) {
          "已安装依赖 $found".toast();
        }
      }
      if (mounted) setState(() {});
    } else {
      if (!hasToastedFailed) {
        setState(() => hasToastedFailed = true);
        response.message.toast();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loading = content == null && !hasToastedFailed;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        mini: true,
        tooltip: '自动滚动到底部',
        backgroundColor: alwaysAuthScroll ? const Color(0xFF20B54F) : const Color(0xFF6B7280),
        foregroundColor: Colors.white,
        onPressed: () => setState(() => alwaysAuthScroll = !alwaysAuthScroll),
        child: Icon(alwaysAuthScroll ? Icons.vertical_align_bottom : Icons.pause),
      ),
      appBar: QlAppBar(
        canBack: true,
        actions: [
          CommitButton(
            title: "分享",
            onTap: () {
              SharePlus.instance.share(ShareParams(text: content ?? ""));
            },
          ),
        ],
        title: widget.title,
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: LoadingWidget())
            : ((content == null || content!.isEmpty) && hasToastedFailed)
                ? Center(
                    child: TextButton(
                      onPressed: getLogData,
                      child: const Text('日志加载失败，点此重试'),
                    ),
                  )
                : LogTextView(text: content ?? '', autoScroll: alwaysAuthScroll),
      ),
    );
  }

  @override
  void onLazyLoad() {
    alwaysAuthScroll = SpUtil.getBool(spLogAutoJump2Bottom, defValue: true);
    if (widget.needTimer) {
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => getLogData());
    }
    getLogData();
  }
}
