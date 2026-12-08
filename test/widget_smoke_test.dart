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
  testWidgets('390x844 full shell smoke test across all 3 tabs, AI overlay, Search, and add',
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

    // Open Search overlay from top-left button
    await tester.tap(find.text('检索'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    // Open transparent AI chat overlay from Overview top-right
    await tester.tap(find.byTooltip('AI 记账').first);
    await tester.pumpAndSettle();
    expect(find.text('琉璃 AI 助手'), findsOneWidget);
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

    // Open AI from Calendar top-right
    await tester.tap(find.byTooltip('AI 记账').first);
    await tester.pumpAndSettle();
    expect(find.text('琉璃 AI 助手'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭浮层'));
    await tester.pumpAndSettle();

    // Switch to Wallet tab + check accounts & savings goals + AI button
    await tester.tap(find.text('钱包').first);
    await tester.pumpAndSettle();
    expect(find.text('剩余总余额'), findsOneWidget);
    expect(find.text('资金存放'), findsOneWidget);
    expect(find.text('目标存款'), findsOneWidget);
    expect(tester.takeException(), isNull);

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

  testWidgets('360x800 compact viewport renders all 3 tabs with zero overflow', (tester) async {
    await _pumpAppAtSize(tester, const Size(360, 800));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('钱包').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
