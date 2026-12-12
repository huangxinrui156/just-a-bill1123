import 'ledger_icons.dart';
import '../data/models/models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

const lumiInk = Color(0xFF282625);
const lumiAccent = Color(0xFF326CB4);
const lumiOverviewAccent = Color(0xFF9E563B);
const lumiCalendarAccent = Color(0xFF45607A);
const lumiWalletAccent = Color(0xFF436A78);
const lumiIncomeGreen = Color(0xFF2B7A57);
const lumiTransferBlue = Color(0xFF3F6A8C);
const lumiFigures = [FontFeature.tabularFigures()];
final _money = NumberFormat('#,##0.00', 'en_US');

ThemeData buildLumiThemeData() {
  final scheme = ColorScheme.fromSeed(
    seedColor: lumiOverviewAccent,
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    dialogTheme: DialogThemeData(
      backgroundColor: const Color(0xF5F7F3EE),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Color(0xF2F8F5F1),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x99FFFFFF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0x22000000)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0x1E000000)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: lumiOverviewAccent, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0x99FFFFFF),
      selectedColor: const Color(0x289E563B),
      side: const BorderSide(color: Color(0x1F000000)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelStyle: const TextStyle(color: lumiInk, fontSize: 12.5),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? const Color(0x2A9E563B)
              : const Color(0x88FFFFFF),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? lumiOverviewAccent : lumiInk,
        ),
        side: WidgetStateProperty.all(const BorderSide(color: Color(0x1F000000))),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: lumiOverviewAccent,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: lumiInk,
        backgroundColor: const Color(0x70FFFFFF),
        side: const BorderSide(color: Color(0x24000000)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xE8322E2B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

(String, String) formatMoneyParts(double amount) {
  final formatted = _money.format(amount);
  final point = formatted.lastIndexOf('.');
  return point < 0
      ? (formatted, '')
      : (formatted.substring(0, point), formatted.substring(point));
}

class LumiMoney extends StatelessWidget {
  const LumiMoney(this.amount, {super.key, this.size = 30,
    this.symbol = '¥', this.color = lumiInk});
  final double amount, size;
  final String symbol;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (whole, decimal) = formatMoneyParts(amount);
    return FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
      child: Text.rich(TextSpan(children: [
        TextSpan(text: symbol, style: TextStyle(fontSize: size * .62)),
        TextSpan(text: whole),
        TextSpan(text: decimal, style: TextStyle(fontSize: size * .66)),
      ]), maxLines: 1, style: TextStyle(color: color, fontSize: size,
        fontWeight: FontWeight.w700, fontFeatures: lumiFigures)),
    );
  }
}

String lumiWeekday(DateTime day) => '周${'一二三四五六日'[day.weekday - 1]}';

IconData transactionIcon(LedgerTransaction tx, Category? category) {
  if (tx.type == TransactionType.transfer) return ledgerIcons['transfer']!.icon;
  if (category == null) return lumiIconForKey(tx.type == TransactionType.income ? 'salary' : 'other');
  return categoryIcon(category);
}

IconData categoryIcon(Category category) {
  final key = category.iconKey;
  if (key.startsWith('lumi:')) return lumiIconForKey(key);
  final named = ledgerIcons.values.where((item) => item.label == category.name).firstOrNull;
  if (named != null) return named.icon;
  return lumiIconForKey(switch (category.name) {
    '奶茶零食' => 'tea',
    '日用百货' => 'daily',
    '医疗健康' => 'medicine',
    '兼职理财' => 'interest',
    '红包退款' => 'gift',
    _ => key,
  });
}

IconData accountIcon(Account account) {
  final name = account.name;
  if (name.contains('余额宝')) return lumiIconForKey('yuebao');
  if (name.toLowerCase().contains('apple')) return lumiIconForKey('apple');
  if (account.type == AccountType.cash) return lumiIconForKey('cash');
  if (account.type == AccountType.bankCard) {
    if (name.contains('农商')) return lumiIconForKey('rural');
    if (name.contains('招行') || name.contains('招商')) return lumiIconForKey('cmb');
    if (name.contains('建行') || name.contains('建设银行')) return lumiIconForKey('ccb');
    return lumiIconForKey('bank');
  }
  return lumiIconForKey(account.iconKey);
}

IconData lumiIconForKey(String iconKey) {
  final key = switch (iconKey) {
    'food' || 'restaurant' => 'lunch',
    'local_cafe' => 'coffee',
    'eco' => 'fruit',
    'transport' || 'directions_transit' => 'bus',
    'shopping_bag' => 'shopping',
    'entertainment' || 'sports_esports' => 'game',
    'subscription' || 'subscriptions' => 'software',
    'housing' || 'home' => 'dorm',
    'payments' => 'salary',
    'credit_card' => 'bank',
    _ => iconKey.replaceFirst(RegExp(r'^lumi:'), ''),
  };
  return ledgerIcons[key]?.icon ?? (key == 'category' ? Icons.grid_view_rounded : Icons.receipt_long_rounded);
}
