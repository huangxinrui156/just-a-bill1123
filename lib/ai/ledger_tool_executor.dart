import '../data/models/models.dart';
import '../data/repositories/ledger_snapshot.dart';
import '../state/ledger_provider.dart';

typedef ToolJson = Map<String,dynamic>;

class LedgerToolExecutor {
  LedgerToolExecutor(this.ledger,{DateTime Function()? clock}):_clock=clock??DateTime.now;
  final LedgerProvider ledger;
  final DateTime Function() _clock;

  static const _mutations={'add_transaction','update_transaction','delete_transaction','update_savings_goal'};
  bool isMutating(String name)=>_mutations.contains(name);

  static ToolJson _schema(String name,String description,ToolJson properties,[List<String> requiredFields=const []]) =>
    {'type':'function','function':{'name':name,'description':description,'parameters':{
      'type':'object','properties':properties,'required':requiredFields,'additionalProperties':false,
    }}};
  static const _string={'type':'string'}, _number={'type':'number'};
  static final List<ToolJson> tools=[
    _schema('list_accounts_and_categories','列出可选账户和分类',{}),
    _schema('query_transactions','查找账单。起止日期均含当天',{
      'start_date':_string,'end_date':_string,'keyword':_string,'category_name':_string,
      'limit':{'type':'integer','minimum':1,'maximum':100},
    }),
    _schema('get_summary','按自然日、周一至周日、自然月统计',{
      'period':{'type':'string','enum':['day','week','month']},'date':_string,
    },['period']),
    _schema('get_wallet_overview','查看账户余额和储蓄目标',{}),
    _schema('add_transaction','生成新增账单确认卡',{
      'type':{'type':'string','enum':['expense','income','transfer']},'amount':_number,
      'category_name':_string,'account_name':_string,'to_account_name':_string,'merchant':_string,
      'occurred_at':_string,'note':_string,
    },['type','amount','account_name']),
    _schema('update_transaction','生成修改账单确认卡',{
      'transaction_id':_string,'amount':_number,'category_name':_string,'account_name':_string,
      'merchant':_string,'occurred_at':_string,'note':_string,
    },['transaction_id']),
    _schema('delete_transaction','生成删除账单确认卡',{'transaction_id':_string,'reason':_string},['transaction_id']),
    _schema('update_savings_goal','生成储蓄调整确认卡；delta_amount 为手动目标存款增减额',{
      'goal_name':_string,'delta_amount':_number,'new_target_amount':_number,
    },['goal_name']),
  ];

  static T _unique<T>(Iterable<T> matches,String label) {
    final values=matches.toList();
    if(values.length!=1) throw FormatException('无法唯一匹配：$label');
    return values.single;
  }
  Account _account(String name)=>_unique(ledger.accounts.where((a)=>a.name==name),name);
  Category _category(String name)=>_unique(ledger.categories.where((c)=>c.name==name),name);
  LedgerTransaction _entry(Object? id)=>_unique(ledger.transactions.where((t)=>t.id==id),'账单 $id');
  DateTime _date(Object? value)=>value==null?_clock():DateTime.parse(value as String).toLocal();
  DateTime _next(DateTime d)=>DateTime(d.year,d.month,d.day+1);
  double _amount(Object? value){
    if(value is! num || !value.isFinite || value<=0) throw const FormatException('金额必须是正数');
    return value.toDouble();
  }
  Future<ToolJson> executeReadOnly(String name,ToolJson args) async {
    final data=ledger.snapshot;
    switch(name){
      case 'list_accounts_and_categories':
        return {'accounts':data.accounts.map((a)=>a.toJson()).toList(),
          'categories':data.categories.map((c)=>c.toJson()).toList()};
      case 'query_transactions':
        final start=args['start_date'],end=args['end_date'],category=args['category_name'];
        final limit=(args['limit'] as int? ?? 30).clamp(1,100);
        final entries=data.search(query:args['keyword'] as String?,categoryId:category==null?null:_category(category as String).id,
          start:start==null?null:ledgerDay(_date(start)),
          end:end==null?null:_next(ledgerDay(_date(end))).subtract(const Duration(microseconds:1)));
        return {'count':entries.length,'transactions':entries.take(limit).map((t)=>t.toJson()).toList()};
      case 'get_summary':
        final date=ledgerDay(_date(args['date']));
        DateTime start=date,end=_next(date);
        switch(args['period']){
          case 'week':
            start=DateTime(date.year,date.month,date.day-date.weekday+1);
            end=DateTime(start.year,start.month,start.day+7);
          case 'month': start=DateTime(date.year,date.month); end=DateTime(date.year,date.month+1);
          case 'day': break;
          default: throw const FormatException('统计周期无效');
        }
        final summary=data.summarize(start,data.search(start:start,end:end.subtract(const Duration(microseconds:1))));
        return {'start':start.toIso8601String(),'endExclusive':end.toIso8601String(),
          'foodExpense':summary.foodExpense,'otherExpense':summary.otherExpense,'totalExpense':summary.totalExpense,
          'totalIncome':summary.totalIncome,'transactionCount':summary.transactionCount};
      case 'get_wallet_overview':
        return {'totalBalance':data.totalBalance,'accounts':data.accounts.map((a)=>a.toJson()).toList(),
          'goals':[for(final g in data.goals){...g.toJson(),'currentAmount':data.goalCurrentAmount(g),'progress':data.goalProgress(g)}]};
      default: throw FormatException('未知查询工具：$name');
    }
  }

