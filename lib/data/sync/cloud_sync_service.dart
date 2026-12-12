import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../demo_seeder.dart';
import '../models/models.dart';
import '../storage/ledger_storage.dart';

class CloudSyncOutcome {
  final bool ok;
  final bool offline;
  final bool hasConflicts;
  final int conflictCount;
  final int serverSeq;
  final DateTime syncedAt;
  final int pendingCount;
  final String? message;

  const CloudSyncOutcome({
    required this.ok,
    this.offline = false,
    this.hasConflicts = false,
    this.conflictCount = 0,
    required this.serverSeq,
    required this.syncedAt,
    required this.pendingCount,
    this.message,
  });
}

class CloudSyncService {
  CloudSyncService(this.storage, {http.Client? client, DateTime Function()? clock})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _clock = clock ?? DateTime.now;

  final LedgerStorage storage;
  final http.Client _client;
  final bool _ownsClient;
  final DateTime Function() _clock;
  static const _uuid = Uuid();
  static const _timeout = Duration(seconds: 12);

  static const _metaDeviceId = 'sync_device_id';
  static const _metaLastSeq = 'sync_last_seq';
  static const _metaLastAt = 'sync_last_at';
  static const _metaBootstrapped = 'sync_bootstrapped';
  static const _metaConflicts = 'sync_conflicts';

  void dispose() {
    if (_ownsClient) _client.close();
  }

