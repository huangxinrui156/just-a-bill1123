import 'package:uuid/uuid.dart';
import '../demo_seeder.dart';
import '../models/models.dart';
import '../storage/ledger_storage.dart';
import 'ledger_snapshot.dart';

class LedgerRepository {
  LedgerRepository(this.storage,{DateTime Function()? clock}):_clock=clock??DateTime.now;
  final LedgerStorage storage;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  Future<void> _enqueueOp(LedgerStorageExecutor tx, String opType, Map<String, dynamic> payload) =>
    tx.enqueueSyncOp(SyncOp(opId: _uuid.v4(), opType: opType, payload: payload, createdAt: _clock()));

  Future<void> _enqueueReferencedSeedAccount(LedgerStorageExecutor tx, Account a) async {
    if (!a.isSeed) return;
    // Do not mutate local isSeed (DemoSeeder.clear needs it to strip demo opening/tx effects),
    // and never leak demo balance to the cloud: seed cloud account from zero real balance.
    final key = 'cloud_synced_seed_acc_${a.id}';
    if (await tx.getMeta(key) == 'true') return;
    await tx.setMeta(key, 'true');
    final cloudAccount = a.copyWith(isSeed: false, balance: 0.0, updatedAt: _clock(), syncStatus: 'local');
    await _enqueueOp(tx, 'upsert_account', {'account': cloudAccount.toJson()});
  }

