import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:material_ui/material_ui.dart';
import '../../theme/lumi_theme.dart';

class LumiGlassSurface extends StatelessWidget {
  const LumiGlassSurface({super.key, required this.child, this.radius = 24,
    this.tint = const Color(0x36FFFFFF), this.disableShaders = false,
    this.padding = EdgeInsets.zero});
  final Widget child;
  final double radius;
  final Color tint;
  final bool disableShaders;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final shape = LiquidRoundedSuperellipse(borderRadius: radius);
    const settings = LiquidGlassSettings(frost: 10, highlight: .65, contourStrength: .43);
    final fake = kIsWeb || disableShaders || defaultTargetPlatform != TargetPlatform.android ||
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    return LiquidGlassLayer(fake: fake, useBackdropGroup: true,
      settings: settings, child: LiquidGlass(shape: shape, child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0x60FFFFFF)),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color.alphaBlend(const Color(0x22FFFFFF), tint), tint])),
        child: Padding(padding: padding, child: child))));
  }
}

class LumiGlassIconButton extends StatelessWidget {
  const LumiGlassIconButton({super.key, required this.icon, required this.label,
    required this.onPressed, this.color = Colors.white});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color color;
  @override
  Widget build(BuildContext context) => LumiGlassSurface(radius: 24,
    child: IconButton(tooltip: label, onPressed: onPressed,
      icon: Icon(icon, color: color, size: 21)));
}

class LumiGlassPill extends StatelessWidget {
  const LumiGlassPill({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => LumiGlassSurface(radius: 32,
    child: Semantics(button: onTap != null, child: InkWell(
      borderRadius: BorderRadius.circular(32), onTap: onTap,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        child: child))));
}

class LumiGlassBottomNav extends StatelessWidget {
  const LumiGlassBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.accentColor = lumiOverviewAccent,
  });
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Color accentColor;
  static const labels = ['概览', '日历', '钱包'];
  static const icons = [Icons.view_agenda_rounded, Icons.calendar_month_rounded, Icons.credit_card_rounded];
  @override
  Widget build(BuildContext context) {
    final lensEnd = Color.lerp(Colors.white, accentColor, .28)!;
    return SafeArea(top: false, minimum: const EdgeInsets.only(bottom: 10),
      child: Align(alignment: Alignment.bottomCenter, heightFactor: 1,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 294),
          child: LumiGlassSurface(radius: 36, tint: const Color(0x99FFFFFF),
            padding: const EdgeInsets.all(4), child: SizedBox(height: 52,
              child: LayoutBuilder(builder: (context, bounds) => Stack(children: [
                AnimatedPositioned(duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack,
                  left: bounds.maxWidth / 3 * currentIndex, width: bounds.maxWidth / 3,
                  top: 0, bottom: 0, child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: LinearGradient(colors: [const Color(0xC8FFFFFF), lensEnd.withValues(alpha: .65)]),
                      border: Border.all(color: Colors.white60)),
                  )),
                Row(children: List.generate(3, (i) => Expanded(child: Semantics(
                  selected: currentIndex == i, button: true,
                  child: InkWell(borderRadius: BorderRadius.circular(28), onTap: () => onTap(i),
                    child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icons[i], size: 21, color: currentIndex == i ? accentColor : lumiInk),
                      Text(labels[i], style: TextStyle(fontSize: 11,
                        fontWeight: currentIndex == i ? FontWeight.w600 : FontWeight.w400,
                        color: currentIndex == i ? accentColor : lumiInk)),
                    ]))))))),
              ])))))));
  }
}
