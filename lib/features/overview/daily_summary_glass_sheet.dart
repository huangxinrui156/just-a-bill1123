import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../../widgets/glass/notched_ticket.dart';

class DailySummaryGlassSheet extends StatelessWidget {
  const DailySummaryGlassSheet({super.key, required this.onAdd, required this.onFood});
  final VoidCallback onAdd, onFood;
  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    final summary = ledger.dailySummary;
    final day = ledger.selectedDate;
    final today = DateUtils.isSameDay(day, DateTime.now());
    final count = ledger.transactionsForSelectedDate.where((t) => t.type == TransactionType.expense).length;
    final share = summary.totalExpense > 0 ? (summary.foodExpense / summary.totalExpense).clamp(0.0, 1.0).toDouble() : 0.0;
    return ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: LumiGlassSurface(radius: 0, tint: const Color(0xAFFFF7F1),
        child: Padding(padding: EdgeInsets.fromLTRB(14, 6, 14, 104 + MediaQuery.paddingOf(context).bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(
              color: const Color(0x478D7266), borderRadius: BorderRadius.circular(3)))),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: Text('${day.month}月${day.day}日 · ${today ? "今日" : lumiWeekday(day)}',
                style: const TextStyle(fontWeight: FontWeight.w600))),
              Text('${summary.transactionCount} 笔', style: const TextStyle(fontSize: 12)),
              const SizedBox(width: 8), LumiGlassPill(onTap: onAdd, child: const Text('记一笔')),
            ]),
            const SizedBox(height: 12),
            LumiGlassSurface(radius: 22, tint: const Color(0xC6FFF2DF),
              child: InkWell(onTap: onFood, child: Padding(padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Text('🍜', style: TextStyle(fontSize: 15)),
                    const SizedBox(width: 6),
                    const Text('当日饮食支出', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: lumiInk)),
                    const Spacer(),
                    Text('${(share * 100).round()}%', style: const TextStyle(fontFeatures: lumiFigures)),
                  ]),
                  LumiMoney(summary.foodExpense, size: 34), const SizedBox(height: 9),
                  ClipPath(clipper: const NotchedTicketClipper(radius: 8, notch: 4, dividerFraction: .5),
                    child: SizedBox(height: 21, width: double.infinity, child: Stack(fit: StackFit.expand,
                      children: [const ColoredBox(color: Color(0xAFFFFFFF),
                        child: CustomPaint(painter: DiagonalStripePainter())),
                        FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: share,
                          child: const ColoredBox(color: Color(0xFFD5CCF1))) ]))),
                ])))),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _Metric('当日总支出', summary.totalExpense, '$count 笔支出',
                const Color(0xCEF4C9AD))),
              const SizedBox(width: 9),
              Expanded(child: _Metric('当日其他支出', summary.otherExpense, '非饮食分类',
                const Color(0xCEE0DFF7))),
            ]),
          ]))));
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.amount, this.detail, this.tint);
  final String label, detail;
  final double amount;
  final Color tint;
  @override
  Widget build(BuildContext context) => LumiGlassSurface(radius: 18, tint: tint,
    padding: const EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(label, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 12), LumiMoney(amount, size: 23),
        Text(detail, style: const TextStyle(fontSize: 11, color: Colors.black54))]));
}
