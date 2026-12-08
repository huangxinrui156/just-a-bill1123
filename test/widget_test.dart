import 'package:flutter_test/flutter_test.dart';
import 'package:lumi_ledger/main.dart';

void main() {
  testWidgets('placeholder smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const LumiLedgerPlaceholderApp());
    expect(find.text('琉璃账本'), findsOneWidget);
  });
}
