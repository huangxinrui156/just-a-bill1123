import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/data/repositories/ledger_repository.dart';
import 'package:lumi_ledger/data/storage/memory_ledger_storage.dart';
import 'package:lumi_ledger/data/storage/settings_store.dart';
import 'package:lumi_ledger/data/sync/cloud_sync_service.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryLedgerStorage storage;
  late LedgerRepository repo;
  const settings = CloudSyncSettings(
    enabled: true,
    serverUrl: 'https://example.test',
    syncToken: 'sync',
    mcpToken: 'mcp',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = MemoryLedgerStorage();
    repo = LedgerRepository(storage);
    await repo.init();
  });

  test('cash calibration survives demo deletion and a real expense', () async {
    final cash = (await repo.getAccounts()).singleWhere(
      (a) => a.type == AccountType.cash,
    );
    await repo.calibrateAccountBalance(cash.id, 1000);
    final demo = (await storage.getTransactions()).firstWhere(
      (t) => t.accountId == cash.id,
    );
    await repo.deleteTransaction(demo.id);
    await repo.addTransaction(
      LedgerTransaction(
        accountId: cash.id,
        type: TransactionType.expense,
        amount: 20,
        occurredAt: DateTime.now(),
      ),
    );
    await repo.clearDemoData();
    await repo.clearDemoData();
    expect((await storage.getAccount(cash.id))!.balance, 980);
  });

  test('legacy credentials migrate once and survive restart', () async {
    const ai = AiSettings(apiKey: 'old');
    SharedPreferences.setMockInitialValues({
      SettingsStore.ai: jsonEncode(ai.toJson()),
      SettingsStore.cloud: jsonEncode(settings.toJson()),
    });
    final first = LedgerProvider(repo);
    addTearDown(first.dispose);
    await first.init();
    expect(first.aiSettings.apiKey, 'old');
    expect(first.cloudSettings.toJson(), settings.toJson());
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    await first.saveAiSettings(const AiSettings(apiKey: 'new'));
    expect(prefs.getKeys(), isEmpty);
    final next = LedgerProvider(repo);
    addTearDown(next.dispose);
    await next.init();
    expect(next.aiSettings.apiKey, 'new');
    expect(next.cloudSettings.mcpToken, 'mcp');
    expect(
      await const FlutterSecureStorage().read(key: SettingsStore.cloud),
      isNotNull,
    );
  });

  test(
    'in-flight transfer keeps both balances and triggers a follow-up sync',
    () async {
      await repo.clearDemoData();
      await storage.setMeta('sync_bootstrapped', 'true');
      final a = Account(name: 'A', type: AccountType.cash, balance: 100);
      final b = Account(name: 'B', type: AccountType.cash, balance: 50);
      await storage.putAccount(a);
      await storage.putAccount(b);
      final started = Completer<void>();
      final resume = Completer<void>();
      final second = Completer<void>();
      var calls = 0;
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map;
        if (++calls == 1) {
          started.complete();
          await resume.future;
          return http.Response(
            jsonEncode({
              'accounts': [a.toJson(), b.toJson()],
              'serverSeq': 1,
            }),
            200,
          );
        }
        final op = (body['ops'] as List).single as Map;
        second.complete();
        return http.Response(
          jsonEncode({
            'ackedOpIds': [op['opId']],
            'serverSeq': 2,
          }),
          200,
        );
      });
      final provider = LedgerProvider(
        repo,
        syncService: CloudSyncService(storage, client: client),
      );
      addTearDown(provider.dispose);
      await provider.init();
      await provider.saveCloudSyncSettings(settings);
      final sync = provider.syncNow();
      await started.future;
      await provider.addTransaction(
        LedgerTransaction(
          accountId: a.id,
          toAccountId: b.id,
          type: TransactionType.transfer,
          amount: 25,
          occurredAt: DateTime.now(),
        ),
      );
      resume.complete();
      expect((await sync).ok, isTrue);
      expect((await storage.getAccount(a.id))!.balance, 75);
      expect((await storage.getAccount(b.id))!.balance, 75);
      await second.future.timeout(const Duration(seconds: 5));
      expect(calls, 2);
    },
  );

  test('a rejected change does not hide unrelated cloud updates', () async {
    await repo.clearDemoData();
    await storage.setMeta('sync_bootstrapped', 'true');
    await repo.saveAccount(Account(name: 'A', type: AccountType.cash));
    final op = (await storage.pendingSyncOps()).single;
    final remote = Account(name: 'B', type: AccountType.cash, balance: 42);
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'accounts': [remote.toJson()],
          'rejectedOps': [
            {'opId': op.opId, 'error': 'conflict'},
          ],
          'serverSeq': 3,
        }),
        200,
      ),
    );
    final provider = LedgerProvider(
      repo,
      syncService: CloudSyncService(storage, client: client),
    );
    addTearDown(provider.dispose);
    await provider.init();
    await provider.saveCloudSyncSettings(settings);
    expect((await provider.syncNow()).hasConflicts, isTrue);
    expect(provider.accounts.singleWhere((a) => a.id == remote.id).balance, 42);
    expect(provider.syncPhase, CloudSyncPhase.error);
  });

  for (final deleting in [true, false]) {
    test(
      'in-flight ${deleting ? "deletion" : "edit"} protects the original account',
      () async {
        await repo.clearDemoData();
        await storage.setMeta('sync_bootstrapped', 'true');
        final a = Account(name: 'A', type: AccountType.cash, balance: 90);
        final b = Account(name: 'B', type: AccountType.cash, balance: 50);
        final entry = LedgerTransaction(
          accountId: a.id,
          type: TransactionType.expense,
          amount: 10,
          occurredAt: DateTime.now(),
        );
        await storage.putAccount(a);
        await storage.putAccount(b);
        await storage.putTransaction(entry);
        final client = MockClient((_) async {
          if (deleting) {
            await repo.deleteTransaction(entry.id);
          } else {
            await repo.updateTransaction(entry.copyWith(accountId: b.id));
          }
          return http.Response(
            jsonEncode({
              'accounts': [a.toJson(), b.toJson()],
              'transactions': [entry.toJson()],
              'serverSeq': 11,
            }),
            200,
          );
        });
        final sync = CloudSyncService(storage, client: client);
        expect((await sync.sync(settings)).ok, isTrue);
        expect((await storage.getAccount(a.id))!.balance, 100);
        expect((await storage.getAccount(b.id))!.balance, deleting ? 50 : 40);
        expect(await storage.getMeta('sync_last_seq'), isNull);
        expect(await storage.pendingSyncOps(), hasLength(1));
      },
    );
  }

  testWidgets('offline automatic sync backs off and stops when disabled', (
    tester,
  ) async {
    // Create the storage queue inside the widget test’s fake clock zone.
    storage = MemoryLedgerStorage();
    repo = LedgerRepository(storage);
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{}', 503);
    });
    final provider = LedgerProvider(
      repo,
      syncService: CloudSyncService(storage, client: client),
    );
    addTearDown(provider.dispose);
    await provider.init();
    await provider.saveCloudSyncSettings(settings);
    await provider.syncNow();
    await tester.pump(const Duration(seconds: 4));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 2);
    await tester.pump(const Duration(seconds: 9));
    expect(calls, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 3);
    await provider.saveCloudSyncSettings(settings.copyWith(autoSync: false));
    await tester.pump(const Duration(seconds: 30));
    expect(calls, 3);
  });
}
