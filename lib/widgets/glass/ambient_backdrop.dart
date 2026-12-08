import 'package:material_ui/material_ui.dart';

class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key, required this.activeColor, this.midColor,
    this.bottomColor = const Color(0xFFF5EFEB), required this.child});
  const AmbientBackdrop.calendar({super.key, required this.child})
    : activeColor = const Color(0xFF3A4149), midColor = const Color(0xFF9AA3AC),
      bottomColor = const Color(0xFFECEFF2);
  const AmbientBackdrop.wallet({super.key, required this.child})
    : activeColor = const Color(0xFF788EA2), midColor = const Color(0xFFC1D6DF),
      bottomColor = const Color(0xFFF6F4F0);
  final Color activeColor, bottomColor;
  final Color? midColor;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic,
    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter,
      end: Alignment.bottomCenter, stops: const [0, .49, .95],
      colors: [activeColor, midColor ?? Color.lerp(activeColor, bottomColor, .46)!, bottomColor])),
    child: DecoratedBox(decoration: const BoxDecoration(gradient: RadialGradient(
      center: Alignment(.65, -.1), radius: .85, colors: [Color(0x18FFFFFF), Colors.transparent])),
      child: child));
}
