import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/store.dart';
import '../core/ui.dart';

/// 系统运维：
/// 面板设置 GET /api/system/config + PUT /api/system/config/<key>
/// 命令调试 PUT /api/system/command-run {command} · PUT /api/system/command-stop
/// 系统日志 GET/DELETE /api/system/log · 更新检查 PUT /api/system/update-check
/// 清理依赖缓存 PUT /api/system/config/dependence-clean {type} · 重载 PUT /api/system/reload
class SystemPage extends StatefulWidget {
  const SystemPage({super.key});
  @override
  State<SystemPage> createState() => _SystemPageState();
}

class _SysField {
  final String key; // config 里的字段名
  final String endpoint; // /api/system/config/<endpoint>
  final String label;
  final bool numeric;
  final bool multiline;
  const _SysField(this.key, this.endpoint, this.label,
      {this.numeric = false, this.multiline = false});
}

class _SystemPageState extends State<SystemPage> {
  static const _fields = <_SysField>[
    _SysField('panelTitle', 'panel-title', '面板标题'),
    _SysField('timezone', 'timezone', '时区（如 Asia/Shanghai）'),
    _SysField('lang', 'lang', '语言（zh / en）'),
    _SysField('logRemoveFrequency', 'log-remove-frequency', '日志保留天数', numeric: true),
    _SysField('cronConcurrency', 'cron-concurrency', '任务并发数', numeric: true),
    _SysField('dependenceProxy', 'dependence-proxy', '依赖安装代理'),
    _SysField('nodeMirror', 'node-mirror', 'Node 镜像'),
    _SysField('pythonMirror', 'python-mirror', 'Python 镜像'),
    _SysField('linuxMirror', 'linux-mirror', 'Linux 镜像'),
    _SysField('globalSshKey', 'global-ssh-key', '全局 SSH 私钥', multiline: true),
  ];

  Map<String, dynamic> _cfg = {};
  bool _loadingCfg = true;
  String? _cfgErr;

  final TextEditingController _cmdCtrl = TextEditingController();
  String _cmdOut = '';
  bool _cmdRunning = false;
  StreamSubscription<String>? _cmdSub;
  final TextEditingController _expCtrl =
      TextEditingController(text: 'config,scripts,crons,envs');

