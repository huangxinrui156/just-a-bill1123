import 'dart:math' as math;
import 'package:lumi_ledger/data/models/models.dart';
import 'package:material_ui/material_ui.dart';
import '../../theme/card_theme_registry.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../../widgets/glass/notched_ticket.dart';

class FanTicketDeck extends StatefulWidget {
  const FanTicketDeck({super.key, required this.transactions, required this.categories,
    required this.accounts, required this.onActiveThemeChanged, required this.onTapTransaction,
    this.focusId});
  final List<LedgerTransaction> transactions;
  final Map<String, Category> categories;
  final List<Account> accounts;
  final ValueChanged<TicketCardTheme> onActiveThemeChanged;
  final ValueChanged<LedgerTransaction> onTapTransaction;
  final String? focusId;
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
  int get index => math.max(0, widget.transactions.indexWhere((t) => t.id == active));
  TicketCardTheme themeOf(LedgerTransaction t) => ticketThemeFor(
    t.type == TransactionType.transfer ? 'transfer' : widget.categories[t.categoryId]?.themeKey);

  @override
  void didUpdateWidget(FanTicketDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusId != oldWidget.focusId && widget.focusId != null) active = widget.focusId;
  }
  void select(int i) {
    final list = widget.transactions;
    if (list.isNotEmpty) setState(() => active = list[i % list.length].id);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.transactions;
    final selected = index;
    final theme = list.isEmpty ? ticketThemeFor(null) : themeOf(list[selected]);
    if (theme != reported) {
      reported = theme;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && reported == theme) widget.onActiveThemeChanged(theme);
      });
    }
    if (list.isEmpty) {
      return Center(child: SizedBox(width: 206, height: 196,
        child: LumiGlassSurface(tint: const Color(0xB0FFFAF2), child: const Column(
          mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.receipt_long_outlined, size: 38, color: Color(0xFF977462)),
            SizedBox(height: 14), Text('今日暂无消费记录'),
            SizedBox(height: 6), Text('轻点 + 或右上角 AI 记一笔', style: TextStyle(fontSize: 12)),
          ]))));
    }
    final offsets = <int>[for (final n in [-2, 2, -1, 1, 0])
      if (n >= -((list.length - 1) ~/ 2) && n <= list.length ~/ 2) n];
    return GestureDetector(behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => drag = 0,
      onHorizontalDragUpdate: (d) => drag += d.delta.dx,
      onHorizontalDragEnd: (d) {
        final velocity = d.primaryVelocity ?? 0;
        if (drag.abs() > 22 || velocity.abs() > 180) {
          select(selected + ((velocity.abs() > 180 ? velocity : drag) < 0 ? 1 : -1));
        }
      }, child: LayoutBuilder(builder: (context, bounds) {
        final h = math.min(248.0, bounds.maxHeight - 36);
        final w = math.min(bounds.maxWidth * .46, h * .71);
        return Stack(clipBehavior: Clip.none, children: [for (final offset in offsets)
          _positioned(list[(selected + offset) % list.length], offset,
            bounds.maxWidth, w, h, () => select(selected + offset)),
        ]);
      }));
  }

  Widget _positioned(LedgerTransaction t, int slot, double width, double w, double h, VoidCallback focus) {
    final theme = themeOf(t);
    final category = widget.categories[t.categoryId];
    final account = widget.accounts.where((a) => a.id == t.accountId).firstOrNull;
    final title = t.merchant.trim().isEmpty ? category?.name ?? theme.label : t.merchant;
    final d = t.occurredAt;
    const time = Duration(milliseconds: 420);
    return AnimatedPositioned(key: ValueKey(t.id), duration: time, curve: Curves.easeOutBack,
      left: (width - w) / 2 + slot * w * .17, top: 4 + slot.abs() * 9.0, width: w, height: h,
      child: AnimatedRotation(turns: slot * 7 / 360, duration: time, curve: Curves.easeOutBack,
        child: AnimatedScale(scale: 1 - slot.abs() * .04, duration: time,
          child: NotchedTicketCard(theme: theme, dividerFraction: .64,
            onTap: slot == 0 ? () => widget.onTapTransaction(t) : focus,
            top: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: w - 22,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 48, height: 48, decoration: BoxDecoration(
                    color: theme.badgeColor, border: Border.all(color: Colors.white, width: 4),
                    borderRadius: BorderRadius.circular(13), boxShadow: const [
                      BoxShadow(color: Colors.black12, blurRadius: 7, offset: Offset(0, 3))]),
                    child: Icon(theme.icon, color: Colors.white)),
                  const SizedBox(height: 7), Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  Text('${d.month}月${d.day}日 · ${lumiWeekday(d)}', style: const TextStyle(fontSize: 12)),
                  Text([category?.name ?? theme.label, if (account != null) account.name].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                ])))),
            bottom: Padding(padding: const EdgeInsets.all(8), child: Column(
              mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: LumiMoney(t.amount, size: 26,
                  symbol: t.currency == 'CNY' ? '¥' : t.currency)),
                if (t.note.trim().isNotEmpty) Text(t.note, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.black54, fontSize: 11)),
              ]))))));
  }
}
