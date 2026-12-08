import 'package:flutter/foundation.dart';
import 'ledger_storage.dart';
import 'sqlite_ledger_storage.dart';
import 'web_ledger_storage.dart';

LedgerStorage createLedgerStorage() => kIsWeb ? WebLedgerStorage() : SqliteLedgerStorage();