  String _describe(LedgerTransaction t){
    final account=ledger.accounts.firstWhere((a)=>a.id==t.accountId).name;
    final dest=ledger.accounts.where((a)=>a.id==t.toAccountId).firstOrNull?.name;
    final kind=switch(t.type){TransactionType.expense=>'支出',TransactionType.income=>'收入',TransactionType.transfer=>'转账'};
    final category=ledger.snapshot.categoryById[t.categoryId]?.name;
    return [kind,'${t.currency} ${t.amount}',account,dest != null ? '→ $dest' : null,
      category,t.occurredAt.toLocal().toIso8601String(),t.merchant.isNotEmpty?t.merchant:null,
      t.note.isNotEmpty?t.note:null].nonNulls.join(' · ');
  }

  PendingToolAction previewAction(String toolCallId,String name,ToolJson args){
    String title,summary;
    final payload=<String,dynamic>{};
    switch(name){
      case 'add_transaction':
      case 'update_transaction':
        final old=name=='update_transaction'?_entry(args['transaction_id']):null;
        final type=old?.type??TransactionType.values.byName(args['type'] as String);
        final a=args['account_name'];
        final c=args['category_name'];
        final categoryId=c==null?old?.categoryId:_category(c as String).id;
        if(categoryId!=null && type!=TransactionType.transfer &&
          ledger.snapshot.categoryById[categoryId]!.isIncome!=(type==TransactionType.income)){
          throw const FormatException('分类与收支类型不匹配');
        }
        final t=LedgerTransaction(id:old?.id,type:type,amount:_amount(args['amount']??old?.amount),
          currency:old?.currency??'CNY',originalAmount:old?.originalAmount,originalCurrency:old?.originalCurrency,
          accountId:a==null && old!=null?old.accountId:_account(a as String).id,categoryId:categoryId,
          toAccountId:args['to_account_name']==null?old?.toAccountId:_account(args['to_account_name'] as String).id,
          occurredAt:args['occurred_at']==null && old!=null?old.occurredAt:_date(args['occurred_at']),
          merchant:args['merchant'] as String? ??old?.merchant??'',
          note:args['note'] as String? ??old?.note??'',source:old?.source??'ai',
          createdAt:old?.createdAt,updatedAt:old?.updatedAt);
        if((type==TransactionType.transfer)!=(t.toAccountId!=null) || t.accountId==t.toAccountId){
          throw const FormatException('请填写不同的转出和转入账户');
        }
        title=old==null?'新增账单':'修改账单';
        summary=old==null?_describe(t):'${_describe(old)}\n改为：${_describe(t)}';
        payload['transaction']=Map<String,dynamic>.unmodifiable(t.toJson());
        if(old!=null)payload['version']=old.updatedAt.toIso8601String();
      case 'delete_transaction':
        final old=_entry(args['transaction_id']);
        title='删除账单';
        summary=[_describe(old),if(args['reason']!=null)args['reason']].join('\n');
        payload.addAll({'id':old.id,'version':old.updatedAt.toIso8601String()});
      case 'update_savings_goal':
        final goal=_unique(ledger.goals.where((g)=>g.name==args['goal_name']),'储蓄目标');
        final delta=(args['delta_amount'] as num?)?.toDouble();
        final target=args['new_target_amount']==null?null:_amount(args['new_target_amount']);
        if(delta==null && target==null)throw const FormatException('请指定目标变更');
        if(delta!=null && (!delta.isFinite || goal.trackingMode!=GoalTrackingMode.manual || goal.currentManualAmount+delta<0)){
          throw const FormatException('存款调整无效');
        }
        title='调整储蓄目标';
        summary=[goal.name,if(delta!=null)'存款 ${goal.currentManualAmount} → ${addMoney(goal.currentManualAmount,delta)} 元',
          if(target!=null)'目标 ${goal.targetAmount} → $target 元'].join(' · ');
        payload.addAll({'id':goal.id,'delta':delta,'target':target,'version':goal.updatedAt.toIso8601String()});
      default: throw FormatException('未知操作：$name');
    }
    return PendingToolAction(toolCallId:toolCallId,toolName:name,title:title,summary:summary,arguments:payload);
  }
  Future<String> executeConfirmedAction(PendingToolAction action) async {
    if(action.status!=PendingToolActionStatus.pending) throw StateError('确认卡已处理');
    final args=action.arguments;
    final version=args['version']==null?null:DateTime.parse(args['version'] as String);
    switch(action.toolName){
      case 'add_transaction': await ledger.addTransaction(LedgerTransaction.fromJson(args['transaction'] as ToolJson),actionId:action.id);
      case 'update_transaction': await ledger.updateTransaction(LedgerTransaction.fromJson(args['transaction'] as ToolJson),
        actionId:action.id,expectedUpdatedAt:version);
      case 'delete_transaction': await ledger.deleteTransaction(args['id'] as String,actionId:action.id,expectedUpdatedAt:version);
      case 'update_savings_goal': await ledger.updateSavingsGoal(args['id'] as String,deltaAmount:args['delta'] as double?,
        newTargetAmount:args['target'] as double?,actionId:action.id,expectedUpdatedAt:version);
      default: throw FormatException('未知操作：${action.toolName}');
    }
    return '已执行：${action.title}';
  }
}