  String _sysLog = '';
  bool _logLoading = false;

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCfg();
  }

  @override
  void dispose() {
    _cmdSub?.cancel();
    _cmdCtrl.dispose();
    _expCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCfg() async {
    setState(() {
      _loadingCfg = true;
      _cfgErr = null;
    });
    try {
      final m = await store.api.systemConfig();
      if (!mounted) return;
      setState(() {
        _cfg = m;
        _loadingCfg = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCfg = false;
        _cfgErr = '$e';
      });
    }
  }

  Future<void> _editField(_SysField f) async {
    final cur = _cfg[f.key];
    final initial = cur == null ? '' : '$cur';
    final r = await promptDialog(context, f.label,
        initial: initial, maxLines: f.multiline ? 8 : 1);
    if (r == null) return;
    setState(() => _busy = true);
    try {
      final body = <String, dynamic>{};
      if (f.numeric) {
        final n = int.tryParse(r.trim());
        if (n == null) throw '请输入数字';
        body[f.key] = n;
      } else {
        body[f.key] = r.trim();
      }
      await store.api.systemConfigPut(f.endpoint, body);
      if (!mounted) return;
      toast(context, '已保存');
      _loadCfg();
    } catch (e) {
      if (!mounted) return;
      toast(context, '保存失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 真流式：PUT /api/system/command-run 的响应逐块写入 _cmdOut。
  Future<void> _runCmd() async {
    final cmd = _cmdCtrl.text.trim();
    if (cmd.isEmpty) {
      toast(context, '请输入要执行的命令');
      return;
    }
    await _cmdSub?.cancel();
    setState(() {
      _cmdRunning = true;
      _cmdOut = '';
    });
    _cmdSub = store.api.commandRunStream(cmd).listen(
      (chunk) {
        if (!mounted) return;
        setState(() => _cmdOut += chunk);
      },
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _cmdOut += '\n[错误] $e';
          _cmdRunning = false;
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() => _cmdRunning = false);
      },
      cancelOnError: true,
    );
  }

  Future<void> _stopCmd() async {
    await _cmdSub?.cancel();
    if (mounted) setState(() => _cmdRunning = false);
    try {
      await store.api.commandStop(_cmdCtrl.text.trim());
      if (!mounted) return;
      toast(context, '已停止并发送终止指令');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
  }

  Future<void> _exportData() async {
    final types = _expCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (types.isEmpty) {
      toast(context, '导出类型不能为空');
      return;
    }
    try {
      final bytes = await store.api.exportData(types);
      final dir = await getApplicationDocumentsDirectory();
      final name = 'ql-backup-${DateTime.now().millisecondsSinceEpoch}.tgz';
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      toast(context, '已导出 ${bytes.length} 字节 → ${f.path}');
    } catch (e) {
      if (!mounted) return;
      toast(context, '导出失败: $e');
    }
  }

  Future<void> _importData() async {
    try {
      final res = await FilePicker.platform.pickFiles(withData: true);
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      if (bytes == null) {
        if (mounted) toast(context, '没拿到文件内容');
        return;
      }
      final ok = await confirmDialog(context, '导入面板数据',
          '将用 ${f.name}（${bytes.length} 字节）覆盖面板数据，不可撤销，确定？');
      if (!ok) return;
      await store.api.importData(bytes, filename: f.name);
      if (!mounted) return;
      toast(context, '导入完成，建议重载面板');
    } catch (e) {
      if (!mounted) return;
      toast(context, '导入失败: $e');
    }
  }

  Future<void> _loadSysLog() async {
    setState(() => _logLoading = true);
    try {
      final t = await store.api.systemLog();
      if (!mounted) return;
      setState(() {
        _sysLog = t;
        _logLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sysLog = '加载失败: $e';
        _logLoading = false;
      });
    }
  }

  Future<void> _checkUpdate() async {
    try {
      final r = await store.api.checkUpdate();
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('更新检查结果'),
          content: SingleChildScrollView(
            child: SelectableText(
              r is Map ? const JsonEncoder.withIndent('  ').convert(r) : '$r',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('关闭')),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      toast(context, '检查失败: $e');
    }
  }

  Future<void> _cleanDep() async {
    final type = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('清理依赖缓存'),
        children: [
          for (final t in const ['NodeJs', 'Python3', 'Linux'])
            SimpleDialogOption(
              onPressed: () => Navigator.of(c).pop(t),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(t)),
            ),
        ],
      ),
    );
    if (type == null) return;
    try {
      await store.api.cleanDependence(type);
      if (!mounted) return;
      toast(context, '已清理 $type 依赖缓存');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
  }

  Future<void> _reloadPanel() async {
    final ok = await confirmDialog(context, '重载面板', '会重启面板服务，任务运行中请勿操作。确定？');
    if (!ok) return;
    try {
      await store.api.reloadPanel('panel');
      if (!mounted) return;
      toast(context, '已发送重载指令');
    } catch (e) {
      if (!mounted) return;
      toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hint = TextStyle(fontSize: 11, color: Theme.of(context).hintColor);
    return Scaffold(
      appBar: AppBar(
        title: const Text('系统运维'),
        actions: [
          IconButton(tooltip: '重载面板', icon: const Icon(Icons.restart_alt), onPressed: _reloadPanel),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          const _SectionTitle('面板设置'),
          if (_loadingCfg)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_cfgErr != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(child: Text('读取配置失败: $_cfgErr', style: hint)),
                  TextButton(onPressed: _loadCfg, child: const Text('重试')),
                ],
              ),
            )
          else ...[
            for (final f in _fields)
              ListTile(
                dense: true,
                title: Text(f.label),
                subtitle: Text(
                  _cfg[f.key] == null
                      ? '(面板未返回该字段，可点开设置)'
                      : '${_cfg[f.key]}'.replaceAll('\n', ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: _busy ? null : () => _editField(f),
              ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.cleaning_services_outlined, size: 20),
              title: const Text('清理依赖缓存'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _cleanDep,
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.system_update_alt),
              title: const Text('检查面板更新'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _checkUpdate,
            ),
          ],
          const Divider(height: 24),
          const _SectionTitle('命令调试（等价于面板「系统设置 → 命令调试」）'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cmdCtrl,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: '如 ls /ql/data 或 ql check',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _cmdRunning ? null : _runCmd,
                  child: const Text('执行'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: _cmdRunning ? _stopCmd : null,
                  child: const Text('停止'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              _cmdOut.isEmpty ? '(输出会显示在这里，流式接口要等命令结束才一次性返回)' : _cmdOut,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.45),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text('PUT /api/system/command-run 流式读取 · PUT /api/system/command-stop 终止', style: hint),
          ),
          const Divider(height: 24),
          const _SectionTitle('面板系统日志'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                FilledButton.icon(
                  onPressed: _logLoading ? null : _loadSysLog,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('加载日志'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await confirmDialog(context, '清空面板系统日志', '不可恢复，确定？');
                    if (!ok) return;
                    try {
                      await store.api.deleteSystemLog();
                      if (!mounted) return;
                      setState(() => _sysLog = '');
                      toast(context, '已清空');
                    } catch (e) {
                      if (!mounted) return;
                      toast(context, '$e');
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('清空'),
                ),
                const SizedBox(width: 8),
                if (_sysLog.isNotEmpty)
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _sysLog));
                      if (!mounted) return;
                      toast(context, '已复制');
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('复制'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              _sysLog.isEmpty ? '(点「加载日志」读取 GET /api/system/log)' : _sysLog,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, height: 1.45),
            ),
          ),
          const Divider(height: 24),
          const _SectionTitle('数据备份 / 还原（面板 tgz）'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: _expCtrl,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                labelText: '导出类型（逗号分隔）',
                hintText: 'config,scripts,crons,envs',
                helperText: '对应 PUT /api/system/data/export 的 type 数组',
                helperStyle: TextStyle(fontSize: 10),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _exportData,
                    icon: const Icon(Icons.archive_outlined, size: 18),
                    label: const Text('导出到 App 文档目录'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _importData,
                    icon: const Icon(Icons.unarchive_outlined, size: 18),
                    label: const Text('选择 tgz 导入'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text('导出文件在 文件 App → 我的 iPhone → 青龙助手 下可见（Info.plist 已开 UIFileSharingEnabled 的话）', style: hint),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Text(text,
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary)),
    );
  }
}
