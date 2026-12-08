import 'package:lumi_ledger/app/main_shell.dart';
import 'package:lumi_ledger/data/repositories/ledger_repository.dart';
import 'package:lumi_ledger/data/storage/storage_factory.dart';
import 'package:lumi_ledger/state/ai_chat_provider.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:lumi_ledger/theme/lumi_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ledger = LedgerProvider(LedgerRepository(createLedgerStorage()));
  await ledger.init();
  final aiChat = AiChatProvider(ledger);
  runApp(LumiLedgerApp(ledgerProvider: ledger, aiChatProvider: aiChat));
}

class LumiLedgerApp extends StatelessWidget {
  const LumiLedgerApp({
    super.key,
    required this.ledgerProvider,
    required this.aiChatProvider,
  });

  final LedgerProvider ledgerProvider;
  final AiChatProvider aiChatProvider;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: ledgerProvider),
        ChangeNotifierProvider.value(value: aiChatProvider),
      ],
      child: MaterialApp(
        title: '琉璃账本',
        debugShowCheckedModeBanner: false,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: lumiAccent,
            brightness: Brightness.light,
          ),
        ),
        home: const MainShell(),
      ),
    );
  }
}
