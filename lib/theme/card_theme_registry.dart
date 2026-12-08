import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'lumi_theme.dart';

enum TicketPatternStyle { subtleDots, diagonalWaves, gridLines, minimalGlow }

class TicketCardTheme {
  const TicketCardTheme({required this.themeKey, required this.label,
    required this.cardGradient, required this.ambientTopColor,
    required this.ambientMidColor, required this.accentColor,
    required this.badgeColor, required this.icon,
    this.patternStyle = TicketPatternStyle.minimalGlow, this.customAssetPath});
  final String themeKey, label;
  final List<Color> cardGradient;
  final Color ambientTopColor, ambientMidColor, accentColor, badgeColor;
  final IconData icon;
  final TicketPatternStyle patternStyle;
  final String? customAssetPath;
}

TicketCardTheme _paper(String key, String label, int top, int mid, int tint,
    TicketPatternStyle pattern) => TicketCardTheme(themeKey: key, label: label,
  cardGradient: [const Color(0xFFFFFDFA), Color(tint)],
  ambientTopColor: Color(top), ambientMidColor: Color(mid),
  accentColor: Color(top), badgeColor: Color(mid), icon: lumiIconForKey(key),
  patternStyle: pattern);

final ticketCardThemes = <String, TicketCardTheme>{
  'food': _paper('food', '饮食', 0xFF744331, 0xFFCF8664, 0xFFFAE2D4, TicketPatternStyle.subtleDots),
  'coffee': _paper('coffee', '咖啡', 0xFF694A38, 0xFFBA9168, 0xFFF2DFC4, TicketPatternStyle.diagonalWaves),
  'transport': _paper('transport', '交通', 0xFF385851, 0xFF82A79B, 0xFFDCEBE4, TicketPatternStyle.gridLines),
  'shopping': _paper('shopping', '购物', 0xFF774754, 0xFFCD919C, 0xFFF5DFE5, TicketPatternStyle.minimalGlow),
  'entertainment': _paper('entertainment', '娱乐', 0xFF514463, 0xFF9987B0, 0xFFE9E0F3, TicketPatternStyle.subtleDots),
  'subscription': _paper('subscription', '订阅', 0xFF544D75, 0xFF9698C0, 0xFFE5E7F7, TicketPatternStyle.diagonalWaves),
  'housing': _paper('housing', '居家', 0xFF515941, 0xFFA1AD83, 0xFFE7EDD8, TicketPatternStyle.gridLines),
  'salary': _paper('salary', '工资', 0xFF395A67, 0xFF85AAB9, 0xFFDCEBF0, TicketPatternStyle.minimalGlow),
  'transfer': _paper('transfer', '转账', 0xFF425777, 0xFF8DA4C6, 0xFFDEE8F5, TicketPatternStyle.subtleDots),
  'other': _paper('other', '其他', 0xFF774934, 0xFFD68C6E, 0xFFF4E5DC, TicketPatternStyle.diagonalWaves),
};

TicketCardTheme ticketThemeFor(String? key) =>
    ticketCardThemes[key] ?? ticketCardThemes['other']!;

class TicketPatternPainter extends CustomPainter {
  const TicketPatternPainter(this.theme);
  final TicketCardTheme theme;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = theme.accentColor.withValues(alpha: .055);
    switch (theme.patternStyle) {
      case TicketPatternStyle.subtleDots:
        for (double x = 5; x < size.width; x += 9) {
          for (double y = 5; y < size.height; y += 9) {
            canvas.drawCircle(Offset(x, y), .7, paint);
          }
        }
      case TicketPatternStyle.diagonalWaves:
        for (double x = -size.height; x < size.width; x += 15) {
          canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), paint);
        }
      case TicketPatternStyle.gridLines:
        for (double x = 0; x < size.width; x += 18) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
        }
        for (double y = 0; y < size.height; y += 18) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        }
      case TicketPatternStyle.minimalGlow:
        canvas.drawCircle(size.topRight(Offset.zero),
          math.min(size.width, size.height) * .48, paint);
    }
  }
  @override
  bool shouldRepaint(TicketPatternPainter oldDelegate) => oldDelegate.theme != theme;
}
