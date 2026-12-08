import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const LumiLedgerPlaceholderApp());
}

class LumiLedgerPlaceholderApp extends StatelessWidget {
  const LumiLedgerPlaceholderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: '琉璃账本',
      home: Scaffold(body: Center(child: Text('琉璃账本'))),
    );
  }
}
