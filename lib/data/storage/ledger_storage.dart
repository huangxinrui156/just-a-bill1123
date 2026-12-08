import '../models/models.dart';

enum LedgerTable {
  accounts('accounts'), categories('categories'), transactions('transactions'), goals('savings_goals');
  const LedgerTable(this.sqlName);
  final String sqlName;
}

typedef LedgerRow = Map<String, dynamic>;

abstract class LedgerStorageExecutor {
  Future<List<LedgerRow>> rows(LedgerTable table, {bool includeDeleted = false});
  Future<LedgerRow?> row(LedgerTable table, String id);
  Future<void> put(LedgerTable table, LedgerRow value);
  Future<void> remove(LedgerTable table, String id);
  Future<Map<String, String>> metadata();
  Future<void> setMeta(String key, String value);
  Future<void> deleteMeta(String key);
  Future<void> enqueueSyncOp(SyncOp op);
  Future<List<SyncOp>> pendingSyncOps();
  Future<void> deleteSyncOps(List<String> opIds);
  Future<void> clearSyncOps();
  Future<String?> getMeta(String key) async => (await metadata())[key];
  Future<List<Account>> getAccounts({bool includeDeleted = false}) async =>
    (await rows(LedgerTable.accounts, includeDeleted: includeDeleted)).map(Account.fromMap).toList();
  Future<Account?> getAccount(String id) async {
    final data = await row(LedgerTable.accounts, id);
    return data == null ? null : Account.fromMap(data);
  }
  Future<void> putAccount(Account value) => put(LedgerTable.accounts, value.toMap());

  Future<List<Category>> getCategories({bool includeDeleted = false}) async =>
    (await rows(LedgerTable.categories, includeDeleted: includeDeleted)).map(Category.fromMap).toList();
  Future<Category?> getCategory(String id) async {
    final data = await row(LedgerTable.categories, id);
    return data == null ? null : Category.fromMap(data);
  }
  Future<void> putCategory(Category value) => put(LedgerTable.categories, value.toMap());

  Future<List<LedgerTransaction>> getTransactions({bool includeDeleted = false}) async =>
    (await rows(LedgerTable.transactions, includeDeleted: includeDeleted)).map(LedgerTransaction.fromDbMap).toList();
  Future<LedgerTransaction?> getTransaction(String id) async {
    final data = await row(LedgerTable.transactions, id);
    return data == null ? null : LedgerTransaction.fromDbMap(data);
  }
  Future<void> putTransaction(LedgerTransaction value) => put(LedgerTable.transactions, value.toDbMap());

  Future<List<SavingsGoal>> getGoals({bool includeDeleted = false}) async =>
    (await rows(LedgerTable.goals, includeDeleted: includeDeleted)).map(SavingsGoal.fromMap).toList();
  Future<SavingsGoal?> getGoal(String id) async {
    final data = await row(LedgerTable.goals, id);
    return data == null ? null : SavingsGoal.fromMap(data);
  }
  Future<void> putGoal(SavingsGoal value) => put(LedgerTable.goals, value.toMap());

  Future<void> softDelete(LedgerTable table, String id) async {
    final value = await row(table, id);
    if (value == null || value['deleted_at'] != null) return;
    final now = DateTime.now().toIso8601String();
    await put(table, {...value, 'deleted_at': now, 'updated_at': now, 'sync_status': 'local'});
  }
  Future<void> deleteSeedData() async {
    for (final table in [LedgerTable.transactions, LedgerTable.goals, LedgerTable.accounts]) {
      for (final value in await rows(table, includeDeleted: true)) {
        if (value['source'] == 'seed' || value['is_seed'] == 1) {
          await remove(table, value['id'] as String);
        }
      }
    }
  }
}

abstract class LedgerStorage extends LedgerStorageExecutor {
  Future<void> init();
  Future<void> close();
  Future<T> runInTransaction<T>(Future<T> Function(LedgerStorageExecutor tx) action);

  @override
  Future<List<LedgerRow>> rows(LedgerTable table, {bool includeDeleted = false}) =>
    runInTransaction((tx) => tx.rows(table, includeDeleted: includeDeleted));
  @override
  Future<LedgerRow?> row(LedgerTable table, String id) => runInTransaction((tx) => tx.row(table, id));
  @override
  Future<void> put(LedgerTable table, LedgerRow value) => runInTransaction((tx) => tx.put(table,value));
  @override
  Future<void> remove(LedgerTable table, String id) => runInTransaction((tx) => tx.remove(table,id));
  @override
  Future<Map<String,String>> metadata() => runInTransaction((tx) => tx.metadata());
  @override
  Future<void> setMeta(String key, String value) => runInTransaction((tx) => tx.setMeta(key,value));
  @override
  Future<void> deleteMeta(String key) => runInTransaction((tx) => tx.deleteMeta(key));
  @override
  Future<void> enqueueSyncOp(SyncOp op) => runInTransaction((tx) => tx.enqueueSyncOp(op));
  @override
  Future<List<SyncOp>> pendingSyncOps() => runInTransaction((tx) => tx.pendingSyncOps());
  @override
  Future<void> deleteSyncOps(List<String> opIds) => runInTransaction((tx) => tx.deleteSyncOps(opIds));
  @override
  Future<void> clearSyncOps() => runInTransaction((tx) => tx.clearSyncOps());
  @override
  Future<void> softDelete(LedgerTable table, String id) => runInTransaction((tx) => tx.softDelete(table,id));
  @override
  Future<void> deleteSeedData() => runInTransaction((tx) => tx.deleteSeedData());
  Future<Map<String,dynamic>> exportAllAsJson() => runInTransaction((tx) async => {
    'accounts': (await tx.getAccounts(includeDeleted:true)).map((v)=>v.toJson()).toList(),
    'categories': (await tx.getCategories(includeDeleted:true)).map((v)=>v.toJson()).toList(),
    'transactions': (await tx.getTransactions(includeDeleted:true)).map((v)=>v.toJson()).toList(),
    'savings_goals': (await tx.getGoals(includeDeleted:true)).map((v)=>v.toJson()).toList(),
    'meta': await tx.metadata(),
  });
}