  Future<String> _getOrCreateDeviceId() async {
    final existing = await storage.getMeta(_metaDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final id = _uuid.v4();
    await storage.setMeta(_metaDeviceId, id);
    return id;
  }

  Future<int> pendingOpCount() async => (await storage.pendingSyncOps()).length;

  Future<DateTime?> lastSyncedAt() async {
    final raw = await storage.getMeta(_metaLastAt);
    return raw == null || raw.isEmpty ? null : DateTime.tryParse(raw);
  }

  Future<List<SyncConflictItem>> loadConflicts() async {
    final raw = await storage.getMeta(_metaConflicts);
    if (raw == null || raw.isEmpty) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => SyncConflictItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> retryConflict(String opId) async {
    await storage.runInTransaction((tx) async {
      final raw = await tx.getMeta(_metaConflicts);
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => SyncConflictItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final idx = list.indexWhere((c) => c.opId == opId);
      if (idx == -1) return;
      final target = list.removeAt(idx);
      await tx.enqueueSyncOp(
        SyncOp(
          opId: _uuid.v4(),
          opType: target.opType,
          payload: target.payload,
          createdAt: _clock(),
        ),
      );
      await tx.setMeta(
        _metaConflicts,
        jsonEncode(list.map((c) => c.toJson()).toList()),
      );
    });
  }

  Future<void> dismissConflict(String opId) async {
    await storage.runInTransaction((tx) async {
      final raw = await tx.getMeta(_metaConflicts);
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => SyncConflictItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((c) => c.opId != opId)
          .toList();
      await tx.setMeta(
        _metaConflicts,
        jsonEncode(list.map((c) => c.toJson()).toList()),
      );
    });
  }

  Future<CloudConnectionResult> testConnection(CloudSyncSettings settings) async {
    final baseUrl = settings.normalizedServerUrl;
    final token = settings.syncToken.trim();
    if (baseUrl.isEmpty || token.isEmpty) {
      return const CloudConnectionResult(ok: false, message: '请先填写服务端地址和同步密钥');
    }

    try {
      final res = await _client
          .get(
            Uri.parse('$baseUrl/api/sync/status'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(_timeout);

      if (res.statusCode == 401) {
        return const CloudConnectionResult(ok: false, message: '同步密钥不正确（HTTP 401）');
      }
      if (res.statusCode != 200) {
        return CloudConnectionResult(
          ok: false,
          message: '云端返回异常状态（HTTP ${res.statusCode}）',
        );
      }

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final seq = (body['serverSeq'] as num?)?.toInt() ?? 0;
      final counts = body['counts'] as Map<String, dynamic>? ?? const {};
      final txCount = (counts['transactions'] as num?)?.toInt() ?? 0;
      final accCount = (counts['accounts'] as num?)?.toInt() ?? 0;
      return CloudConnectionResult(
        ok: true,
        serverSeq: seq,
        message: '连接成功（云端 $accCount 个账户 · $txCount 笔账单）',
      );
    } on TimeoutException {
      return const CloudConnectionResult(
        ok: false,
        message: '连接超时，请检查网址或手机网络/代理',
      );
    } on SocketException {
      return const CloudConnectionResult(
        ok: false,
        message: '无法连接云端，请检查网址或代理连接',
      );
    } on http.ClientException catch (e) {
      return CloudConnectionResult(ok: false, message: '网络请求失败：${e.message}');
    } catch (e) {
      return CloudConnectionResult(ok: false, message: '连接测试失败：$e');
    }
  }

  static void _accumulateSeedEffect(Map<String, double> effects, LedgerTransaction t) {
    effects[t.accountId] = addMoney(
      effects[t.accountId] ?? 0,
      t.type == TransactionType.income ? t.amount : -t.amount,
    );
    if (t.type == TransactionType.transfer && t.toAccountId != null) {
      effects[t.toAccountId!] = addMoney(effects[t.toAccountId!] ?? 0, t.amount);
    }
  }

  Future<(int, List<SyncOp>, Map<String, dynamic>?)> _snapshot(
    LedgerStorageExecutor tx,
  ) async {
    final meta = await tx.metadata();
    final sinceSeq = int.tryParse(meta[_metaLastSeq] ?? '0') ?? 0;
    final bootstrapped = meta[_metaBootstrapped] == 'true';
    final ops = await tx.pendingSyncOps();

    Map<String, dynamic>? bootstrap;
    if (!bootstrapped) {
      final allAccounts = await tx.getAccounts(includeDeleted: true);
      final allCategories = await tx.getCategories(includeDeleted: true);
      final allTransactions = await tx.getTransactions(includeDeleted: true);
      final allGoals = await tx.getGoals(includeDeleted: true);

      final realTransactions = allTransactions.where((t) => t.source != 'seed').toList();
      final realGoals = allGoals
          .where((g) => !g.isSeed || meta['cloud_synced_seed_goal_${g.id}'] == 'true')
          .toList();

      // Identify seed wallets referenced by any real transaction or goal so we never upload orphan flows.
      final keepAccountIds = <String>{
        for (final t in realTransactions) ...[t.accountId, ?t.toAccountId],
        for (final g in realGoals) ?g.linkedAccountId,
      };
      final openingRaw = meta['demo_openings'];
      final opening = openingRaw == null
          ? const <String, dynamic>{}
          : jsonDecode(openingRaw) as Map<String, dynamic>;
      final seedEffects = <String, double>{};
      for (final t in allTransactions.where((t) => t.source == 'seed' && t.deletedAt == null)) {
        _accumulateSeedEffect(seedEffects, t);
      }

      final accountsJson = <Map<String, dynamic>>[];
      for (final a in allAccounts) {
        if (!a.isSeed || keepAccountIds.contains(a.id)) {
          final adjustment = DemoSeeder.adjustmentFor(meta, a, opening, seedEffects);
          final realBalance = addMoney(a.balance, -adjustment);
          accountsJson.add(
            a.copyWith(isSeed: false, balance: realBalance, syncStatus: 'local').toJson(),
          );
        }
      }

      final categoriesJson = allCategories
          .where((c) => !c.isSystem || c.deletedAt != null || c.syncStatus == 'local')
          .map((c) => c.toJson())
          .toList();
      final transactionsJson = realTransactions.map((t) => t.toJson()).toList();
      final goalsJson = realGoals
          .map(
            (g) => (g.isSeed
                    ? g.copyWith(isSeed: false, syncStatus: 'local')
                    : g)
                .toJson(),
          )
          .toList();

      if (accountsJson.isNotEmpty ||
          categoriesJson.isNotEmpty ||
          transactionsJson.isNotEmpty ||
          goalsJson.isNotEmpty) {
        bootstrap = {
          'accounts': accountsJson,
          'categories': categoriesJson,
          'transactions': transactionsJson,
          'savingsGoals': goalsJson,
        };
      }
    }
    return (sinceSeq, ops, bootstrap);
  }

  Future<CloudSyncOutcome> sync(CloudSyncSettings settings) async {
    final baseUrl = settings.normalizedServerUrl;
    final token = settings.syncToken.trim();
    if (!settings.enabled || baseUrl.isEmpty || token.isEmpty) {
      return CloudSyncOutcome(
        ok: false,
        serverSeq: 0,
        syncedAt: _clock(),
        pendingCount: await pendingOpCount(),
        message: '云端同步未开启或配置不完整',
      );
    }

    final deviceId = await _getOrCreateDeviceId();
    // Capture the queue and bootstrap records in the same database snapshot.
    final (sinceSeq, ops, bootstrap) = await storage.runInTransaction(_snapshot);
    final opsToSend = bootstrap == null ? ops : const <SyncOp>[];

    late final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('$baseUrl/api/sync'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'deviceId': deviceId,
              'sinceSeq': sinceSeq,
              'ops': opsToSend.map((o) => o.toJson()).toList(),
              'bootstrap': ?bootstrap,
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      return CloudSyncOutcome(
        ok: false,
        offline: true,
        serverSeq: sinceSeq,
        syncedAt: _clock(),
        pendingCount: ops.length,
        message: '连接超时，已暂存本地等待联网同步',
      );
    } on SocketException {
      return CloudSyncOutcome(
        ok: false,
        offline: true,
        serverSeq: sinceSeq,
        syncedAt: _clock(),
        pendingCount: ops.length,
        message: '网络未连接或需开启代理，已暂存本地',
      );
    } on http.ClientException catch (e) {
      return CloudSyncOutcome(
        ok: false,
        offline: true,
        serverSeq: sinceSeq,
        syncedAt: _clock(),
        pendingCount: ops.length,
        message: '网络不可用（${e.message}），已暂存本地',
      );
    }

    if (res.statusCode == 401) {
      return CloudSyncOutcome(
        ok: false,
        serverSeq: sinceSeq,
        syncedAt: _clock(),
        pendingCount: ops.length,
        message: '同步密钥无效（HTTP 401）',
      );
    }
    if (res.statusCode >= 500) {
      return CloudSyncOutcome(
        ok: false,
        offline: true,
        serverSeq: sinceSeq,
        syncedAt: _clock(),
        pendingCount: ops.length,
        message: '云端临时繁忙（HTTP ${res.statusCode}），本地变更已保留待重试',
      );
    }
    if (res.statusCode != 200) {
      return CloudSyncOutcome(
        ok: false,
        serverSeq: sinceSeq,
        syncedAt: _clock(),
        pendingCount: ops.length,
        message: '同步失败（HTTP ${res.statusCode}）',
      );
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (body['retryable'] == true) {
      return CloudSyncOutcome(
        ok: false,
        offline: true,
        serverSeq: sinceSeq,
        syncedAt: _clock(),
        pendingCount: ops.length,
        message: body['error'] as String? ?? '云端临时繁忙，本地变更已保留待重试',
      );
    }

    final acked = (body['ackedOpIds'] as List<dynamic>? ?? const [])
        .map((e) => e as String)
        .toList();
    final bootstrapApplied = body['bootstrapApplied'] as bool? ?? false;
    final rejectedRaw = body['rejectedOps'] as List<dynamic>? ?? const [];
    final rejectedIds = rejectedRaw
        .map((e) => (e as Map<String, dynamic>)['opId'] as String)
        .toList();
    final nextSeq = (body['serverSeq'] as num?)?.toInt() ?? sinceSeq;
    final hasRealData = body['hasRealData'] as bool? ?? false;
    final now = _clock();

    final sentById = {for (final o in opsToSend) o.opId: o};
    var totalConflictCount = 0;

    await storage.runInTransaction((tx) async {
      // Only acknowledge writes captured by the confirmed initial snapshot.
      final toRemove = <String>{
        ...acked,
        ...rejectedIds,
        if (bootstrap != null && bootstrapApplied) ...ops.map((op) => op.opId),
      };
      await tx.deleteSyncOps(toRemove.toList());

      // Persist rejected business conflicts visibly so the user can review, retry, or dismiss them.
      final existingConflictsRaw = await tx.getMeta(_metaConflicts);
      final conflicts = existingConflictsRaw == null || existingConflictsRaw.isEmpty
          ? <SyncConflictItem>[]
          : (jsonDecode(existingConflictsRaw) as List<dynamic>)
                .map((e) => SyncConflictItem.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList();

      for (final raw in rejectedRaw) {
        final item = Map<String, dynamic>.from(raw as Map);
        final opId = item['opId'] as String;
        final orig = sentById[opId];
        if (orig != null && !conflicts.any((c) => c.opId == opId)) {
          conflicts.add(
            SyncConflictItem(
              opId: opId,
              opType: orig.opType,
              payload: orig.payload,
              error: item['error'] as String? ?? '云端拒绝此操作',
              rejectedAt: now,
            ),
          );
        }
      }
      totalConflictCount = conflicts.length;
      if (rejectedRaw.isNotEmpty) {
        await tx.setMeta(
          _metaConflicts,
          jsonEncode(conflicts.map((c) => c.toJson()).toList()),
        );
      }

      final remainingOps = await tx.pendingSyncOps();
      final dirtyIds = <String>{};
      for (final op in remainingOps) {
        final p = op.payload;
        for (final key in [
          'id', 'accountId', 'toAccountId', 'fromAccountId', 'goalId',
          'previousAccountId', 'previousToAccountId',
        ]) {
          final v = p[key];
          if (v is String) dirtyIds.add(v);
        }
        for (final nested in ['account', 'category', 'transaction', 'goal']) {
          final obj = p[nested];
          if (obj is! Map) continue;
          for (final key in ['id', 'accountId', 'toAccountId']) {
            final value = obj[key];
            if (value is String) dirtyIds.add(value);
          }
        }
      }

      // Safely strip demo records using DemoSeeder.clear so real transactions' accounts remain valid.
      if (hasRealData) {
        await DemoSeeder(storage, clock: _clock).clear(tx);
      }

      for (final raw in body['categories'] as List<dynamic>? ?? const []) {
        final c = Category.fromJson(Map<String, dynamic>.from(raw as Map));
        if (!dirtyIds.contains(c.id)) {
          await tx.putCategory(c.copyWith(syncStatus: 'synced'));
        }
      }
      for (final raw in body['accounts'] as List<dynamic>? ?? const []) {
        final a = Account.fromJson(Map<String, dynamic>.from(raw as Map));
        if (!dirtyIds.contains(a.id)) {
          await tx.putAccount(a.copyWith(syncStatus: 'synced'));
        }
      }
      for (final raw in body['transactions'] as List<dynamic>? ?? const []) {
        final t = LedgerTransaction.fromJson(Map<String, dynamic>.from(raw as Map));
        if (!dirtyIds.contains(t.id)) {
          await tx.putTransaction(t.copyWith(syncStatus: 'synced'));
        }
      }
      for (final raw in body['savingsGoals'] as List<dynamic>? ?? const []) {
        final g = SavingsGoal.fromJson(Map<String, dynamic>.from(raw as Map));
        if (!dirtyIds.contains(g.id)) {
          await tx.putGoal(g.copyWith(syncStatus: 'synced'));
        }
      }

      // Re-fetch skipped rows after pending writes settle, even on rejection.
      if (remainingOps.isEmpty) await tx.setMeta(_metaLastSeq, '$nextSeq');
      await tx.setMeta(_metaLastAt, formatIsoWithTimeZone(now));
      if (bootstrap == null || bootstrapApplied) {
        await tx.setMeta(_metaBootstrapped, 'true');
      }
    });

    final remaining = await pendingOpCount();
    if (rejectedRaw.isNotEmpty) {
      return CloudSyncOutcome(
        ok: false,
        hasConflicts: true,
        conflictCount: totalConflictCount,
        serverSeq: nextSeq,
        syncedAt: now,
        pendingCount: remaining,
        message: '有 ${rejectedRaw.length} 条变更存在业务冲突，请在设置中重试或忽略',
      );
    }

    return CloudSyncOutcome(
      ok: true,
      hasConflicts: totalConflictCount > 0,
      conflictCount: totalConflictCount,
      serverSeq: nextSeq,
      syncedAt: now,
      pendingCount: remaining,
    );
  }
}
