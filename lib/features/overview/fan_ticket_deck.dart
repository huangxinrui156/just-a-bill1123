import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:lumi_ledger/data/models/models.dart';
import 'package:material_ui/material_ui.dart';
import '../../theme/card_theme_registry.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../../widgets/glass/notched_ticket.dart';

class FanTicketDeck extends StatefulWidget {
  const FanTicketDeck({
    super.key,
    required this.selectedDate,
    required this.transactions,
    required this.categories,
    required this.accounts,
    required this.onActiveThemeChanged,
    required this.onTapTransaction,
    this.focusId,
    this.expanded = false,
  });
  final DateTime selectedDate;
  final List<LedgerTransaction> transactions;
  final Map<String, Category> categories;
  final List<Account> accounts;
  final ValueChanged<TicketCardTheme> onActiveThemeChanged;
  final ValueChanged<LedgerTransaction> onTapTransaction;
  final String? focusId;
  final bool expanded;

  @override
  State<FanTicketDeck> createState() => _FanTicketDeckState();
}

class _FanTicketDeckState extends State<FanTicketDeck> {
  String? active;
  double drag = 0;
  TicketCardTheme? reported;

  @override
  void initState() {
    super.initState();
    active = widget.focusId;
  }

  int get index {
    if (widget.transactions.isEmpty) {
      return 0;
    }
    final found = widget.transactions.indexWhere((t) => t.id == active);
    return found < 0 ? 0 : found;
  }

  TicketCardTheme themeOf(LedgerTransaction t) => ticketThemeFor(
    t.type == TransactionType.transfer ? 'transfer' : widget.categories[t.categoryId]?.themeKey,
  );

  @override
  void didUpdateWidget(FanTicketDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusId != oldWidget.focusId && widget.focusId != null) {
      active = widget.focusId;
    }
  }

  void select(int targetIndex) {
    final list = widget.transactions;
    if (list.isEmpty) {
      return;
    }
    final clamped = targetIndex.clamp(0, list.length - 1);
    if (clamped == index) {
      HapticFeedback.selectionClick();
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => active = list[clamped].id);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.transactions;
    final selected = index;
    final theme = list.isEmpty ? ticketThemeFor(null) : themeOf(list[selected]);
    if (theme != reported) {
      reported = theme;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && reported == theme) {
          widget.onActiveThemeChanged(theme);
        }
      });
    }
    if (list.isEmpty) {
      final isToday = DateUtils.isSameDay(widget.selectedDate, DateTime.now());
      final emptyTitle = isToday
          ? '今日暂无消费记录'
          : '${widget.selectedDate.month}月${widget.selectedDate.day}日 暂无消费记录';
      return Center(
        child: SizedBox(
          width: widget.expanded ? 246 : 218,
          height: widget.expanded ? 244 : 204,
          child: LumiGlassSurface(
            tint: const Color(0xB8FFFAF2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.receipt_long_outlined, size: 40, color: Color(0xFF977462)),
                const SizedBox(height: 14),
                Text(emptyTitle, style: const TextStyle(fontWeight: FontWeight.w600, color: lumiInk)),
                const SizedBox(height: 6),
                const Text('轻点 + 或右上角星芒 AI 记一笔', style: TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
        ),
      );
    }

    final offsets = <int>[
      for (final n in const [-2, 2, -1, 1, 0])
        if (selected + n >= 0 && selected + n < list.length) n,
    ];

    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => drag = 0,
            onHorizontalDragUpdate: (d) => drag += d.delta.dx,
            onHorizontalDragEnd: (d) {
              final velocity = d.primaryVelocity ?? 0;
              if (drag.abs() > 22 || velocity.abs() > 180) {
                select(selected + ((velocity.abs() > 180 ? velocity : drag) < 0 ? 1 : -1));
              }
            },
            child: LayoutBuilder(
              builder: (context, bounds) {
                final h = widget.expanded
                    ? math.min(340.0, bounds.maxHeight - 16)
                    : math.min(266.0, bounds.maxHeight - 10);
                final w = widget.expanded
                    ? math.min(bounds.maxWidth * .66, h * .76)
                    : math.min(bounds.maxWidth * .55, h * .75);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final offset in offsets)
                      _positioned(
                        list[selected + offset],
                        offset,
                        bounds.maxWidth,
                        w,
                        h,
                        () => select(selected + offset),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        if (list.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0x30FFFFFF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x38FFFFFF)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < math.min(list.length, 6); i++)
                    Container(
                      width: i == selected ? 12 : 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: i == selected ? Colors.white : Colors.white54,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Text(
                    '${selected + 1} / ${list.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: lumiFigures,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _positioned(LedgerTransaction t, int slot, double width, double w, double h, VoidCallback focus) {
    final theme = themeOf(t);
    final category = widget.categories[t.categoryId];
    final account = widget.accounts.where((a) => a.id == t.accountId).firstOrNull;
    final title = t.merchant.trim().isEmpty ? category?.name ?? theme.label : t.merchant;
    final d = t.occurredAt.toLocal();
    const time = Duration(milliseconds: 420);
    final symbol = switch (t.type) {
      TransactionType.income => '+¥',
      TransactionType.transfer => '⇄ ¥',
      TransactionType.expense => t.currency == 'CNY' ? '¥' : t.currency,
    };
    final amountColor = switch (t.type) {
      TransactionType.income => lumiIncomeGreen,
      TransactionType.transfer => lumiTransferBlue,
      TransactionType.expense => lumiInk,
    };

    return AnimatedPositioned(
      key: ValueKey(t.id),
      duration: time,
      curve: Curves.easeOutBack,
      left: (width - w) / 2 + slot * w * .17,
      top: 4 + slot.abs() * 9.0,
      width: w,
      height: h,
      child: AnimatedRotation(
        turns: slot * 7 / 360,
        duration: time,
        curve: Curves.easeOutBack,
        child: AnimatedScale(
          scale: 1 - slot.abs() * .045,
          duration: time,
          child: NotchedTicketCard(
            theme: theme,
            dividerFraction: .64,
            onTap: slot == 0 ? () => widget.onTapTransaction(t) : focus,
            top: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: w - 22,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: theme.badgeColor,
                          border: Border.all(color: Colors.white, width: 4),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 7, offset: Offset(0, 3)),
                          ],
                        ),
                        child: Icon(transactionIcon(t, category), color: Colors.white, size: 25),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w700, color: lumiInk),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${d.month}月${d.day}日 · ${lumiWeekday(d)}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF5A524C)),
                      ),
                      Text(
                        [
                          category?.name ?? theme.label,
                          if (account != null) account.name,
                          if (t.source == 'mcp') 'MCP',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF7B726B)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            bottom: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: LumiMoney(t.amount, size: 27, symbol: symbol, color: amountColor)),
                  if (t.note.trim().isNotEmpty)
                    Text(
                      t.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.black54, fontSize: 11),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