  Future<void> _enqueueReferencedSeedGoal(LedgerStorageExecutor tx, SavingsGoal g) async {
    if (!g.isSeed) return;
    if (g.linkedAccountId != null) {
      final linked = await tx.getAccount(g.linkedAccountId!);
      if (linked != null && linked.deletedAt == null) {
        await _enqueueReferencedSeedAccount(tx, linked);
      }
    }
    final key = 'cloud_synced_seed_goal_${g.id}';
    if (await tx.getMeta(key) == 'true') return;
    await tx.setMeta(key, 'true');
    final cloudGoal = g.copyWith(
      isSeed: false,
      currentManualAmount: 0.0,
      updatedAt: _clock(),
      syncStatus: 'local',
    );
    await _enqueueOp(tx, 'upsert_goal', {'goal': cloudGoal.toJson()});
  }
  DateTime _revisionAfter(DateTime previous) {
    final now = _clock();
    return now.isAfter(previous) ? now : previous.add(const Duration(microseconds: 1));
  }
  late final DemoSeeder _seeder=DemoSeeder(storage,clock:_clock);
  Future<void> init() async {
    await storage.init();
    await storage.runInTransaction((tx) async {
      if((await tx.getCategories(includeDeleted:true)).isEmpty){
        for(final c in DefaultCategories.all()) {await tx.putCategory(c);}
      }
      if(await tx.getMeta('seeded_v1')!='true') await _seeder.populate(tx);
    });
  }
  Future<void> close()=>storage.close();
  Future<void> clearDemoData()=>_seeder.clearDemoData();
  Future<void> reseedDemoData()=>_seeder.reseedDemoData();
  Future<LedgerSnapshot> snapshot()=>storage.runInTransaction(LedgerSnapshot.read);
  Future<List<Account>> getAccounts()=>storage.getAccounts();
  Future<List<Category>> getCategories()=>storage.getCategories();
  Future<List<SavingsGoal>> getSavingsGoals()=>storage.getGoals();
  Future<void> saveAccount(Account a){
    if(!a.balance.isFinite) throw ArgumentError.value(a.balance,'balance');
    return storage.runInTransaction((tx) async {
      final saved = a.copyWith(isSeed:false,updatedAt:_clock(),syncStatus:'local');
      await tx.putAccount(saved);
      await _enqueueOp(tx, 'upsert_account', {'account': saved.toJson()});
    });
  }
  Future<void> saveCategory(Category c)=>storage.runInTransaction((tx) async {
    final saved = c.copyWith(updatedAt:_clock(),syncStatus:'local');
    await tx.putCategory(saved);
    await _enqueueOp(tx, 'upsert_category', {'category': saved.toJson()});
  });
  Future<void> saveGoal(SavingsGoal g)=>storage.runInTransaction((tx) async {
    _positive(g.targetAmount);
    if(!g.currentManualAmount.isFinite || g.currentManualAmount<0) throw ArgumentError('储蓄金额无效');
    if(g.trackingMode==GoalTrackingMode.linkedAccount) {
      final acc = await _account(tx,g.linkedAccountId);
      await _enqueueReferencedSeedAccount(tx, acc);
    }
    final saved = g.copyWith(isSeed:false,updatedAt:_clock(),syncStatus:'local');
    await tx.putGoal(saved);
    await _enqueueOp(tx, 'upsert_goal', {'goal': saved.toJson()});
  });
  Future<void> deleteAccount(String id)=>storage.runInTransaction((tx) async {
    if((await tx.getTransactions()).any((t)=>t.accountId==id || t.toAccountId==id) ||
      (await tx.getGoals()).any((g)=>g.linkedAccountId==id)) {
      throw StateError('此账户仍关联账单或目标');
    }
    final existing = await tx.getAccount(id);
    if (existing == null || existing.deletedAt != null) return;
    await tx.softDelete(LedgerTable.accounts,id);
    if (!existing.isSeed) {
      final now = formatIsoWithTimeZone(_clock());
      await _enqueueOp(tx, 'delete_account', {'id': id, 'deletedAt': now, 'updatedAt': now});
    }
  });
  Future<void> deleteCategory(String id)=>storage.runInTransaction((tx) async {
    final existing = await tx.getCategory(id);
    if (existing == null || existing.deletedAt != null) return;
    await tx.softDelete(LedgerTable.categories,id);
    final now = formatIsoWithTimeZone(_clock());
    await _enqueueOp(tx, 'delete_category', {'id': id, 'deletedAt': now, 'updatedAt': now});
  });
  Future<void> deleteGoal(String id)=>storage.runInTransaction((tx) async {
    final existing = await tx.getGoal(id);
    if (existing == null || existing.deletedAt != null) return;
    await tx.softDelete(LedgerTable.goals,id);
    if (!existing.isSeed) {
      final now = formatIsoWithTimeZone(_clock());
      await _enqueueOp(tx, 'delete_goal', {'id': id, 'deletedAt': now, 'updatedAt': now});
    }
  });
  static void _positive(double amount){
    if(!amount.isFinite || amount<=0) throw ArgumentError.value(amount,'amount','金额必须为正数');
  }
  static Future<Account> _account(LedgerStorageExecutor tx,String? id) async {
    final a=id==null ? null : await tx.getAccount(id);
    if(a==null || a.deletedAt!=null) throw StateError('未找到有效账户');
    return a;
  }
  Future<void> _setBalance(LedgerStorageExecutor tx,Account a,double balance) async {
    if(!balance.isFinite) throw ArgumentError.value(balance,'balance');
    await tx.putAccount(a.copyWith(balance:balance,updatedAt:_clock(),syncStatus:'local'));
  }
  Future<void> calibrateAccountBalance(String accountId,double newBalance)=>
    storage.runInTransaction((tx) async {
      final acc = await _account(tx,accountId);
      if (!newBalance.isFinite) throw ArgumentError.value(newBalance, 'newBalance');
      if (await tx.getMeta('demo_openings') case final String raw when raw != '{}') {
        await DemoSeeder.markCalibration(tx, acc.id);
      }
      if (acc.isSeed) {
        // Explicit user calibration assigns an authoritative real balance and promotes the account.
        final promoted = acc.copyWith(isSeed: false, balance: newBalance, updatedAt: _clock(), syncStatus: 'local');
        await tx.putAccount(promoted);
        await _enqueueOp(tx, 'upsert_account', {'account': promoted.toJson()});
      } else {
        await _setBalance(tx, acc, newBalance);
      }
      await _enqueueOp(tx, 'calibrate_account', {
        'accountId': accountId,
        'newBalance': newBalance,
        'updatedAt': formatIsoWithTimeZone(_clock()),
      });
    });

