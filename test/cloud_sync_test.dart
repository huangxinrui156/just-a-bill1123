import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/data/repositories/ledger_repository.dart';
import 'package:lumi_ledger/data/storage/memory_ledger_storage.dart';
import 'package:lumi_ledger/data/sync/cloud_sync_service.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('CloudSyncSettings normalizes URL and formats both MCP endpoints', () {
    const settings = CloudSyncSettings(
      enabled: true,
      serverUrl: 'https://lumi-ledger-cloud.demo.workers.dev///',
      syncToken: 'sync-123',
      mcpToken: 'mcp-abc',
      autoSync: true,
    );

    expect(settings.normalizedServerUrl, 'https://lumi-ledger-cloud.demo.workers.dev');
    expect(settings.buildMcpStandardUrl(), 'https://lumi-ledger-cloud.demo.workers.dev/mcp');
    expect(
      settings.buildMcpDirectUrl(),
      'https://lumi-ledger-cloud.demo.workers.dev/mcp/mcp-abc',
    );
    final decoded = jsonDecode(settings.buildMcpJsonConfig()) as Map<String, dynamic>;
    final server = (decoded['mcpServers'] as Map<String, dynamic>)['lumi-ledger']
        as Map<String, dynamic>;
    expect(server['url'], 'https://lumi-ledger-cloud.demo.workers.dev/mcp');
    expect(
      (server['headers'] as Map<String, dynamic>)['Authorization'],
      'Bearer mcp-abc',
    );
  });

  test('DemoSeeder does not enqueue sync_ops, while real writes to a seed account promote it first', () async {
    final storage = MemoryLedgerStorage();
    final repo = LedgerRepository(storage);
    await repo.init();
    await storage.setMeta('sync_bootstrapped', 'true');

    // Seeder runs in init(), must leave sync_ops completely empty.
    expect(await storage.pendingSyncOps(), isEmpty);

    final seedAcc = (await repo.getAccounts()).firstWhere((a) => a.isSeed);
    final tx = LedgerTransaction(
      type: TransactionType.expense,
      amount: 35,
      accountId: seedAcc.id,
      categoryId: 'category-1',
      occurredAt: DateTime(2026, 12, 8, 12),
      merchant: '拉面馆',
      source: 'manual',
    );
    await repo.addTransaction(tx);

    final ops = await storage.pendingSyncOps();
    expect(ops.map((e) => e.opType).toList(), ['upsert_account', 'add_transaction']);
    final cloudAccPayload = ops.first.payload['account'] as Map<String, dynamic>;
    expect(cloudAccPayload['isSeed'], isFalse);
    expect(cloudAccPayload['balance'], 0.0);
    // Local seed flag stays true until user runs clearDemoData so DemoSeeder can strip demo opening cleanly.
    final localAcc = (await repo.getAccounts()).firstWhere((a) => a.id == seedAcc.id);
    expect(localAcc.isSeed, isTrue);
  });

  test('Concurrent offline write + cloud MCP write sync cleanly without overwriting balance and purge seed data', () async {
    final storage = MemoryLedgerStorage();
    final repo = LedgerRepository(storage);
    await repo.init();
    await storage.setMeta('sync_bootstrapped', 'true');

    // User creates a real account offline (1000) and records -30 offline.
    final realAcc = Account(
      id: 'acc-real',
      name: '微信零钱',
      type: AccountType.wechat,
      balance: 1000,
      isSeed: false,
    );
    await repo.saveAccount(realAcc);
    await repo.addTransaction(
      LedgerTransaction(
        id: 'tx-offline',
        type: TransactionType.expense,
        amount: 30,
        accountId: 'acc-real',
        categoryId: 'category-1',
        occurredAt: DateTime(2026, 12, 8, 12),
        merchant: '线下餐饮',
        source: 'manual',
      ),
    );
    expect((await repo.getAccounts()).where((a) => a.isSeed), isNotEmpty);

    late Map<String, dynamic> capturedRequest;
    final mockClient = MockClient((req) async {
      capturedRequest = jsonDecode(req.body) as Map<String, dynamic>;
      final ops = capturedRequest['ops'] as List<dynamic>;
      final acked = ops.map((o) => (o as Map<String, dynamic>)['opId'] as String).toList();
      final now = DateTime(2026, 12, 8, 13).toIso8601String();
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'ok': true,
          'ackedOpIds': acked,
          'rejectedOps': [],
          'serverSeq': 5,
          'serverTime': now,
          'hasRealData': true,
          // Cloud authoritative balance reflects BOTH -30 (phone) and -25 (MCP) => 945!
          'accounts': [
            {
              ...realAcc.toJson(),
              'balance': 945.0,
              'updatedAt': now,
              'syncStatus': 'synced',
            },
          ],
          'categories': [],
          'transactions': [
            {
              'id': 'tx-mcp-1',
              'type': 'expense',
              'amount': 25.0,
              'currency': 'CNY',
              'originalAmount': null,
              'originalCurrency': null,
              'categoryId': 'category-5',
              'accountId': 'acc-real',
              'toAccountId': null,
              'occurredAt': now,
              'merchant': '瑞幸咖啡',
              'note': '外部MCP记账',
              'source': 'mcp',
              'createdAt': now,
              'updatedAt': now,
              'deletedAt': null,
              'syncStatus': 'synced',
            },
          ],
          'savingsGoals': [],
        })),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final syncService = CloudSyncService(storage, client: mockClient);
    final provider = LedgerProvider(repo, syncService: syncService);
    await provider.init();
    await provider.saveCloudSyncSettings(
      const CloudSyncSettings(
        enabled: true,
        serverUrl: 'https://lumi.example.workers.dev',
        syncToken: 'sync-secret',
        autoSync: false,
      ),
    );

    final out = await provider.syncNow();
    expect(out.ok, isTrue);
    expect(provider.pendingSyncOpCount, 0);
    expect(provider.syncPhase, CloudSyncPhase.success);

    // Seed records were automatically cleared once cloud reported real data.
    expect(provider.accounts.where((a) => a.isSeed), isEmpty);
    expect(provider.transactions.where((t) => t.source == 'seed'), isEmpty);

    // Both local (-30) and remote MCP (-25) transactions exist and balance is 945.
    expect(provider.accounts.single.balance, 945.0);
    expect(provider.transactions.map((t) => t.id).toSet(), {'tx-offline', 'tx-mcp-1'});
  });

  test('Initial bootstrap sync avoids replaying covered ops and clears them after ack', () async {
    final storage = MemoryLedgerStorage();
    final repo = LedgerRepository(storage);
    await repo.init();

    await repo.saveAccount(Account(id: 'acc-b1', name: '招商卡', type: AccountType.bankCard, balance: 500));
    await repo.addTransaction(
      LedgerTransaction(
        id: 'tx-b1',
        type: TransactionType.expense,
        amount: 50,
        accountId: 'acc-b1',
        categoryId: 'category-1',
        occurredAt: DateTime(2026, 12, 8, 12),
        merchant: '午餐',
        source: 'manual',
      ),
    );
    expect((await storage.pendingSyncOps()).length, 2);

    late Map<String, dynamic> sentBody;
    final mockClient = MockClient((req) async {
      sentBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'ok': true,
          'bootstrapApplied': true,
          'ackedOpIds': [],
          'rejectedOps': [],
          'serverSeq': 2,
          'serverTime': DateTime(2026, 12, 8, 12).toIso8601String(),
          'hasRealData': true,
          'accounts': [],
          'categories': [],
          'transactions': [],
          'savingsGoals': [],
        })),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final provider = LedgerProvider(
      repo,
      syncService: CloudSyncService(storage, client: mockClient),
    );
    await provider.init();
    await provider.saveCloudSyncSettings(
      const CloudSyncSettings(
        enabled: true,
        serverUrl: 'https://lumi.example.workers.dev',
        syncToken: 'sync-secret',
        autoSync: false,
      ),
    );

    final out = await provider.syncNow();
    expect(out.ok, isTrue);
    expect(sentBody['bootstrap'], isNotNull);
    expect(sentBody['ops'], isEmpty);
    expect(await storage.pendingSyncOps(), isEmpty);
    expect(provider.pendingSyncOpCount, 0);
  });

  test('Offline sync preserves queue and recovers once network returns', () async {
    final storage = MemoryLedgerStorage();
    final repo = LedgerRepository(storage);
    await repo.init();
    await storage.setMeta('sync_bootstrapped', 'true');
    await repo.saveAccount(Account(id: 'acc-1', name: '零钱', type: AccountType.cash, balance: 200));

    var failNetwork = true;
    final mockClient = MockClient((req) async {
      if (failNetwork) {
        throw const SocketException('Network unreachable');
      }
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final acked = (body['ops'] as List<dynamic>)
          .map((o) => (o as Map<String, dynamic>)['opId'] as String)
          .toList();
      return http.Response(
        jsonEncode({
          'ok': true,
          'ackedOpIds': acked,
          'rejectedOps': [],
          'serverSeq': 1,
          'serverTime': DateTime.now().toIso8601String(),
          'hasRealData': true,
          'accounts': [],
          'categories': [],
          'transactions': [],
          'savingsGoals': [],
        }),
        200,
      );
    });

    final provider = LedgerProvider(
      repo,
      syncService: CloudSyncService(storage, client: mockClient),
    );
    await provider.init();
    await provider.saveCloudSyncSettings(
      const CloudSyncSettings(
        enabled: true,
        serverUrl: 'https://lumi.example.workers.dev',
        syncToken: 'sync-secret',
        autoSync: false,
      ),
    );

    final offlineOut = await provider.syncNow();
    expect(offlineOut.ok, isFalse);
    expect(offlineOut.offline, isTrue);
    expect(provider.syncPhase, CloudSyncPhase.offline);
    expect(provider.pendingSyncOpCount, greaterThan(0));

    failNetwork = false;
    final recoveredOut = await provider.syncNow();
    expect(recoveredOut.ok, isTrue);
    expect(provider.syncPhase, CloudSyncPhase.success);
    expect(provider.pendingSyncOpCount, 0);
  });

  test('P1-3 & P2-6 regression: initial bootstrap keeps seed wallet used by real tx (stripped of demo balance) and emits TZ offsets', () async {
    final storage = MemoryLedgerStorage();
    final repo = LedgerRepository(storage);
    await repo.init();

    // User writes a real expense directly to a seed wallet before enabling sync for the first time.
    final seedAcc = (await repo.getAccounts()).firstWhere((a) => a.isSeed);
    final tx = LedgerTransaction(
      id: 'tx-on-seed',
      type: TransactionType.expense,
      amount: 35,
      accountId: seedAcc.id,
      categoryId: 'category-1',
      occurredAt: DateTime(2026, 12, 8, 20, 15),
      merchant: '夜宵面馆',
      source: 'manual',
    );
    await repo.addTransaction(tx);

    // P2-6 check: serialized timestamp always contains an explicit timezone offset (Z or ±HH:MM).
    final occurredJson = tx.toJson()['occurredAt'] as String;
    expect(RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(occurredJson), isTrue);

    late Map<String, dynamic> sentBody;
    final mockClient = MockClient((req) async {
      sentBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'ok': true,
          'bootstrapApplied': true,
          'ackedOpIds': [],
          'rejectedOps': [],
          'serverSeq': 3,
          'serverTime': DateTime(2026, 12, 8, 20, 20).toIso8601String(),
          'hasRealData': true,
          'accounts': [],
          'categories': [],
          'transactions': [],
          'savingsGoals': [],
        })),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final provider = LedgerProvider(
      repo,
      syncService: CloudSyncService(storage, client: mockClient),
    );
    await provider.init();
    await provider.saveCloudSyncSettings(
      const CloudSyncSettings(
        enabled: true,
        serverUrl: 'https://lumi.example.workers.dev',
        syncToken: 'sync-secret',
        autoSync: false,
      ),
    );

    final out = await provider.syncNow();
    expect(out.ok, isTrue);

    // P1-3 check: bootstrap MUST contain the seed wallet stripped of demo funds (-35.0, isSeed=false)!
    final bootstrap = sentBody['bootstrap'] as Map<String, dynamic>;
    final uploadedAccounts = (bootstrap['accounts'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(uploadedAccounts, hasLength(1));
    expect(uploadedAccounts.single['id'], seedAcc.id);
    expect(uploadedAccounts.single['isSeed'], isFalse);
    expect(uploadedAccounts.single['balance'], -35.0);

    // After sync clears demo data, the real transaction's wallet survives locally with exact balance -35.0.
    expect(provider.accounts.map((a) => a.id).toList(), [seedAcc.id]);
    expect(provider.accounts.single.balance, -35.0);
    expect(provider.transactions.map((t) => t.id).toList(), ['tx-on-seed']);
  });

  test('P1-5 regression: HTTP 503 preserves pending ops for retry, while rejectedOps moves item to conflicts with retry support', () async {
    final storage = MemoryLedgerStorage();
    final repo = LedgerRepository(storage);
    await repo.init();
    await storage.setMeta('sync_bootstrapped', 'true');
    await repo.saveAccount(Account(id: 'acc-c1', name: '钱包', type: AccountType.cash, balance: 300));

    var mode = '503';
    final mockClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final ops = body['ops'] as List<dynamic>;
      if (mode == '503') {
        return http.Response.bytes(
          utf8.encode(jsonEncode({'ok': false, 'retryable': true, 'error': 'DB busy'})),
          503,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (mode == 'reject') {
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'ok': true,
            'ackedOpIds': [],
            'rejectedOps': [
              {
                'opId': (ops.first as Map<String, dynamic>)['opId'],
                'code': 'ACCOUNT_NOT_FOUND',
                'error': '目标账户未就绪',
                'retryable': false,
              },
            ],
            'serverSeq': 1,
            'serverTime': DateTime.now().toIso8601String(),
            'hasRealData': true,
            'accounts': [],
            'categories': [],
            'transactions': [],
            'savingsGoals': [],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'ok': true,
          'ackedOpIds': ops.map((o) => (o as Map<String, dynamic>)['opId'] as String).toList(),
          'rejectedOps': [],
          'serverSeq': 2,
          'serverTime': DateTime.now().toIso8601String(),
          'hasRealData': true,
          'accounts': [],
          'categories': [],
          'transactions': [],
          'savingsGoals': [],
        })),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final provider = LedgerProvider(
      repo,
      syncService: CloudSyncService(storage, client: mockClient),
    );
    await provider.init();
    await provider.saveCloudSyncSettings(
      const CloudSyncSettings(
        enabled: true,
        serverUrl: 'https://lumi.example.workers.dev',
        syncToken: 'sync-secret',
        autoSync: false,
      ),
    );

    // 1. 503 transient failure -> preserves pending op & sets offline phase
    final out503 = await provider.syncNow();
    expect(out503.ok, isFalse);
    expect(out503.offline, isTrue);
    expect(provider.syncPhase, CloudSyncPhase.offline);
    expect(provider.pendingSyncOpCount, 1);
    expect(provider.syncConflicts, isEmpty);

    // 2. Deterministic rejection -> moves op to syncConflicts (not silently dropped!) and sets error phase
    mode = 'reject';
    final outReject = await provider.syncNow();
    expect(outReject.ok, isFalse);
    expect(outReject.hasConflicts, isTrue);
    expect(provider.syncPhase, CloudSyncPhase.error);
    expect(provider.pendingSyncOpCount, 0);
    expect(provider.syncConflicts, hasLength(1));
    expect(provider.syncConflicts.single.error, '目标账户未就绪');

    // 3. User taps Retry in Settings -> re-enqueues and succeeds once cloud accepts
    mode = 'ok';
    await provider.retrySyncConflict(provider.syncConflicts.single.opId);
    expect(provider.syncPhase, CloudSyncPhase.success);
    expect(provider.syncConflicts, isEmpty);
    expect(provider.pendingSyncOpCount, 0);
  });
}
