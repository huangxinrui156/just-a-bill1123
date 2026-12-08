import 'package:material_ui/material_ui.dart';
import '../../theme/card_theme_registry.dart';

class NotchedTicketClipper extends CustomClipper<Path> {
  const NotchedTicketClipper({this.dividerFraction = .58, this.verticalDivider = false,
    this.radius = 20, this.notch = 7});
  final double dividerFraction, radius, notch;
  final bool verticalDivider;
  @override
  Path getClip(Size size) {
    final body = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final along = verticalDivider ? size.width * dividerFraction : size.height * dividerFraction;
    final holes = Path()
      ..addOval(Rect.fromCircle(center: verticalDivider ? Offset(along, 0) : Offset(0, along), radius: notch))
      ..addOval(Rect.fromCircle(center: verticalDivider ? Offset(along, size.height) : Offset(size.width, along), radius: notch));
    return Path.combine(PathOperation.difference, body, holes);
  }
  @override
  bool shouldReclip(NotchedTicketClipper oldClipper) =>
    oldClipper.dividerFraction != dividerFraction || oldClipper.verticalDivider != verticalDivider ||
    oldClipper.radius != radius || oldClipper.notch != notch;
}

class DashedDivider extends CustomPainter {
  const DashedDivider({this.vertical = false, this.color = const Color(0x487C716A)});
  final bool vertical;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..strokeWidth = 1.2;
    for (double n = 0; n < (vertical ? size.height : size.width); n += 8) {
      canvas.drawLine(vertical ? Offset(0, n) : Offset(n, 0),
        vertical ? Offset(0, n + 3) : Offset(n + 3, 0), paint);
    }
  }
  @override
  bool shouldRepaint(DashedDivider oldDelegate) => oldDelegate.vertical != vertical || oldDelegate.color != color;
}

class DiagonalStripePainter extends CustomPainter {
  const DiagonalStripePainter({this.color = const Color(0x507A7884)});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()..color = color..strokeWidth = .9;
    for (double x = -size.height; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(DiagonalStripePainter oldDelegate) => oldDelegate.color != color;
}

class NotchedTicketCard extends StatelessWidget {
  const NotchedTicketCard({super.key, required this.theme, required this.top,
    required this.bottom, this.horizontal = false, this.dividerFraction, this.onTap});
  final TicketCardTheme theme;
  final Widget top, bottom;
  final bool horizontal;
  final double? dividerFraction;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final fraction = dividerFraction ?? (horizontal ? .68 : .58);
    return PhysicalShape(color: theme.cardGradient.first, elevation: 4,
      shadowColor: const Color(0x70746156), clipBehavior: Clip.antiAlias,
      clipper: NotchedTicketClipper(dividerFraction: fraction, verticalDivider: horizontal,
        radius: horizontal ? 14 : 22),
      child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight, colors: theme.cardGradient)),
        child: CustomPaint(painter: TicketPatternPainter(theme), child: Material(
          type: MaterialType.transparency, child: InkWell(onTap: onTap, child: LayoutBuilder(
            builder: (context, bounds) {
              final split = (horizontal ? bounds.maxWidth : bounds.maxHeight) * fraction;
              return Stack(fit: StackFit.expand, children: [
                if (horizontal) ...[
                  Positioned(left: 0, top: 0, bottom: 0, width: split, child: top),
                  Positioned(left: split, right: 0, top: 0, bottom: 0, child: bottom),
                  Positioned(left: split, top: 8, bottom: 8, width: 1,
                    child: const CustomPaint(painter: DashedDivider(vertical: true))),
                ] else ...[
                  Positioned(left: 0, right: 0, top: 0, height: split, child: top),
                  Positioned(left: 0, right: 0, top: split, bottom: 0, child: bottom),
                  Positioned(left: 12, right: 12, top: split, height: 1,
                    child: const CustomPaint(painter: DashedDivider())),
                ],
              ]);
            }))))));
  }
}
