import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:qinglong_app/base/ql_app_bar.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/utils/extension.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/task_payload.dart';
import 'package:qinglong_app/module/enhanced/cron_helper.dart';
import 'package:qinglong_app/module/enhanced/qlx_style.dart';
import 'package:qinglong_app/module/enhanced/task_extra_store.dart';
import 'package:qinglong_app/module/enhanced/task_view_logic.dart';

class EnhancedTaskEditPage extends StatefulWidget {
  final TaskBean? task;
  final bool copyMode;
  final String scope;

  const EnhancedTaskEditPage({super.key, this.task, this.copyMode = false, required this.scope});

  @override
  State<EnhancedTaskEditPage> createState() => _EnhancedTaskEditPageState();
}

class _EnhancedTaskEditPageState extends State<EnhancedTaskEditPage> {
  late TextEditingController nameCtrl;
  late TextEditingController cmdCtrl;
  late TextEditingController cronCtrl;
  late TextEditingController labelsCtrl;
  late TextEditingController noteCtrl;

  int modeIndex = 4; // 0 每分钟 1 每小时 2 每天 3 每周 4 自定义
  int pickHour = 8;
  int pickMinute = 0;
  int pickWeek = 1;
  bool saving = false;
  bool notesOpen = false;
  final List<TextEditingController> extraCronCtrls = [];

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    nameCtrl = TextEditingController(text: t == null ? '' : (widget.copyMode ? '${t.name ?? ''} · 副本' : t.name ?? ''));
    cmdCtrl = TextEditingController(text: t?.command ?? '');
    cronCtrl = TextEditingController(text: t?.schedule ?? '0 8 * * *');
    labelsCtrl = TextEditingController(text: t != null ? effectiveLabels(t, TaskExtraStore.loadLocalLabels(widget.scope)).join(',') : '');
    noteCtrl = TextEditingController(text: t != null ? (TaskExtraStore.loadNotes(widget.scope)[taskKeyOf(t)] ?? '') : '');
    notesOpen = labelsCtrl.text.isNotEmpty || noteCtrl.text.isNotEmpty;
    if (t != null) {
      _syncControlsFromCron(t.schedule ?? '');
      for (final s in t.extraSchedules) {
        extraCronCtrls.add(TextEditingController(text: s));
      }
    }
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    cmdCtrl.dispose();
    cronCtrl.dispose();
    labelsCtrl.dispose();
    noteCtrl.dispose();
    for (final c in extraCronCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncControlsFromCron(String c) {
    final parts = c.trim().split(RegExp(r'\s+'));
    final p5 = parts.length == 6 ? parts.sublist(1) : parts;
    if (p5.length != 5) return;
    int numAt(int i, int def) => int.tryParse(p5[i]) ?? def;
    pickMinute = numAt(0, 0);
    pickHour = numAt(1, 8);
    pickWeek = numAt(4, 1) % 7;
    if (p5[2] == '*' && p5[3] == '*' && p5[4] == '*' && p5[0].startsWith('*/')) {
      modeIndex = 0;
    } else if (p5[2] == '*' && p5[3] == '*' && p5[4] == '*' && p5[0].contains('*')) {
      modeIndex = 1;
    } else if (p5[2].startsWith('*') == false && p5[3] == '*' && p5[4] == '*') {
      modeIndex = 2;
    } else if (p5[4] != '*') {
      modeIndex = 3;
    } else {
      modeIndex = 4;
    }
  }

  void _applyPreset(int idx) {
    setState(() {
      modeIndex = idx;
      switch (idx) {
        case 0:
          cronCtrl.text = '*/5 * * * *';
          break;
        case 1:
          cronCtrl.text = '0 */1 * * *';
          break;
        case 2:
          cronCtrl.text = '${_pad(pickMinute)} ${_pad(pickHour)} * * *';
          break;
        case 3:
          cronCtrl.text = '${_pad(pickMinute)} ${_pad(pickHour)} * * $pickWeek';
          break;
        default:
          break;
      }
    });
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');

  void _rewriteFromControls() {
    setState(() {
      if (modeIndex == 1) {
        cronCtrl.text = '${_pad(pickMinute)} * * * *';
      } else if (modeIndex == 2) {
        cronCtrl.text = '${_pad(pickMinute)} ${_pad(pickHour)} * * *';
      } else if (modeIndex == 3) {
        cronCtrl.text = '${_pad(pickMinute)} ${_pad(pickHour)} * * $pickWeek';
      }
    });
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Theme.of(context).scaffoldBackgroundColor,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      );

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 10),
        child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      );

