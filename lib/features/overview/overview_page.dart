import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../theme/card_theme_registry.dart';
import '../../widgets/glass/ambient_backdrop.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../search/search_overlay.dart';
import '../transaction/transaction_editor_sheet.dart';
import 'daily_summary_glass_sheet.dart';
import 'fan_ticket_deck.dart';
import 'week_marked_date_ruler.dart';

class OverviewPage extends StatefulWidget {
  const OverviewPage({super.key, this.onAiPressed, this.onAccentChanged});
  final VoidCallback? onAiPressed;
  final ValueChanged<Color>? onAccentChanged;

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  TicketCardTheme theme = ticketThemeFor(null);
  final scroll = ScrollController();
  String? focusId;
  int focusVersion = 0;
  bool _sheetCollapsed = false;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    final snapshot = ledger.snapshot;
    final bills = ledger.transactionsForSelectedDate;
    final date = ledger.selectedDate;
    final screenH = MediaQuery.sizeOf(context).height;
    final deckHeight = _sheetCollapsed
        ? (screenH * .50).clamp(290.0, 390.0).toDouble()
        : (screenH * .35).clamp(236.0, 300.0).toDouble();

    void add() => showTransactionEditorSheet(context, initialDate: date);

    return Material(
      color: Colors.transparent,
      child: AmbientBackdrop(
        activeColor: theme.ambientTopColor,
        midColor: theme.ambientMidColor,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: CustomScrollView(
                controller: scroll,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                      child: Row(
                        children: [
                          LumiGlassPill(
                            onTap: () => showSearchOverlay(context),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.search_rounded, color: Colors.white, size: 18),
                                SizedBox(width: 6),
                                Text('检索', style: TextStyle(color: Colors.white)),
                              ],
                            ),
                          ),
                          const Spacer(),
                          LumiGlassIconButton(
                            icon: Icons.add,
                            label: '手动记账',
                            onPressed: add,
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
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      height: deckHeight,
                      child: FanTicketDeck(
                        key: ValueKey((date.year, date.month, date.day, focusVersion)),
                        selectedDate: date,
                        expanded: _sheetCollapsed,
                        transactions: bills,
                        categories: snapshot.categoryById,
                        accounts: ledger.accounts,
                        focusId: focusId,
                        onActiveThemeChanged: (next) {
                          if (mounted && next != theme) {
                            setState(() => theme = next);
                            widget.onAccentChanged?.call(next.accentColor);
                          }
                        },
                        onTapTransaction: (t) => showTransactionEditorSheet(context, existing: t),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: WeekMarkedDateRuler(
                      selectedDate: date,
                      expenseDates: {
                        for (final t in ledger.transactions)
                          if (t.type == TransactionType.expense) DateUtils.dateOnly(t.occurredAt),
                      },
                      onDateSelected: ledger.selectDate,
                    ),
                  ),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: DailySummaryGlassSheet(
                          collapsed: _sheetCollapsed,
                          onToggleCollapsed: () => setState(() => _sheetCollapsed = !_sheetCollapsed),
                          onSetCollapsed: (value) => setState(() => _sheetCollapsed = value),
                        ),
                      ),
                    ),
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
