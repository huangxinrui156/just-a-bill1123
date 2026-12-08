import 'package:material_ui/material_ui.dart';

import '../features/ai_chat/ai_chat_overlay.dart';
import '../features/calendar/calendar_page.dart';
import '../features/overview/overview_page.dart';
import '../features/wallet/wallet_page.dart';
import '../theme/lumi_theme.dart';
import '../widgets/glass/lumi_glass.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;
  Color _overviewAccent = lumiOverviewAccent;

  void _openAi() => showAiChatOverlay(context);

  Color get _activeNavAccent => switch (_tabIndex) {
    0 => _overviewAccent,
    1 => lumiCalendarAccent,
    _ => lumiWalletAccent,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BackdropGroup(
        child: Stack(
          fit: StackFit.expand,
          children: [
            IndexedStack(
              index: _tabIndex,
              children: [
                OverviewPage(
                  onAiPressed: _openAi,
                  onAccentChanged: (color) {
                    if (mounted && _overviewAccent != color) {
                      setState(() => _overviewAccent = color);
                    }
                  },
                ),
                CalendarPage(onAiPressed: _openAi),
                WalletPage(onAiPressed: _openAi),
              ],
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                top: false,
                child: LumiGlassBottomNav(
                  currentIndex: _tabIndex,
                  accentColor: _activeNavAccent,
                  onTap: (index) => setState(() => _tabIndex = index),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
