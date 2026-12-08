import '../models/models.dart';
import '../storage/ledger_storage.dart';

DateTime ledgerDay(DateTime value) {
  final local = value.toLocal();
  return DateTime(local.year,local.month,local.day);
}

class LedgerSnapshot {
  LedgerSnapshot({List<Account> accounts = const [],List<Category> categories = const [],
    List<LedgerTransaction> transactions = const [],List<SavingsGoal> goals = const []}):
    accounts=List.unmodifiable(accounts), categories=List.unmodifiable(categories.where((c)=>c.deletedAt==null)),
    categoryById=Map.unmodifiable({for(final c in categories)c.id:c}),
    transactions=List.unmodifiable(transactions),goals=List.unmodifiable(goals);
  final List<Account> accounts;
  final List<Category> categories;
  final Map<String,Category> categoryById;
  final List<LedgerTransaction> transactions;
  final List<SavingsGoal> goals;

  static Future<LedgerSnapshot> read(LedgerStorageExecutor tx) async {
    final accounts = await tx.getAccounts()..sort((a,b)=>a.sortOrder.compareTo(b.sortOrder));
    final categories = await tx.getCategories(includeDeleted:true)..sort((a,b)=>a.sortOrder.compareTo(b.sortOrder));
    final entries = await tx.getTransactions()..sort((a,b){
      final cmp=b.occurredAt.compareTo(a.occurredAt);
      return cmp==0 ? b.id.compareTo(a.id) : cmp;
    });
    return LedgerSnapshot(accounts:accounts,categories:categories,transactions:entries,goals:await tx.getGoals());
  }
  double get totalBalance => accounts.fold(0.0,(sum,a)=>addMoney(sum,a.balance));
  double goalCurrentAmount(SavingsGoal goal) => switch(goal.trackingMode) {
    GoalTrackingMode.manual => goal.currentManualAmount,
    GoalTrackingMode.totalBalance => totalBalance,
    GoalTrackingMode.linkedAccount => accounts.where((a)=>a.id==goal.linkedAccountId).firstOrNull?.balance ?? 0,
  };
  double goalProgress(SavingsGoal goal) => goal.targetAmount<=0 ? 0 : (goalCurrentAmount(goal)/goal.targetAmount).clamp(0.0,1.0);

  List<LedgerTransaction> search({String? query,String? categoryId,String? accountId,
    DateTime? start, DateTime? end, TransactionType? type}) {
    final needle=query?.trim().toLowerCase() ?? '';
    return transactions.where((t) =>
      (categoryId==null || t.categoryId==categoryId) &&
      (accountId==null || t.accountId==accountId || t.toAccountId==accountId) &&
      (start==null || !t.occurredAt.isBefore(start)) &&
      (end==null || !t.occurredAt.isAfter(end)) && (type==null || t.type==type) &&
      (needle.isEmpty || [t.merchant,t.note,categoryById[t.categoryId]?.name ?? ''].any((s)=>s.toLowerCase().contains(needle)))
    ).toList(growable:false);
  }

  List<LedgerTransaction> forMonth(int year,int month,{int? dayFilter}) =>
    transactions.where((t){
      final d=t.occurredAt.toLocal();
      return d.year==year && d.month==month && (dayFilter==null || d.day==dayFilter);
    }).toList(growable:false);
  List<LedgerTransaction> forDate(DateTime date) {
    final d=ledgerDay(date);
    return forMonth(d.year,d.month,dayFilter:d.day);
  }

  DailySummary summarize(DateTime date, Iterable<LedgerTransaction> entries) {
    double food=0, other=0, income=0;
    var count=0;
    for(final t in entries) {
      count++;
      switch(t.type) {
        case TransactionType.income: income=addMoney(income,t.amount);
        case TransactionType.expense:
          if(categoryById[t.categoryId]?.isFood==true) { food=addMoney(food,t.amount); }
          else { other=addMoney(other,t.amount); }
        case TransactionType.transfer: break;
      }
    }
    return DailySummary(date:date,foodExpense:food,otherExpense:other,totalIncome:income,transactionCount:count);
  }
  DailySummary daily(DateTime date) => summarize(date,forDate(date));
  MonthlySummary monthly(int year,int month) {
    final entries=forMonth(year,month);
    final totals={for(var d=1; d<=DateTime(year,month+1,0).day; d++) d:0.0};
    for(final t in entries.where((t)=>t.type==TransactionType.expense)){
      final d=t.occurredAt.toLocal().day;
      totals[d]=addMoney(totals[d]!,t.amount);
    }
    final s=summarize(DateTime(year,month),entries);
    return MonthlySummary(year:year,month:month,foodExpense:s.foodExpense,otherExpense:s.otherExpense,
      totalIncome:s.totalIncome,transactionCount:s.transactionCount,dailyTotals:totals);
  }
  Map<int,double> annual(int year) {
    final totals={for(var m=1;m<=12;m++) m:0.0};
    for(final t in transactions) {
      final date=t.occurredAt.toLocal();
      if(date.year==year && t.type==TransactionType.expense) {
        totals[date.month]=addMoney(totals[date.month]!,t.amount);
      }
    }
    return totals;
  }
}
