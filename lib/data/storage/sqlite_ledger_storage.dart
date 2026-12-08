import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/models.dart';
import 'ledger_storage.dart';

class SqliteLedgerStorage extends LedgerStorage {
  Database? _db;
  static const _syncOpsTableSql = '''CREATE TABLE IF NOT EXISTS sync_ops (
    op_id TEXT PRIMARY KEY NOT NULL,
    op_type TEXT NOT NULL,
    payload TEXT NOT NULL,
    created_at TEXT NOT NULL
  )''';

  @override
  Future<void> init() async {
    _db ??= await openDatabase(
      p.join(await getDatabasesPath(), 'lumi_ledger.db'),
      version: 2,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(_syncOpsTableSql);
        }
      },
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE accounts (
          id TEXT PRIMARY KEY NOT NULL,
          name TEXT NOT NULL,
          type TEXT NOT NULL,
          balance REAL NOT NULL,
          color_hex INTEGER NOT NULL,
          icon_key TEXT NOT NULL,
          sort_order INTEGER NOT NULL,
          is_seed INTEGER NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          sync_status TEXT NOT NULL
        )''');
        await db.execute('''CREATE TABLE categories (
          id TEXT PRIMARY KEY NOT NULL,
          name TEXT NOT NULL,
          is_food INTEGER NOT NULL,
          is_income INTEGER NOT NULL,
          icon_key TEXT NOT NULL,
          color_hex INTEGER NOT NULL,
          theme_key TEXT NOT NULL,
          sort_order INTEGER NOT NULL,
          is_system INTEGER NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          sync_status TEXT NOT NULL
        )''');
        await db.execute('''CREATE TABLE transactions (
          id TEXT PRIMARY KEY NOT NULL,
          type TEXT NOT NULL,
          amount REAL NOT NULL,
          currency TEXT NOT NULL,
          original_amount REAL,
          original_currency TEXT,
          category_id TEXT,
          account_id TEXT NOT NULL,
          to_account_id TEXT,
          occurred_at TEXT NOT NULL,
          merchant TEXT NOT NULL,
          note TEXT NOT NULL,
          source TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          sync_status TEXT NOT NULL
        )''');
        await db.execute('''CREATE TABLE savings_goals (
          id TEXT PRIMARY KEY NOT NULL,
          name TEXT NOT NULL,
          target_amount REAL NOT NULL,
          current_manual_amount REAL NOT NULL,
          tracking_mode TEXT NOT NULL,
          linked_account_id TEXT,
          color_hex INTEGER NOT NULL,
          icon_key TEXT NOT NULL,
          deadline TEXT,
          is_seed INTEGER NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          sync_status TEXT NOT NULL
        )''');
        await db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await db.execute(_syncOpsTableSql);
        await db.execute('CREATE INDEX tx_occurred ON transactions(occurred_at)');
        await db.execute('CREATE INDEX tx_deleted ON transactions(deleted_at)');
      });
  }
  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
  @override
  Future<T> runInTransaction<T>(Future<T> Function(LedgerStorageExecutor tx) action) =>
    _db!.transaction((tx) => action(_SqlExecutor(tx)));
}
class _SqlExecutor extends LedgerStorageExecutor {
  _SqlExecutor(this.db);
  final DatabaseExecutor db;
  @override
  Future<List<LedgerRow>> rows(LedgerTable table,{bool includeDeleted=false}) =>
    db.query(table.sqlName,where: includeDeleted ? null : 'deleted_at IS NULL');
  @override
  Future<LedgerRow?> row(LedgerTable table,String id) async =>
    (await db.query(table.sqlName,where:'id = ?',whereArgs:[id])).firstOrNull;
  @override
  Future<void> put(LedgerTable table,LedgerRow value) async {
    await db.insert(table.sqlName,value,conflictAlgorithm:ConflictAlgorithm.replace);
  }
  @override
  Future<void> remove(LedgerTable table,String id) async {
    await db.delete(table.sqlName,where:'id = ?',whereArgs:[id]);
  }
  @override
  Future<Map<String,String>> metadata() async => {
    for(final row in await db.query('meta')) row['key'] as String: row['value'] as String,
  };
  @override
  Future<void> setMeta(String key,String value) async {
    await db.insert('meta',{'key':key,'value':value},conflictAlgorithm:ConflictAlgorithm.replace);
  }
  @override
  Future<void> deleteMeta(String key) async {
    await db.delete('meta', where: 'key = ?', whereArgs: [key]);
  }
  @override
  Future<void> enqueueSyncOp(SyncOp op) async {
    await db.insert('sync_ops', op.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }
  @override
  Future<List<SyncOp>> pendingSyncOps() async {
    final list = await db.query('sync_ops', orderBy: 'created_at ASC');
    return list.map(SyncOp.fromDbMap).toList();
  }
  @override
  Future<void> deleteSyncOps(List<String> opIds) async {
    if (opIds.isEmpty) return;
    final placeholders = List.filled(opIds.length, '?').join(',');
    await db.delete('sync_ops', where: 'op_id IN ($placeholders)', whereArgs: opIds);
  }
  @override
  Future<void> clearSyncOps() async {
    await db.delete('sync_ops');
  }
}
