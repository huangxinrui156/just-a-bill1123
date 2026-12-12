import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/card_theme_registry.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/ambient_backdrop.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../../widgets/glass/notched_ticket.dart';
import '../transaction/transaction_editor_sheet.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, this.onAiPressed});
  final VoidCallback? onAiPressed;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  bool _yearMode = false;

  void _shiftMonth(LedgerProvider ledger, int delta) {
    final m = ledger.calendarMonth;
    ledger.setCalendarMonth(DateTime(m.year, m.month + delta));
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    final summary = ledger.monthlySummary;
    final snapshot = ledger.snapshot;
    final bills = ledger.monthlyTransactions;
    final month = ledger.calendarMonth;
    final selectedDay = ledger.selectedCalendarDay;
    final annual = _yearMode ? snapshot.annual(month.year) : const <int, double>{};

    return Material(
      color: Colors.transparent,
      child: AmbientBackdrop.calendar(
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 14, 6),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: '上个月',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                            padding: EdgeInsets.zero,
                            onPressed: () => _shiftMonth(ledger, -1),
                            icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                          ),
                          Flexible(
                            child: Text(
                              _yearMode ? '${month.year}年' : '${month.month}月',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (!_yearMode)
                            Padding(
                              padding: const EdgeInsets.only(left: 5, top: 3),
                              child: Text(
                                '${month.year}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ),
                          IconButton(
                            tooltip: '下个月',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                            padding: EdgeInsets.zero,
                            onPressed: () => _shiftMonth(ledger, 1),
                            icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                          ),
                          const Spacer(),
                          LumiGlassPill(
                            onTap: () => setState(() => _yearMode = !_yearMode),
                            child: Text(
                              _yearMode ? '月' : '年',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          LumiGlassIconButton(
                            icon: Icons.auto_awesome_rounded,
                            label: 'AI 记账',
                            onPressed: widget.onAiPressed ?? () {},
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _yearMode ? '全年消费概览' : '${summary.transactionCount} 笔',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: LumiMoney(
                                  _yearMode
                                      ? annual.values.fold(0.0, (a, b) => a + b)
                                      : summary.totalExpense,
                                  size: 32,
                                  color: Colors.white,
                                ),
                              ),
                              if (!_yearMode) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      '饮食 ¥${summary.foodExpense.toStringAsFixed(0)} · 其他 ¥${summary.otherExpense.toStringAsFixed(0)}',
                                      maxLines: 1,
                                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: _yearMode
                          ? _YearGridCard(
                              year: month.year,
                              activeMonth: month.month,
                              totals: annual,
                              onPickMonth: (m) {
                                ledger.setCalendarMonth(DateTime(month.year, m));
                                setState(() => _yearMode = false);
                              },
                            )
                          : _MonthHeatmapCard(
                              month: month,
                              summary: summary,
                              selectedDay: selectedDay,
                              onSelectDay: (d) =>
                                  ledger.selectCalendarDay(selectedDay == d ? null : d),
                            ),
                    ),
                  ),
                  if (!_yearMode) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                        child: Row(
                          children: [
                            Text(
                              selectedDay == null
                                  ? '${month.month}月消费明细 (${bills.length})'
                                  : '${month.month}月$selectedDay日明细 (${bills.length})',
                              style: const TextStyle(
                                color: lumiInk,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            if (selectedDay != null)
                              ActionChip(
                                label: const Text('查看全月', style: TextStyle(fontSize: 12)),
                                onPressed: () => ledger.selectCalendarDay(null),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (bills.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, 120),
                          child: LumiGlassSurface(
                            radius: 20,
                            padding: EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                '该时段暂无账单记录',
                                style: TextStyle(color: Color(0xFF6B6560)),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 120),
                        sliver: SliverList.separated(
                          itemCount: bills.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final tx = bills[index];
                            final cat = snapshot.categoryById[tx.categoryId];
                            final acc = ledger.accounts
                                .where((a) => a.id == tx.accountId)
                                .firstOrNull;
                            final theme = ticketThemeFor(
                              tx.type == TransactionType.transfer ? 'transfer' : cat?.themeKey,
                            );
                            final title = tx.merchant.isNotEmpty
                                ? tx.merchant
                                : (cat?.name ??
                                    (tx.type == TransactionType.transfer ? '账户互转' : '消费'));
                            final local = tx.occurredAt.toLocal();
                            final sub =
                                '${local.month}月${local.day}日 ${lumiWeekday(local)} · ${acc?.name ?? ''}';
                            return SizedBox(
                              height: 78,
                              child: NotchedTicketCard(
                                theme: theme,
                                horizontal: true,
                                dividerFraction: .68,
                                onTap: () => showTransactionEditorSheet(context, existing: tx),
                                top: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: theme.accentColor.withValues(alpha: .14),
                                          borderRadius: BorderRadius.circular(11),
                                        ),
                                        child: Icon(transactionIcon(tx, cat), color: theme.accentColor, size: 20),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    title,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: lumiInk,
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                                if (tx.source == 'mcp') ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: lumiAccent.withValues(alpha: .14),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: const Text(
                                                      'MCP',
                                                      style: TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.w700,
                                                        color: lumiAccent,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              sub,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFF706A65),
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                bottom: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: LumiMoney(
                                      tx.amount,
                                      size: 18,
                                      symbol: tx.type == TransactionType.income ? '+¥' : '¥',
                                      color: tx.type == TransactionType.income
                                          ? const Color(0xFF287D57)
                                          : lumiInk,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthHeatmapCard extends StatelessWidget {
  const _MonthHeatmapCard({
    required this.month,
    required this.summary,
    required this.selectedDay,
    required this.onSelectDay,
  });
  final DateTime month;
  final MonthlySummary summary;
  final int? selectedDay;
  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = DateTime(month.year, month.month, 1).weekday - 1;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final now = DateTime.now();
    final isCurrentMonth = now.year == month.year && now.month == month.month;
    final maxDaily = summary.maxDailyExpense;

    return LumiGlassSurface(
      radius: 26,
      tint: const Color(0x5CEEEFF2),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        children: [
          Row(
            children: const ['一', '二', '三', '四', '五', '六', '日']
                .map(
                  (w) => Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: TextStyle(
                          color: Color(0xFF5D6268),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (context, index) {
              final day = index - leadingBlanks + 1;
              if (day < 1 || day > daysInMonth) {
                return const SizedBox.shrink();
              }
              final spent = summary.dailyTotals[day] ?? 0;
              final intensity = maxDaily > 0 ? (spent / maxDaily).clamp(0.0, 1.0) : 0.0;
              final isToday = isCurrentMonth && now.day == day;
              final isSelected = selectedDay == day;
              final bgColor = spent > 0
                  ? Color.lerp(
                      const Color(0x98FFFFFF),
                      const Color(0xE8CF6B42),
                      0.14 + intensity * 0.72,
                    )!
                  : const Color(0x72FFFFFF);
              final lightText = intensity > 0.78;

              return InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => onSelectDay(day),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: isSelected ? lumiCalendarAccent : const Color(0x70FFFFFF),
                      width: isSelected ? 1.8 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isToday || isSelected ? FontWeight.w800 : FontWeight.w600,
                          color: lightText ? Colors.white : lumiInk,
                        ),
                      ),
                      if (spent > 0) ...[
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '¥${spent >= 100 ? spent.toStringAsFixed(0) : spent.toStringAsFixed(1)}',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontFeatures: lumiFigures,
                              fontWeight: FontWeight.w600,
                              color: lightText
                                  ? Colors.white.withValues(alpha: .94)
                                  : const Color(0xFF3E3A37),
                            ),
                          ),
                        ),
                      ],
                      if (isToday)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 14,
                          height: 2,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD94336),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _YearGridCard extends StatelessWidget {
  const _YearGridCard({
    required this.year,
    required this.activeMonth,
    required this.totals,
    required this.onPickMonth,
  });
  final int year, activeMonth;
  final Map<int, double> totals;
  final ValueChanged<int> onPickMonth;

  @override
  Widget build(BuildContext context) {
    final peak = totals.values.fold(0.0, (a, b) => b > a ? b : a);
    return Padding(
      padding: const EdgeInsets.only(bottom: 110),
      child: LumiGlassSurface(
        radius: 26,
        tint: const Color(0x5CEEEFF2),
        padding: const EdgeInsets.all(14),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 12,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.25,
          ),
          itemBuilder: (context, index) {
            final m = index + 1;
            final spent = totals[m] ?? 0;
            final ratio = peak > 0 ? (spent / peak).clamp(0.0, 1.0) : 0.0;
            final active = m == activeMonth;
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onPickMonth(m),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0x90FFFFFF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: active ? lumiCalendarAccent : Colors.white70,
                    width: active ? 1.6 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$m月',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: lumiInk),
                    ),
                    const Spacer(),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '¥${spent.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          fontFeatures: lumiFigures,
                          color: lumiInk,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        backgroundColor: const Color(0x285B6168),
                        valueColor: const AlwaysStoppedAnimation(lumiCalendarAccent),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
