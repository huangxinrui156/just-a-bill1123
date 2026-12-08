import '../models/models.dart';
import 'ledger_storage.dart';

/// Readers and writers share the same queue. A failed callback or persistence
/// write discards the draft and lets the next operation see the last commit.
class MemoryLedgerStorage extends LedgerStorage {
  Map<String,dynamic> _state = {};
  Future<void> _tail = Future.value();
  @override
  Future<void> init() async {}
  @override
  Future<void> close() => _tail;

  void restore(Map<String,dynamic> data) { _state = data; }
  Future<void> persist(Map<String,dynamic> data) async {}

  @override
  Future<T> runInTransaction<T>(Future<T> Function(LedgerStorageExecutor tx) action) {
    final next = _tail.then((_) async {
      final draft = _Draft(_state);
      final result = await action(draft);
      if (draft.dirty) {
        await persist(draft.data);
        _state = draft.data;
      }
      return result;
    });
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }
}

class _Draft extends LedgerStorageExecutor {
  _Draft(Map<String,dynamic> original):
    data = { for (final e in original.entries) e.key: Map<String,dynamic>.from(e.value as Map) };
  final Map<String,dynamic> data;
  bool dirty = false;
  Map<String,dynamic> _bucket(String name) =>
    data.putIfAbsent(name, () => <String,dynamic>{}) as Map<String,dynamic>;
  @override
  Future<List<LedgerRow>> rows(LedgerTable table, {bool includeDeleted = false}) async =>
    _bucket(table.sqlName).values.cast<LedgerRow>()
      .where((r)=>includeDeleted || r['deleted_at']==null).map((r)=>LedgerRow.of(r)).toList();
  @override
  Future<LedgerRow?> row(LedgerTable table,String id) async {
    final found = _bucket(table.sqlName)[id] as LedgerRow?;
    return found == null ? null : LedgerRow.of(found);
  }
  @override
  Future<void> put(LedgerTable table, LedgerRow value) async {
    _bucket(table.sqlName)[value['id'] as String] = LedgerRow.of(value);
    dirty = true;
  }
  @override
  Future<void> remove(LedgerTable table,String id) async {
    _bucket(table.sqlName).remove(id);
    dirty = true;
  }
  @override
  Future<Map<String,String>> metadata() async => Map<String,String>.from(_bucket('meta'));
  @override
  Future<void> setMeta(String key,String value) async {
    _bucket('meta')[key]=value;
    dirty=true;
  }
  @override
  Future<void> deleteMeta(String key) async {
    _bucket('meta').remove(key);
    dirty=true;
  }
  @override
  Future<void> enqueueSyncOp(SyncOp op) async {
    _bucket('sync_ops')[op.opId] = op.toDbMap();
    dirty = true;
  }
  @override
  Future<List<SyncOp>> pendingSyncOps() async {
    final values = _bucket('sync_ops').values.cast<Map<String, dynamic>>().toList()
      ..sort((a, b) => (a['created_at'] as String).compareTo(b['created_at'] as String));
    return values.map(SyncOp.fromDbMap).toList();
  }
  @override
  Future<void> deleteSyncOps(List<String> opIds) async {
    if (opIds.isEmpty) return;
    final bucket = _bucket('sync_ops');
    for (final id in opIds) {
      bucket.remove(id);
    }
    dirty = true;
  }
  @override
  Future<void> clearSyncOps() async {
    _bucket('sync_ops').clear();
    dirty = true;
  }
}
