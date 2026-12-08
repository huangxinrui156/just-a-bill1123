import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

const lumiInk = Color(0xFF282625);
const lumiAccent = Color(0xFF326CB4);
const lumiFigures = [FontFeature.tabularFigures()];
final _money = NumberFormat('#,##0.00', 'en_US');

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

IconData lumiIconForKey(String iconKey) => switch (iconKey) {
  'food' => Icons.restaurant_rounded,
  'coffee' => Icons.local_cafe_rounded,
  'transport' => Icons.directions_bus_rounded,
  'shopping' => Icons.shopping_bag_rounded,
  'entertainment' => Icons.movie_rounded,
  'subscription' => Icons.subscriptions_rounded,
  'housing' => Icons.home_rounded,
  'salary' => Icons.payments_rounded,
  'wechat' => Icons.chat_bubble_rounded,
  'alipay' => Icons.qr_code_rounded,
  'bank' => Icons.account_balance_rounded,
  'cash' => Icons.money_rounded,
  'wallet' => Icons.account_balance_wallet_rounded,
  'savings' => Icons.savings_rounded,
  'transfer' => Icons.swap_horiz_rounded,
  'category' => Icons.category_rounded,
  _ => Icons.receipt_long_rounded,
};