  Future<void> _apply(LedgerStorageExecutor tx,LedgerTransaction t,int direction) async {
    final a=await _account(tx,t.accountId);
    final amount=direction*t.amount;
    if(t.type==TransactionType.transfer){
      if(t.toAccountId==a.id) throw ArgumentError('转入与转出账户相同');
      final dest=await _account(tx,t.toAccountId);
      await _setBalance(tx,dest,addMoney(dest.balance,amount));
    }
    await _setBalance(tx,a,addMoney(a.balance,t.type==TransactionType.income?amount:-amount));
  }
  Future<void> _validate(LedgerStorageExecutor tx,LedgerTransaction t) async {
    if(t.deletedAt!=null) throw StateError('账单已删除');
    if(t.type!=TransactionType.transfer && t.toAccountId!=null) throw ArgumentError('仅转账可填写转入账户');
    final category=t.categoryId;
    if(category!=null){
      final c=await tx.getCategory(category);
      if(c==null || (t.type!=TransactionType.transfer && c.isIncome!=(t.type==TransactionType.income))) {
        throw ArgumentError('无效的账单分类');
      }
    }
  }

  Future<void> _mutate(String? actionId,Future<void> Function(LedgerStorageExecutor) change) =>
    storage.runInTransaction((tx) async {
      final key='confirmed_action_$actionId';
      if(actionId!=null && await tx.getMeta(key)=='true') return;
      await change(tx);
      if(actionId!=null) await tx.setMeta(key,'true');
    });

  Future<void> addTransaction(LedgerTransaction t,{String? actionId})=>_mutate(actionId,(tx) async {
    if(await tx.getTransaction(t.id)!=null) throw StateError('账单已存在');
    await _validate(tx,t);
    if (t.source != 'seed') {
      await _enqueueReferencedSeedAccount(tx, await _account(tx, t.accountId));
      if (t.toAccountId != null) {
        await _enqueueReferencedSeedAccount(tx, await _account(tx, t.toAccountId));
      }
    }
    await _apply(tx,t,1);
    await tx.putTransaction(t);
    if (t.source != 'seed') {
      await _enqueueOp(tx, 'add_transaction', {'transaction': t.toJson()});
    }
  });
  Future<LedgerTransaction> _existing(LedgerStorageExecutor tx,String id,DateTime? expected) async {
    final old=await tx.getTransaction(id);
    if(old==null || old.deletedAt!=null) throw StateError('账单不存在或已删除');
    if(expected!=null && !old.updatedAt.isAtSameMomentAs(expected)) throw StateError('账单已更改，请重新确认');
    return old;
  }
  Future<void> updateTransaction(LedgerTransaction updated,{String? actionId,DateTime? expectedUpdatedAt})=>
    _mutate(actionId,(tx) async {
      final old=await _existing(tx,updated.id,expectedUpdatedAt);
      await _validate(tx,updated);
      if (old.source != 'seed') {
        await _enqueueReferencedSeedAccount(tx, await _account(tx, updated.accountId));
        if (updated.toAccountId != null) {
          await _enqueueReferencedSeedAccount(tx, await _account(tx, updated.toAccountId));
        }
      }
      await _apply(tx,old,-1);
      await _apply(tx,updated,1);
      final saved = updated.copyWith(createdAt:old.createdAt,source:old.source,
        updatedAt:_revisionAfter(old.updatedAt),syncStatus:'local');
      await tx.putTransaction(saved);
      if (old.source != 'seed') {
        await _enqueueOp(tx, 'update_transaction', {
          'transaction': saved.toJson(),
          'previousAccountId': old.accountId,
          'previousToAccountId': ?old.toAccountId,
        });
      }
    });
  Future<void> deleteTransaction(String id,{String? actionId,DateTime? expectedUpdatedAt})=>
    _mutate(actionId,(tx) async {
      final old=await tx.getTransaction(id);
      if(old==null || old.deletedAt!=null) return;
      await _existing(tx,id,expectedUpdatedAt);
      await _apply(tx,old,-1);
      await tx.softDelete(LedgerTable.transactions,id);
      if (old.source != 'seed') {
        final now = formatIsoWithTimeZone(_clock());
        await _enqueueOp(tx, 'delete_transaction', {
          'id': id, 'deletedAt': now, 'updatedAt': now,
          'accountId': old.accountId, 'toAccountId': ?old.toAccountId,
        });
      }
    });

