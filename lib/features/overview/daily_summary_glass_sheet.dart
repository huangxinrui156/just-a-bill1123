import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/card_theme_registry.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../../widgets/glass/notched_ticket.dart';
import '../transaction/transaction_editor_sheet.dart';

class DailySummaryGlassSheet extends StatelessWidget {
  const DailySummaryGlassSheet({
    super.key,
    required this.collapsed,
    required this.onToggleCollapsed,
    required this.onSetCollapsed,
  });

  final bool collapsed;
  final VoidCallback onToggleCollapsed;
  final ValueChanged<bool> onSetCollapsed;

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    final summary = ledger.dailySummary;
    final day = ledger.selectedDate;
    final today = DateUtils.isSameDay(day, DateTime.now());
    final expenseBills = ledger.transactionsForSelectedDate
        .where((t) => t.type == TransactionType.expense)
        .toList();
    final foodBills = expenseBills
        .where((t) => ledger.snapshot.categoryById[t.categoryId]?.isFood == true)
        .toList();
    final share = summary.totalExpense > 0
        ? (summary.foodExpense / summary.totalExpense).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final bottomInset = 114 + MediaQuery.paddingOf(context).bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: LumiGlassSurface(
        radius: 0,
        tint: const Color(0xBCFFF8F3),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (v > 180 && !collapsed) {
              HapticFeedback.selectionClick();
              onSetCollapsed(true);
            } else if (v < -180 && collapsed) {
              HapticFeedback.selectionClick();
              onSetCollapsed(false);
            }
          },
          child: AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SummaryHandle(
                    collapsed: collapsed,
                    onSetCollapsed: onSetCollapsed,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onToggleCollapsed();
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 4.5,
                              decoration: BoxDecoration(
                                color: const Color(0x55755B4E),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${day.month}月${day.day}日 · ${today ? "今日" : lumiWeekday(day)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: lumiInk,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${summary.transactionCount} 笔',
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF6B6058)),
                                ),
                                if (!today) ...[
                                  const SizedBox(width: 8),
                                  LumiGlassPill(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      ledger.selectDate(DateTime.now());
                                    },
                                    child: const Text(
                                      '回到今天',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: lumiOverviewAccent,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 4),
                                Icon(
                                  collapsed
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  size: 20,
                                  color: const Color(0xFF6B6058),
                                ),
                              ],
                            ),
                            if (collapsed)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '总支出 ¥${summary.totalExpense.toStringAsFixed(2)}',
                                  style: const TextStyle(fontSize: 12, fontFeatures: lumiFigures,
                                      color: Color(0xFF5D524A), fontWeight: FontWeight.w600),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!collapsed) ...[
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: LumiGlassSurface(
                        radius: 22,
                        tint: const Color(0xD4FFF3E7),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => _showDailyFoodDrawer(context, day, foodBills),
                          child: Padding(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: lumiOverviewAccent.withValues(alpha: .14),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: const Icon(
                                        Icons.restaurant_rounded,
                                        size: 14,
                                        color: lumiOverviewAccent,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    const Text(
                                      '当日饮食支出',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: lumiInk,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${foodBills.length} 笔',
                                      style: const TextStyle(fontSize: 11, color: Colors.black54),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${(share * 100).round()}%',
                                      style: const TextStyle(
                                        fontFeatures: lumiFigures,
                                        fontWeight: FontWeight.w600,
                                        color: lumiOverviewAccent,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                LumiMoney(summary.foodExpense, size: 33),
                                const SizedBox(height: 9),
                                ClipPath(
                                  clipper: const NotchedTicketClipper(
                                    radius: 8,
                                    notch: 4,
                                    dividerFraction: .5,
                                  ),
                                  child: SizedBox(
                                    height: 20,
                                    width: double.infinity,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        const ColoredBox(
                                          color: Color(0xAFFFFFFF),
                                          child: CustomPaint(painter: DiagonalStripePainter()),
                                        ),
                                        FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: share,
                                          child: const DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [Color(0xFFEAA47E), Color(0xFFD17752)],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _Metric(
                              '当日总支出',
                              summary.totalExpense,
                              '${expenseBills.length} 笔支出',
                              const Color(0xD8F3D5BF),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: _Metric('当日其他支出', summary.otherExpense, '非饮食分类', const Color(0xD8F6ECE4)),
                          ),
                        ],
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

  void _showDailyFoodDrawer(BuildContext context, DateTime day, List<LedgerTransaction> foodBills) {
    final ledger = context.read<LedgerProvider>();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: ledger,
        child: LumiGlassSurface(
          radius: 28,
          tint: const Color(0xECFAF5F0),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0x40755B4E),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.restaurant_rounded, color: lumiOverviewAccent, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${day.month}月${day.day}日 · 饮食支出明细 (${foodBills.length} 笔)',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: lumiInk),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (foodBills.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text('当日暂无饮食类支出记录', style: TextStyle(color: Colors.black54)),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .45),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: foodBills.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final tx = foodBills[i];
                      final cat = ledger.snapshot.categoryById[tx.categoryId];
                      final acc = ledger.accounts.where((a) => a.id == tx.accountId).firstOrNull;
                      final theme = ticketThemeFor(cat?.themeKey);
                      return SizedBox(
                        height: 68,
                        child: NotchedTicketCard(
                          theme: theme,
                          horizontal: true,
                          onTap: () {
                            Navigator.pop(ctx);
                            showTransactionEditorSheet(context, existing: tx);
                          },
                          top: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: [
                                Icon(transactionIcon(tx, cat), color: theme.accentColor, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tx.merchant.isNotEmpty ? tx.merchant : (cat?.name ?? '饮食'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        '${cat?.name ?? ''} · ${acc?.name ?? ''}',
                                        style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          bottom: Center(child: LumiMoney(tx.amount, size: 17)),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.amount, this.detail, this.tint);
  final String label, detail;
  final double amount;
  final Color tint;

  @override
  Widget build(BuildContext context) => LumiGlassSurface(
    radius: 18,
    tint: tint,
    padding: const EdgeInsets.all(13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: lumiInk)),
        const SizedBox(height: 10),
        LumiMoney(amount, size: 23),
        const SizedBox(height: 2),
        Text(detail, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      ],
    ),
  );
}

// Limit the smaller touch threshold to the handle and date row. The cards
// below retain the original fling and the surrounding scroll view's slop.
class _SummaryHandle extends StatefulWidget {
  const _SummaryHandle({required this.collapsed, required this.onSetCollapsed, required this.child});
  final bool collapsed;
  final ValueChanged<bool> onSetCollapsed;
  final Widget child;

  @override
  State<_SummaryHandle> createState() => _SummaryHandleState();
}

class _SummaryHandleState extends State<_SummaryHandle> {
  double _dy = 0;
  bool _triggered = false;

  void _check(double value, double threshold) {
    if (_triggered || (widget.collapsed ? -value : value) < threshold) return;
    _triggered = true;
    HapticFeedback.selectionClick();
    widget.onSetCollapsed(!widget.collapsed);
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 8)),
      child: GestureDetector(
        key: const ValueKey('summary-handle'),
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: (_) {
          _dy = 0;
          _triggered = false;
        },
        onVerticalDragUpdate: (details) {
          _dy += details.delta.dy;
          _check(_dy, 12);
        },
        onVerticalDragEnd: (details) => _check(details.primaryVelocity ?? 0, 180),
        child: widget.child,
      ),
    );
  }
}
