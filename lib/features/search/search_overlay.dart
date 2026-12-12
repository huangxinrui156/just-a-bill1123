import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../theme/card_theme_registry.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../../widgets/glass/notched_ticket.dart';
import '../transaction/transaction_editor_sheet.dart';

Future<void> showSearchOverlay(BuildContext context) {
  final ledger = context.read<LedgerProvider>();
  return showModalBottomSheet<void>(context: context, backgroundColor: Colors.transparent,
    useSafeArea: true, isScrollControlled: true, builder: (_) =>
      ChangeNotifierProvider.value(value: ledger, child: const SearchOverlay()));
}

class SearchOverlay extends StatefulWidget {
  const SearchOverlay({super.key});
  @override
  State<SearchOverlay> createState() => _SearchOverlayState();
}

class _SearchOverlayState extends State<SearchOverlay> {
  String query = '';
  String? category, account;
  TransactionType? type;

  Widget _filters(String title, Iterable<Widget> choices) => Row(children: [
    Text(title, style: const TextStyle(fontSize: 12)), const SizedBox(width: 8),
    Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
      child: Row(children: [for (final chip in choices)
        Padding(padding: const EdgeInsets.only(right: 6), child: chip)]))),
  ]);

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    final matches = ledger.snapshot.search(query: query.trim(), categoryId: category,
      accountId: account, type: type);
    return Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(heightFactor: .9, child: LumiGlassSurface(radius: 28,
        tint: const Color(0xE6F6F5F2), child: SafeArea(top: false,
          child: CustomScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                sliver: SliverList.list(children: [
                  Row(children: [Expanded(child: TextField(autofocus: true,
                    onChanged: (value) => setState(() => query = value),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
                      hintText: '检索交易', labelText: '关键词'))),
                    IconButton(tooltip: '关闭', onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close))]),
                  _filters('类型', [for (final entry in const <TransactionType?, String>{
                    null: '全部', TransactionType.expense: '支出', TransactionType.income: '收入'}.entries)
                    ChoiceChip(label: Text(entry.value), selected: type == entry.key,
                      onSelected: (_) => setState(() => type = entry.key))]),
                  _filters('分类', [for (final c in ledger.categories)
                    FilterChip(label: Text(c.name), selected: category == c.id,
                      onSelected: (on) => setState(() => category = on ? c.id : null))]),
                  _filters('账户', [for (final a in ledger.accounts)
                    FilterChip(label: Text(a.name), selected: account == a.id,
                      onSelected: (on) => setState(() => account = on ? a.id : null))]),
                  Text('共 ${matches.length} 笔', style: const TextStyle(color: Colors.black54)),
                ])),
              if (matches.isEmpty) const SliverToBoxAdapter(child: Padding(
                padding: EdgeInsets.all(32), child: Center(child: Text('没有符合条件的交易')))),
              SliverPadding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                sliver: SliverList.builder(itemCount: matches.length, itemBuilder: (_, i) {
                  final t = matches[i];
                  final c = ledger.snapshot.categoryById[t.categoryId];
                  final theme = ticketThemeFor(t.type == TransactionType.transfer ? 'transfer' : c?.themeKey);
                  final title = t.merchant.isNotEmpty ? t.merchant : c?.name ?? theme.label;
                  final d = t.occurredAt;
                  return Padding(padding: const EdgeInsets.symmetric(vertical: 5),
                    child: SizedBox(height: 78, child: NotchedTicketCard(theme: theme, horizontal: true,
                      onTap: () => showTransactionEditorSheet(context, existing: t),
                      top: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(children: [Icon(transactionIcon(t, c), color: theme.accentColor),
                          const SizedBox(width: 8), Expanded(child: Column(
                            mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text('${d.month}月${d.day}日 · ${c?.name ?? theme.label}',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: Colors.black54))]))])),
                      bottom: Padding(padding: const EdgeInsets.all(10),
                        child: Center(child: LumiMoney(t.amount, size: 19,
                          symbol: switch (t.type) {
                            TransactionType.income => '+¥',
                            TransactionType.transfer => '⇄ ¥',
                            TransactionType.expense => t.currency == 'CNY' ? '¥' : t.currency,
                          },
                          color: switch (t.type) {
                            TransactionType.income => lumiIncomeGreen,
                            TransactionType.transfer => lumiTransferBlue,
                            TransactionType.expense => lumiInk,
                          },
                        ))))));
                })),
            ])))));
  }
}