  Future<void> depositToManualGoal(String goalId,double amount,{String? fromAccountId}) {
    _positive(amount);
    return storage.runInTransaction((tx) async {
      final rawGoal=await tx.getGoal(goalId);
      if(rawGoal==null || rawGoal.deletedAt!=null || rawGoal.trackingMode!=GoalTrackingMode.manual) {
        throw StateError('目标未启用手动存款');
      }
      await _enqueueReferencedSeedGoal(tx, rawGoal);
      if(fromAccountId!=null) {
        final a=await _account(tx,fromAccountId);
        await _enqueueReferencedSeedAccount(tx, a);
        await _setBalance(tx,a,addMoney(a.balance,-amount));
      }
      await _changeGoal(tx,rawGoal,amount,null);
      await _enqueueOp(tx, 'adjust_goal', {
        'goalId': rawGoal.id,
        'deltaAmount': amount,
        'fromAccountId': ?fromAccountId,
        'updatedAt': formatIsoWithTimeZone(_clock()),
      });
    });
  }
  Future<void> _changeGoal(LedgerStorageExecutor tx,SavingsGoal g,double? delta,double? target) async {
    if(target!=null) _positive(target);
    if(delta!=null && (g.trackingMode!=GoalTrackingMode.manual || !delta.isFinite)) throw ArgumentError('此目标无法调整存款');
    final current=addMoney(g.currentManualAmount,delta??0);
    if(current<0 || !current.isFinite) throw ArgumentError('存款余额无效');
    await tx.putGoal(g.copyWith(currentManualAmount:current,targetAmount:target,updatedAt:_revisionAfter(g.updatedAt),syncStatus:'local'));
  }
  Future<void> updateSavingsGoal(String id,{double? deltaAmount,double? newTargetAmount,String? actionId,DateTime? expectedUpdatedAt})=>
    _mutate(actionId,(tx) async {
      final g=await tx.getGoal(id);
      if(g==null || g.deletedAt!=null) throw StateError('未找到目标');
      if(expectedUpdatedAt!=null && !expectedUpdatedAt.isAtSameMomentAs(g.updatedAt)) throw StateError('目标已更改，请重新确认');
      await _enqueueReferencedSeedGoal(tx, g);
      await _changeGoal(tx,g,deltaAmount,newTargetAmount);
      await _enqueueOp(tx, 'adjust_goal', {
        'goalId': g.id,
        'deltaAmount': ?deltaAmount,
        'newTargetAmount': ?newTargetAmount,
        'updatedAt': formatIsoWithTimeZone(_clock()),
      });
    });

  Future<List<LedgerTransaction>> getTransactionsForDate(DateTime date) async=>(await snapshot()).forDate(date);
  Future<DailySummary> getDailySummary(DateTime date) async=>(await snapshot()).daily(date);
  Future<MonthlySummary> getMonthlySummary(int year,int month) async=>(await snapshot()).monthly(year,month);
  Future<Map<int,double>> getAnnualMonthlyTotals(int year) async=>(await snapshot()).annual(year);
  Future<List<LedgerTransaction>> getTransactionsForMonth(int year,int month,{int? dayFilter}) async=>
    (await snapshot()).forMonth(year,month,dayFilter:dayFilter);
  Future<List<LedgerTransaction>> searchTransactions({String? query,String? categoryId,String? accountId,
    DateTime? start,DateTime? end,TransactionType? type}) async=>
    (await snapshot()).search(query:query,categoryId:categoryId,accountId:accountId,start:start,end:end,type:type);
  Future<double> computeGoalCurrentAmount(SavingsGoal goal) async=>(await snapshot()).goalCurrentAmount(goal);
  Future<double> getTotalBalance() async=>(await snapshot()).totalBalance;
}
