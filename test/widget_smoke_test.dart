import 'package:flutter_test/flutter_test.dart';
import 'package:lumi_ledger/data/repositories/ledger_repository.dart';
import 'package:lumi_ledger/data/storage/memory_ledger_storage.dart';
import 'package:lumi_ledger/main.dart';
import 'package:lumi_ledger/state/ai_chat_provider.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(LedgerProvider, AiChatProvider)> _createAppProviders() async {
  SharedPreferences.setMockInitialValues({});
  final ledger = LedgerProvider(LedgerRepository(MemoryLedgerStorage()));
  await ledger.init();
  return (ledger, AiChatProvider(ledger));
}

Future<void> _pumpAppAtSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final (ledger, ai) = await _createAppProviders();
  await tester.pumpWidget(LumiLedgerApp(ledgerProvider: ledger, aiChatProvider: ai));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('summary header responds before release and only once per drag', (tester) async {
    await _pumpAppAtSize(tester, const Size(390, 844));
    final header = find.byKey(const ValueKey('summary-handle'));
    final food = find.text('当日饮食支出');
    final rect = tester.getRect(header);
    final finger = await tester.startGesture(rect.centerLeft + const Offset(32, 4));
    await finger.moveBy(const Offset(0, 14));
    await tester.pumpAndSettle();
    expect(food, findsNothing);
    await finger.moveBy(const Offset(0, -35));
    await finger.up();
    await tester.pumpAndSettle();
    expect(food, findsNothing);
    await tester.timedDrag(header, const Offset(0, -22), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(food, findsOneWidget);
    await tester.timedDragFrom(
      tester.getRect(header).topCenter + const Offset(0, 9),
      const Offset(0, 24),
      const Duration(milliseconds: 800),
    );
    await tester.pumpAndSettle();
    expect(food, findsNothing);
  });

  testWidgets('dragging from today button keeps date, tapping still jumps', (tester) async {
    await _pumpAppAtSize(tester, const Size(360, 800));
    final ledger = tester.widget<LumiLedgerApp>(find.byType(LumiLedgerApp)).ledgerProvider;
    ledger.selectDate(DateTime.now().subtract(const Duration(days: 2)));
    await tester.pumpAndSettle();
    final today = find.text('回到今天');
    await tester.timedDrag(today, const Offset(0, 25), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('当日总支出'), findsNothing);
    expect(today, findsOneWidget);
    await tester.tap(today);
    await tester.pumpAndSettle();
    expect(today, findsNothing);
    expect(find.text('当日总支出'), findsNothing);
  });

  testWidgets(
      '390x844 full shell smoke test across Overview collapse, food drawer, Calendar sync, Wallet safety, and AI overlay',
      (tester) async {
    await _pumpAppAtSize(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);

    // Overview page checks: top-left Search, 3 tabs only, NO 报告, Row 1 & Row 2 cards
    expect(find.text('检索'), findsOneWidget);
    expect(find.text('当日饮食支出'), findsOneWidget);
    expect(find.text('当日总支出'), findsOneWidget);
    expect(find.text('当日其他支出'), findsOneWidget);
    expect(find.text('概览'), findsOneWidget);
    expect(find.text('日历'), findsOneWidget);
    expect(find.text('钱包'), findsOneWidget);
    expect(find.text('报告'), findsNothing);

    // Collapse the Overview summary sheet ("小黑条") -> hides summary cards!
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(find.text('当日饮食支出'), findsNothing);
    expect(find.text('当日总支出'), findsNothing);
    expect(tester.takeException(), isNull);

    // Expand summary sheet back
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
    await tester.pumpAndSettle();
    expect(find.text('当日饮食支出'), findsOneWidget);

    // Tap 当日饮食支出 to open daily food breakdown drawer
    await tester.tap(find.text('当日饮食支出'));
    await tester.pumpAndSettle();
    expect(find.textContaining('饮食支出明细'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭').first);
    await tester.pumpAndSettle();

    // Open Search overlay from top-left button
    await tester.tap(find.text('检索'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    // Open transparent AI chat overlay from Overview top-right + verify Settings shortcut
    await tester.tap(find.byTooltip('AI 记账').first);
    await tester.pumpAndSettle();
    expect(find.text('琉璃 AI 助手'), findsOneWidget);
    expect(find.byTooltip('设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('关闭浮层'));
    await tester.pumpAndSettle();

    // Switch to Calendar tab + Year toggle + AI button
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(find.text('年'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('年'));
    await tester.pumpAndSettle();
    expect(find.text('全年消费概览'), findsOneWidget);
    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('AI 记账').first);
    await tester.pumpAndSettle();
    expect(find.text('琉璃 AI 助手'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭浮层'));
    await tester.pumpAndSettle();

    // Switch to Wallet tab + check accounts & savings goals + delete confirmation safety
    await tester.tap(find.text('钱包').first);
    await tester.pumpAndSettle();
    expect(find.text('剩余总余额'), findsOneWidget);
    expect(find.text('资金存放'), findsOneWidget);
    expect(find.text('目标存款'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tap an account card -> tap 删除账户 -> verify confirmation dialog appears before deleting
    await tester.tap(find.text('微信零钱'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除账户'));
    await tester.pumpAndSettle();
    expect(find.textContaining('删除账户「微信零钱」'), findsOneWidget);
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    expect(find.text('微信零钱'), findsOneWidget);

    await tester.tap(find.byTooltip('AI 记账').first);
    await tester.pumpAndSettle();
    expect(find.text('琉璃 AI 助手'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭浮层'));
    await tester.pumpAndSettle();

    // Switch back to Overview and test manual add updating food expense
    await tester.tap(find.text('概览'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('手动记账'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '100');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('360x800 compact viewport renders all 3 tabs and collapsed sheet with zero overflow',
      (tester) async {
    await _pumpAppAtSize(tester, const Size(360, 800));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('钱包').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Open Settings from Wallet and verify Cloud Sync & Remote MCP card renders without overflow
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('云端同步 & 远程 MCP'),
      300,
      scrollable: find.descendant(
        of: find.byType(ListView).last,
        matching: find.byType(Scrollable),
      ).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('云端同步 & 远程 MCP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