  Widget _numDropdown(String label, int value, int count, void Function(int) onPick) {
    final safe = value.clamp(0, count - 1);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (label.isNotEmpty) Text(label, style: const TextStyle(fontSize: 13)),
      DropdownButton<int>(
        value: safe,
        underline: const SizedBox.shrink(),
        items: List.generate(count, (i) => DropdownMenuItem<int>(value: i, child: Text('${_pad(i)}'))),
        onChanged: (v) => onPick(v ?? 0),
      ),
    ]);
  }

  Widget _buildCronControls() {
    if (modeIndex == 4) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text('格式：分 时 日 月 星期（也可 5/6 段）。示例：0 8,12,18 * * *', style: TextStyle(fontSize: 12, color: Colors.grey)),
      );
    }
    if (modeIndex == 0) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text('每 5 分钟执行一次（可直接在上方输入修改间隔）', style: TextStyle(fontSize: 12, color: Colors.grey)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          if (modeIndex == 3)
            DropdownButton<int>(
              value: pickWeek,
              underline: const SizedBox.shrink(),
              items: List.generate(7, (i) => DropdownMenuItem<int>(value: i, child: Text('周${CronHelper.weekNames[i]}'))),
              onChanged: (v) {
                pickWeek = v ?? 1;
                _rewriteFromControls();
              },
            ),
          if (modeIndex >= 2) _numDropdown('', pickHour, 24, (v) {
            pickHour = v;
            _rewriteFromControls();
          }),
          if (modeIndex >= 1) _numDropdown('时 ', pickMinute, 60, (v) {
            pickMinute = v;
            _rewriteFromControls();
          }),
          Text(modeIndex == 1 ? '分执行' : '分', style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }

  Widget _previewBox() {
    try {
      final text = cronCtrl.text.trim();
      final runs = CronHelper.nextRuns(text, count: 3);
      final desc = CronHelper.explain(text);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(desc, style: const TextStyle(color: kQlxGreen, fontWeight: FontWeight.w700, fontSize: 14)),
        if (runs.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('未来三次', style: TextStyle(fontSize: 12, color: Colors.grey)),
            Text('设备本地时间', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
          ...runs.map((r) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(CronHelper.previewLine(r), style: const TextStyle(fontSize: 13)),
              )),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('单次/事件任务无固定执行时间', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ),
      ]);
    } catch (e) {
      return Text(e.toString().replaceAll('FormatException: ', ''), style: const TextStyle(color: Colors.redAccent, fontSize: 13));
    }
  }

  Future<void> _save({bool isCopy = false}) async {
    final name = nameCtrl.text.trim();
    final cmd = cmdCtrl.text.trim();
    final cron = cronCtrl.text.trim();
    if (name.isEmpty || cmd.isEmpty || cron.isEmpty) {
      '请填写名称、命令和定时规则'.toast();
      return;
    }
    try {
      CronHelper.parse(cron);
    } catch (e) {
      '定时规则格式不正确'.toast();
      return;
    }

    setState(() => saving = true);
    final api = SingleAccountPageState.ofApi(context);
    final task = widget.task;
    final List<String> extras = [];
    for (final c in extraCronCtrls) {
      final s = c.text.trim();
      if (s.isEmpty) continue;
      try {
        CronHelper.parse(s);
      } catch (_) {
        '附加定时规则格式不正确'.toast();
        return;
      }
      extras.add(s);
    }
    Map<String, dynamic> payload = buildTaskPayload(
      name: name,
      command: cmd,
      schedule: cron,
      allowMultipleInstances: task?.allowMultipleInstances ?? 0,
      includeInstanceConfig: true,
      includeExtraSchedules: true,
      extraSchedules: extras,
    );

    final bool editing = task != null && !isCopy;
    HttpResponse<NullResponse> resp = await api.addTask(
      payload,
      id: editing ? task.id : null,
      nId: (editing && task.id == null) ? task.sId : null,
    );
    if (!resp.success) {
      // 老面板兼容重试：去掉扩展字段后仅保留核心三项
      final minimal = <String, dynamic>{'name': name, 'command': cmd, 'schedule': cron};
      resp = await api.addTask(
        minimal,
        id: editing ? task.id : null,
        nId: (editing && task.id == null) ? task.sId : null,
      );
    }

    if (!mounted) return;
    if (!resp.success) {
      setState(() => saving = false);
      (resp.message ?? '保存失败').toast();
      return;
    }

    final labelText = labelsCtrl.text.trim();
    final noteText = noteCtrl.text.trim();
    String targetKey = editing ? taskKeyOf(task) : '';

    if (!editing) {
      // 新任务：按名称找回 ID 以便同步标签和备注
      final q = await api.crons2_13_09(page: 1, size: 50, search: name);
      final list = q.bean?.data ?? [];
      for (final item in list) {
        if ((item.name ?? '') == name && (item.command ?? '') == cmd) {
          targetKey = taskKeyOf(item);
          if (item.id != null && labelText.isNotEmpty) {
            final labelList = labelText.split(RegExp(r'[,，、]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
            await api.updateCronLabels([item.id!], labelList);
          }
          break;
        }
      }
    } else if (task.id != null && labelText.isNotEmpty) {
      final labelList = labelText.split(RegExp(r'[,，、]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      await api.updateCronLabels([task.id!], labelList);
    }

    if (targetKey.isNotEmpty) {
      await TaskExtraStore.saveLocalLabel(widget.scope, targetKey, labelText);
      await TaskExtraStore.saveNote(widget.scope, targetKey, noteText);
    }

    if (!mounted) return;
    setState(() => saving = false);
    '已保存'.toast();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final labels = const ['每分钟', '每小时', '每天', '每周', '自定义'];
    return Scaffold(
      appBar: QlAppBar(
        title: widget.copyMode ? '复制任务' : (widget.task == null ? '新建任务' : '编辑任务'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            qlxCard(context, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('任务名称'),
              TextField(controller: nameCtrl, decoration: _dec('例如：每日备份报表')),
              _label('执行命令'),
              TextField(controller: cmdCtrl, decoration: _dec('例如：task backup.py')),
              _label('定时规则'),
              TextField(
                controller: cronCtrl,
                onChanged: (_) => setState(() {}),
                decoration: _dec('0 8 * * *'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: List.generate(labels.length, (i) => qlxChip(context, labels[i], active: modeIndex == i, onTap: () => _applyPreset(i))),
              ),
              _buildCronControls(),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: kQlxGreen.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
                child: _previewBox(),
              ),
            ])),
            qlxCard(
              context,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('多条定时规则', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ...List.generate(extraCronCtrls.length, (idx) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: extraCronCtrls[idx],
                          onChanged: (_) => setState(() {}),
                          decoration: _dec('0 20 9 * * ?'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, color: Colors.grey),
                        onPressed: () => setState(() {
                          extraCronCtrls[idx].dispose();
                          extraCronCtrls.removeAt(idx);
                        }),
                      ),
                    ]),
                  );
                }),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => setState(() => extraCronCtrls.add(TextEditingController())),
                  icon: const Icon(Icons.add, size: 18, color: kQlxGreen),
                  label: const Text('+ 新增定时规则', style: TextStyle(color: kQlxGreen)),
                ),
              ]),
            ),
            qlxCard(
              context,
              Column(children: [
                InkWell(
                  onTap: () => setState(() => notesOpen = !notesOpen),
                  child: Row(children: [
                    const Expanded(child: Text('标签与备注', style: TextStyle(fontWeight: FontWeight.w600))),
                    Icon(notesOpen ? Icons.expand_less : Icons.expand_more, color: Colors.grey),
                  ]),
                ),
                if (notesOpen) ...[
                  _label('彩色标签（用逗号分隔）'),
                  TextField(controller: labelsCtrl, decoration: _dec('例如：备份、日常、微信')),
                  _label('任务备注'),
                  TextField(controller: noteCtrl, maxLines: 3, decoration: _dec('添加任务说明（保存在本机）')),
                ],
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: kQlxGreen, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: saving ? null : () => _save(isCopy: widget.copyMode),
                  child: Text(saving ? '保存中…' : (widget.copyMode ? '创建副本' : '保存任务')),
                ),
                if (widget.task != null && !widget.copyMode) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44), foregroundColor: kQlxGreen, side: const BorderSide(color: kQlxGreen), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: saving ? null : () => _save(isCopy: true),
                    icon: const Icon(Icons.copy_all_outlined, size: 18),
                    label: const Text('复制为新任务'),
                  ),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
