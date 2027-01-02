import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:qinglong_app/base/ql_app_bar.dart';
import 'package:qinglong_app/module/enhanced/qlx_style.dart';
import 'package:qinglong_app/module/enhanced/task_view_logic.dart';

class ViewEditPage extends StatefulWidget {
  final SavedView? initial;
  const ViewEditPage({super.key, this.initial});

  @override
  State<ViewEditPage> createState() => _ViewEditPageState();
}

class _ViewEditPageState extends State<ViewEditPage> {
  late TextEditingController nameCtrl;
  late String relation;
  late List<ViewRule> rules;
  late List<ViewSort> sorts;

  @override
  void initState() {
    super.initState();
    final v = widget.initial;
    nameCtrl = TextEditingController(text: v?.name ?? '');
    relation = v?.relation ?? 'all';
    rules = v?.rules.map((r) => ViewRule(prop: r.prop, op: r.op, value: r.value)).toList() ?? [];
    sorts = v?.sorts.map((s) => ViewSort(key: s.key, desc: s.desc)).toList() ?? [];
    if (rules.isEmpty) rules.add(ViewRule());
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    super.dispose();
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: Theme.of(context).cardColor,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      );

  Widget _dropdown<T>(T value, Map<T, String> labels, ValueChanged<T?> onChanged) {
    final safeVal = labels.containsKey(value) ? value : labels.keys.first;
    return DropdownButton<T>(
      value: safeVal,
      isExpanded: true,
      isDense: true,
      underline: const SizedBox.shrink(),
      items: labels.entries.map((e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis))).toList(),
      onChanged: onChanged,
    );
  }

  void _save() {
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写视图名称')));
      return;
    }
    final cleanRules = rules.where((r) => r.value.trim().isNotEmpty).toList();
    final v = SavedView(
      id: widget.initial?.id ?? 'view_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      hidden: widget.initial?.hidden ?? false,
      builtin: false,
      relation: relation,
      rules: cleanRules,
      sorts: sorts,
    );
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: QlAppBar(title: widget.initial == null ? '新建视图' : '编辑视图', actions: [
        CupertinoButton(
          onPressed: _save,
          child: const Text('保存', style: TextStyle(color: kQlxGreen, fontWeight: FontWeight.w600)),
        ),
      ]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            qlxCard(context, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('视图名称', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              TextField(controller: nameCtrl, decoration: _dec('例如：微信code / 备份任务')),
            ])),
            qlxCard(
              context,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('筛选条件', style: TextStyle(fontWeight: FontWeight.w600))),
                  SizedBox(
                    width: 132,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(color: kQlxGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                      child: _dropdown<String>(relation, const {'all': '满足所有(且)', 'any': '满足任一(或)'}, (v) => setState(() => relation = v ?? 'all')),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                ...List.generate(rules.length, (i) {
                  final r = rules[i];
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(children: [
                      Row(children: [
                        SizedBox(width: 88, child: _dropdown<String>(r.prop, viewPropLabels, (v) => setState(() => r.prop = v ?? 'name'))),
                        const SizedBox(width: 8),
                        SizedBox(width: 92, child: _dropdown<String>(r.op, viewOpLabels, (v) => setState(() => r.op = v ?? 'contains'))),
                        const Spacer(),
                        if (rules.length > 1)
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline, size: 20, color: Colors.redAccent),
                            onPressed: () => setState(() => rules.removeAt(i)),
                          ),
                      ]),
                      const SizedBox(height: 8),
                      TextFormField(
                        initialValue: r.value,
                        onChanged: (v) => r.value = v,
                        decoration: _dec('关键词，例如：电信、带抽奖'),
                      ),
                    ]),
                  );
                }),
                TextButton.icon(
                  onPressed: () => setState(() => rules.add(ViewRule())),
                  icon: const Icon(Icons.add, size: 18, color: kQlxGreen),
                  label: const Text('添加条件', style: TextStyle(color: kQlxGreen)),
                ),
              ]),
            ),
            qlxCard(
              context,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('视图内排序规则', style: TextStyle(fontWeight: FontWeight.w600)),
                ...List.generate(sorts.length, (i) {
                  final s = sorts[i];
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Expanded(child: _dropdown<String>(s.key, viewSortLabels, (v) => setState(() => s.key = v ?? 'time'))),
                      const SizedBox(width: 8),
                      SizedBox(width: 84, child: _dropdown<bool>(s.desc, const {false: '升序', true: '降序'}, (v) => setState(() => s.desc = v ?? false))),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20, color: Colors.grey),
                        onPressed: () => setState(() => sorts.removeAt(i)),
                      ),
                    ]),
                  );
                }),
                TextButton.icon(
                  onPressed: () => setState(() => sorts.add(ViewSort(key: 'time', desc: true))),
                  icon: const Icon(Icons.sort, size: 18, color: kQlxGreen),
                  label: const Text('添加排序', style: TextStyle(color: kQlxGreen)),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: kQlxGreen, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: _save,
                child: const Text('保存视图'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ViewsManagePage extends StatefulWidget {
  final List<SavedView> views;
  const ViewsManagePage({super.key, required this.views});

  @override
  State<ViewsManagePage> createState() => _ViewsManagePageState();
}

class _ViewsManagePageState extends State<ViewsManagePage> {
  late List<SavedView> items;

  @override
  void initState() {
    super.initState();
    items = widget.views.map((e) => e.copy()).toList();
  }

  void _done() => Navigator.of(context).pop(items);

  Future<void> _edit([SavedView? v]) async {
    final res = await Navigator.of(context).push<SavedView>(CupertinoPageRoute(builder: (_) => ViewEditPage(initial: v)));
    if (res == null) return;
    setState(() {
      if (v == null) {
        items.add(res);
      } else {
        final idx = items.indexWhere((e) => e.id == v.id);
        if (idx >= 0) items[idx] = res;
      }
    });
  }

  void _move(int from, int to) {
    if (to < 0 || to >= items.length) return;
    setState(() {
      final item = items.removeAt(from);
      items.insert(to, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: QlAppBar(title: '管理视图', canBack: true, backCall: _done, actions: [
        CupertinoButton(onPressed: _done, child: const Text('完成', style: TextStyle(color: kQlxGreen))),
      ]),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(top: 8),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final v = items[i];
                  return qlxCard(
                    context,
                    Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(v.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(
                            v.rules.isEmpty ? '内置视图' : '${v.rules.length} 个筛选条件 · ${v.relation == 'any' ? '任一满足' : '全部满足'}',
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ]),
                      ),
                      IconButton(icon: const Icon(Icons.arrow_upward, size: 20), onPressed: i == 0 ? null : () => _move(i, i - 1)),
                      IconButton(icon: const Icon(Icons.arrow_downward, size: 20), onPressed: i == items.length - 1 ? null : () => _move(i, i + 1)),
                      Switch(value: !v.hidden, activeColor: kQlxGreen, onChanged: (val) => setState(() => v.hidden = !val)),
                      IconButton(icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _edit(v)),
                      if (!v.builtin)
                        IconButton(icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent), onPressed: () => setState(() => items.removeAt(i))),
                    ],),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: kQlxGreen, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('新建视图'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showTaskSortSheet(
  BuildContext context, {
  required String currentKey,
  required bool currentDesc,
  required ValueChanged<ViewSort> onSelected,
}) {
  return showModalBottomSheet(
    context: context,
    builder: (ctx) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('排序方式', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ),
            ...viewSortLabels.entries.map((e) {
              final selected = currentKey == e.key;
              return ListTile(
                title: Text(e.value, style: TextStyle(color: selected ? kQlxGreen : null, fontWeight: selected ? FontWeight.w600 : null)),
                trailing: selected ? Text(currentDesc ? '降序' : '升序', style: const TextStyle(color: kQlxGreen)) : null,
                onTap: () {
                  final desc = selected ? !currentDesc : (e.key == 'time' || e.key == 'elapsed');
                  Navigator.of(ctx).pop();
                  onSelected(ViewSort(key: e.key, desc: desc));
                },
              );
            }),
          ],
        ),
      );
    },
  );
}
