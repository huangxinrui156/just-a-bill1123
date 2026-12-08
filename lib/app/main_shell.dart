import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../features/ai_chat/ai_chat_overlay.dart';
import '../features/calendar/calendar_page.dart';
import '../features/overview/overview_page.dart';
import '../features/wallet/wallet_page.dart';
import '../state/ledger_provider.dart';
import '../theme/lumi_theme.dart';
import '../widgets/glass/lumi_glass.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _tabIndex = 0;
  Color _overviewAccent = lumiOverviewAccent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _triggerAutoSync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _triggerAutoSync();
    }
  }

  void _triggerAutoSync() {
    if (!mounted) return;
    final ledger = context.read<LedgerProvider>();
    if (ledger.cloudSettings.isReady && ledger.cloudSettings.autoSync) {
      ledger.syncNow(silent: true);
    }
  }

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
