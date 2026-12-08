import 'dart:async';

import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/lumi_glass.dart';

Future<void> showTransactionEditorSheet(BuildContext context,
    {LedgerTransaction? existing, DateTime? initialDate, TransactionType? initialType}) {
  final ledger = context.read<LedgerProvider>();
  return showModalBottomSheet<void>(context: context, isScrollControlled: true,
    useSafeArea: true, backgroundColor: Colors.transparent,
    builder: (_) => ChangeNotifierProvider.value(value: ledger,
      child: TransactionEditorSheet(
        existing: existing, initialDate: initialDate, initialType: initialType)));
}

class TransactionEditorSheet extends StatefulWidget {
  const TransactionEditorSheet({super.key, this.existing, this.initialDate, this.initialType});
  final LedgerTransaction? existing;
  final DateTime? initialDate;
  final TransactionType? initialType;
  @override
  State<TransactionEditorSheet> createState() => _EditorState();
}

class _EditorState extends State<TransactionEditorSheet> {
  late TransactionType type;
  late DateTime date;
  late TextEditingController amount, merchant, note;
  String? account, destination, category, error;
  bool busy = false;
  LedgerProvider get ledger => context.read<LedgerProvider>();
  List<Category> get categories => ledger.categories.where((c) =>
      c.isIncome == (type == TransactionType.income)).toList();

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    final now = DateTime.now();
    final day = widget.initialDate ?? ledger.selectedDate;
    date = t?.occurredAt ?? DateTime(day.year, day.month, day.day, now.hour, now.minute);
    type = t?.type ?? widget.initialType ?? TransactionType.expense;
    account = t?.accountId ?? ledger.accounts.firstOrNull?.id;
    destination = t?.toAccountId;
    category = t == null ? categories.firstOrNull?.id : t.categoryId;
    amount = TextEditingController(text: t?.amount.toStringAsFixed(2) ?? '');
    merchant = TextEditingController(text: t?.merchant ?? '');
    note = TextEditingController(text: t?.note ?? '');
  }
  @override
  void dispose() {
    amount.dispose();
    merchant.dispose();
    note.dispose();
    super.dispose();
  }

  void _changeType(TransactionType next) => setState(() {
    type = next;
    if (!categories.any((c) => c.id == category)) category = categories.firstOrNull?.id;
    error = null;
  });

  Future<void> _save() async {
    if (busy) return;
    final value = double.tryParse(amount.text.trim());
    final ids = ledger.accounts.map((a) => a.id).toSet();
    if (value == null || !value.isFinite || value <= 0) {
      setState(() => error = '请输入大于零的有效金额');
      return;
    }
    if (!ids.contains(account) || (type == TransactionType.transfer &&
        (!ids.contains(destination) || account == destination))) {
      setState(() => error = type == TransactionType.transfer ? '请选择不同的转出和转入账户' : '请选择账户');
      return;
    }
    final old = widget.existing;
    final t = LedgerTransaction(id: old?.id, type: type, amount: value,
      currency: old?.currency ?? 'CNY', accountId: account!,
      toAccountId: type == TransactionType.transfer ? destination : null,
      categoryId: type == TransactionType.transfer ? null : category,
      occurredAt: date, merchant: merchant.text.trim(), note: note.text.trim(),
      source: old?.source ?? 'manual');
    await _commit(() => old == null ? ledger.addTransaction(t) : ledger.updateTransaction(t));
  }

  Future<void> _commit(FutureOr<void> Function() action) async {
    setState(() { busy = true; error = null; });
    try {
      await action();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() { busy = false; error = '操作失败，请重试'; });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
      AlertDialog(title: const Text('删除这笔交易？'), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
      ]));
    if (confirmed == true && mounted) await _commit(() => ledger.deleteTransaction(widget.existing!.id));
  }
  Future<void> _pickDate() async {
    final picked = await showDatePicker(context: context, initialDate: date,
      firstDate: DateTime(date.year < 1900 ? date.year : 1900),
      lastDate: DateTime(date.year > 2200 ? date.year : 2200, 12, 31));
    if (picked != null && mounted) {
      setState(() => date = DateTime(
        picked.year, picked.month, picked.day, date.hour, date.minute));
    }
  }
  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(date));
    if (picked != null && mounted) {
      setState(() => date = DateTime(
        date.year, date.month, date.day, picked.hour, picked.minute));
    }
  }

  Widget _choices(String title, List<Widget> chips) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title),
        Wrap(spacing: 6, runSpacing: 2, children: chips)]));

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<LedgerProvider>().accounts;
    final currency = widget.existing?.currency ?? 'CNY';
    return Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .88),
        child: LumiGlassSurface(radius: 28,
        tint: const Color(0xEBFAF6F1), child: SafeArea(top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: Text(widget.existing == null ? '记一笔' : '编辑交易',
                style: Theme.of(context).textTheme.titleLarge)),
                IconButton(tooltip: '关闭', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
              SegmentedButton<TransactionType>(segments: const [
                ButtonSegment(value: TransactionType.expense, label: Text('支出')),
                ButtonSegment(value: TransactionType.income, label: Text('收入')),
                ButtonSegment(value: TransactionType.transfer, label: Text('转账')),
              ], selected: {type}, onSelectionChanged: (s) => _changeType(s.first)),
              TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, fontFeatures: lumiFigures),
                decoration: InputDecoration(labelText: '金额', prefixText: currency == 'CNY' ? '¥ ' : '$currency ')),
              Wrap(spacing: 6, children: [for (final n in [15, 28, 50, 100])
                ActionChip(label: Text('${currency == "CNY" ? "¥" : currency}$n'),
                  onPressed: () => amount.text = n.toString())]),
              _choices(type == TransactionType.transfer ? '转出账户' : '账户', [
                for (final a in accounts) ChoiceChip(label: Text(a.name), selected: a.id == account,
                  showCheckmark: false,
                  selectedColor: lumiOverviewAccent.withValues(alpha: .16),
                  side: BorderSide(color: a.id == account ? lumiOverviewAccent : Colors.black12),
                  onSelected: (_) => setState(() {
                    account = a.id;
                    if (destination == account) destination = null;
                  }))]),
              if (type == TransactionType.transfer)
                _choices('转入账户', [for (final a in accounts.where((a) => a.id != account))
                  ChoiceChip(label: Text(a.name), selected: a.id == destination,
                    showCheckmark: false,
                    selectedColor: lumiOverviewAccent.withValues(alpha: .16),
                    side: BorderSide(color: a.id == destination ? lumiOverviewAccent : Colors.black12),
                    onSelected: (_) => setState(() => destination = a.id))])
              else
                _choices('分类', [for (final c in categories) ChoiceChip(
                  avatar: Icon(lumiIconForKey(c.iconKey), size: 17,
                    color: c.id == category ? lumiOverviewAccent : lumiInk),
                  label: Text(c.isFood ? '${c.name} · 饮食' : c.name), selected: c.id == category,
                  showCheckmark: false,
                  selectedColor: lumiOverviewAccent.withValues(alpha: .16),
                  side: BorderSide(color: c.id == category ? lumiOverviewAccent : Colors.black12),
                  onSelected: (_) => setState(() => category = c.id))]),
              Wrap(spacing: 8, children: [
                ActionChip(avatar: const Icon(Icons.calendar_today, size: 16),
                  label: Text('${date.year}/${date.month}/${date.day}'), onPressed: _pickDate),
                ActionChip(avatar: const Icon(Icons.schedule, size: 16),
                  label: Text(TimeOfDay.fromDateTime(date).format(context)), onPressed: _pickTime)]),
              TextField(controller: merchant, decoration: const InputDecoration(labelText: '商户名称')),
              TextField(controller: note, maxLines: 2, decoration: const InputDecoration(labelText: '备注')),
            ]))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 6),
                  FilledButton(onPressed: busy ? null : _save, child: const Text('保存')),
                  if (widget.existing != null)
                    TextButton(onPressed: busy ? null : _delete, child: const Text('删除交易')),
                ],
              ),
            ),
          ])))));
  }
}
