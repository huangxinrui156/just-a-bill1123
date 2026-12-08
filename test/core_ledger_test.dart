import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumi_ledger/ai/ledger_tool_executor.dart';
import 'package:lumi_ledger/ai/openai_ai_service.dart';
import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/data/repositories/ledger_repository.dart';
import 'package:lumi_ledger/data/storage/memory_ledger_storage.dart';
import 'package:lumi_ledger/data/storage/web_ledger_storage.dart';
import 'package:lumi_ledger/state/ai_chat_provider.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:lumi_ledger/theme/lumi_theme.dart';
import 'package:material_ui/material_ui.dart';

class ScriptedAi implements AiServiceClient {
  final calls=<List<ChatJson>>[];
  final replies=<ChatJson>[];
  @override
  Future<ChatJson> complete(AiSettings settings,List<ChatJson> messages,{List<ChatJson> tools=const []}) async {
    calls.add(List.of(messages));
    return replies.removeAt(0);
  }
}

ChatJson toolReply(String id,String name,ChatJson arguments)=>{'role':'assistant','content':null,
  'tool_calls':[{'id':id,'type':'function','function':{'name':name,'arguments':jsonEncode(arguments)}}]};

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  final today=DateTime(2026,1,5);
  late MemoryLedgerStorage storage;
  late LedgerRepository repo;
  late LedgerProvider ledger;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage=MemoryLedgerStorage();
    repo=LedgerRepository(storage,clock:()=>today);
    ledger=LedgerProvider(repo,today:today);
    await ledger.init();
  });
  tearDown(() async { ledger.dispose(); await repo.close(); });

  Future<(Account,Account)> wallets() async {
    await repo.clearDemoData();
    final a=Account(name:'甲',type:AccountType.cash,balance:1000);
    final b=Account(name:'乙',type:AccountType.bankCard,balance:500);
    await repo.saveAccount(a); await repo.saveAccount(b);
    return (a,b);
  }
  LedgerTransaction entry(Account a,TransactionType type,double amount,{Account? to,Category? category,DateTime? date})=>
    LedgerTransaction(type:type,amount:amount,accountId:a.id,toAccountId:to?.id,
      categoryId:category?.id,occurredAt:date??today);
  Future<List<double>> balances(Account a, Account b) async =>
    [(await storage.getAccount(a.id))!.balance,(await storage.getAccount(b.id))!.balance];

  test('first launch, restart, selective clear and reseed preserve personal records',() async {
    expect(ledger.accounts.map((a)=>a.balance),[1842.50,3620.0,28450.0,520.0]);
    expect(ledger.categories.length,18);
    expect(ledger.categories.where((c)=>c.isFood).length,6);
    expect(ledger.transactions.length,28);
    expect(ledger.transactionsForSelectedDate.length,4);
    expect(ledger.dailySummary.foodExpense,70.5);
    expect(ledger.dailySummary.otherExpense,6);
    expect(ledger.goals.length,2);
    await repo.init();
    expect((await repo.snapshot()).transactions.length,28);
    final a=Account(name:'个人',type:AccountType.other,balance:100);
    final g=SavingsGoal(name:'个人目标',targetAmount:300,trackingMode:GoalTrackingMode.manual);
    await repo.saveAccount(a); await repo.saveGoal(g);
    final t=entry(a,TransactionType.expense,20);
    await repo.addTransaction(t);
    await ledger.clearDemoData();
    expect(ledger.accounts.single.balance,80);
    expect(ledger.transactions.single.id,t.id);
    expect(ledger.goals.single.id,g.id);
    expect(ledger.categories.length,18);
    expect(await storage.getMeta('demo_cleared'),'true');
    await repo.init();
    expect(await repo.getTotalBalance(),80);
    await ledger.reseedDemoData(); await ledger.reseedDemoData();
    expect(ledger.transactions.length,29);
    expect(ledger.goals.length,3);
    expect(ledger.accounts.length,5);
  });

  test('user activity referencing a seed wallet retains a valid account',() async {
    final wallet=ledger.accounts.first;
    final t=entry(wallet,TransactionType.income,45);
    await repo.addTransaction(t); await repo.clearDemoData();
    final a=(await repo.getAccounts()).single;
    expect(a.id,wallet.id); expect(a.isSeed,false); expect(a.balance,45);
    await repo.deleteTransaction(t.id); expect(await repo.getTotalBalance(),0);
  });

  test('reconcile expenses, income, transfers, edits, tombstones and invalid writes atomically',() async {
    final (a,b)=await wallets();
    final expense=entry(a,TransactionType.expense,12.35);
    final income=entry(b,TransactionType.income,7.80);
    final transfer=entry(a,TransactionType.transfer,100,to:b);
    await repo.addTransaction(expense); await repo.addTransaction(income); await repo.addTransaction(transfer);
    expect(await balances(a,b),[887.65,607.8]);
    await repo.updateTransaction(transfer.copyWith(accountId:b.id,toAccountId:a.id,amount:50));
    expect(await balances(a,b),[1037.65,457.8]);
    await repo.updateTransaction(transfer.copyWith(type:TransactionType.expense,accountId:b.id,toAccountId:null,amount:25));
    expect(await balances(a,b),[987.65,482.8]);
    await expectLater(repo.updateTransaction(transfer.copyWith(toAccountId:'missing')),throwsStateError);
    expect(await balances(a,b),[987.65,482.8]);
    expect((await storage.getTransaction(transfer.id))!.type,TransactionType.expense);
    await expectLater(repo.addTransaction(expense),throwsStateError);
    await repo.deleteTransaction(expense.id); await repo.deleteTransaction(expense.id);
    await repo.deleteTransaction(income.id); await repo.deleteTransaction(transfer.id);
    expect(await balances(a,b),[1000,500]);
    expect(await repo.searchTransactions(),isEmpty);
    expect((await storage.getTransactions(includeDeleted:true)).every((t)=>t.deletedAt!=null),isTrue);
    await Future.wait([for(var i=0;i<10;i++)repo.addTransaction(entry(a,TransactionType.expense,0.1))]);
    expect((await storage.getAccount(a.id))!.balance,999);
  });

  test('calendar and search split food, other and income and exclude transfers from spending',() async {
    final (a,b)=await wallets();
    final food=ledger.categories.firstWhere((c)=>c.name=='午餐');
    final other=ledger.categories.firstWhere((c)=>c.name=='交通出行');
    await repo.addTransaction(entry(a,TransactionType.expense,28,category:food).copyWith(merchant:'牛肉面'));
    await repo.addTransaction(entry(b,TransactionType.expense,6,category:other,date:today.add(const Duration(hours:1))));
    await repo.addTransaction(entry(a,TransactionType.income,30));
    await repo.addTransaction(entry(a,TransactionType.transfer,10,to:b));
    await repo.addTransaction(entry(a,TransactionType.expense,50,date:DateTime(2025,12,31,23,59)));
    await repo.addTransaction(entry(a,TransactionType.expense,11,date:DateTime(2026,1,1)));
    final d=await repo.getDailySummary(today);
    expect([d.foodExpense,d.otherExpense,d.totalExpense,d.totalIncome,d.transactionCount],[28,6,34,30,4]);
    final m=await repo.getMonthlySummary(2026,1);
    expect([m.dailyTotals[5],m.dailyTotals[1],m.maxDailyExpense,m.totalExpense],[34,11,34,45]);
    final annual=await repo.getAnnualMonthlyTotals(2026);
    expect(annual.length,12); expect(annual[1],45); expect(annual[12],0);
    final filtered=await repo.getTransactionsForMonth(2026,1,dayFilter:5);
    expect(filtered.length,4); expect(filtered.first.amount,6);
    expect((await repo.searchTransactions(query:'牛肉',categoryId:food.id,start:today,end:today)).single.amount,28);
    expect((await repo.searchTransactions(accountId:b.id,type:TransactionType.transfer)).single.toAccountId,b.id);
  });

  test('all goal tracking modes, progress and optional funding account',() async {
    final (a,b)=await wallets();
    final total=SavingsGoal(name:'总额',targetAmount:2000,trackingMode:GoalTrackingMode.totalBalance);
    final linked=SavingsGoal(name:'账户',targetAmount:1000,trackingMode:GoalTrackingMode.linkedAccount,linkedAccountId:b.id);
    final manual=SavingsGoal(name:'存款',targetAmount:100,trackingMode:GoalTrackingMode.manual);
    for(final g in [total,linked,manual]){await repo.saveGoal(g);}
    await ledger.depositToManualGoal(manual.id,25);
    expect(await repo.getTotalBalance(),1500);
    await ledger.depositToManualGoal(manual.id,25,fromAccountId:a.id);
    final saved=ledger.goals.firstWhere((g)=>g.id==manual.id);
    expect(ledger.goalCurrentAmount(saved),50);expect(ledger.goalProgress(saved),0.5);
    expect(await repo.computeGoalCurrentAmount(linked),500);
    expect(await repo.computeGoalCurrentAmount(total),1475);
    await expectLater(repo.depositToManualGoal(manual.id,10,fromAccountId:'missing'),throwsStateError);
    expect((await storage.getGoal(manual.id))!.currentManualAmount,50);
    await ledger.calibrateAccountBalance(b.id,400);
    expect(ledger.goalProgress(linked),0.4);
  });

  test('tool reads return JSON and each write waits for explicit confirmation',() async {
    final (a,_)=await wallets();
    await ledger.reload();
    final tools=LedgerToolExecutor(ledger,clock:()=>today);
    expect((await tools.executeReadOnly('list_accounts_and_categories',{}))['accounts'],hasLength(2));
    final add=tools.previewAction('1','add_transaction',{'type':'expense','amount':18,'account_name':'甲','category_name':'奶茶零食','merchant':'瑞幸'});
    expect(ledger.transactions,isEmpty);expect(await repo.getTotalBalance(),1500);
    await tools.executeConfirmedAction(add); await tools.executeConfirmedAction(add);
    final id=ledger.transactions.single.id;
    expect((await storage.getAccount(a.id))!.balance,982);
    final query=await tools.executeReadOnly('query_transactions',{'keyword':'瑞幸','start_date':'2026-01-05','end_date':'2026-01-05'});
    expect(jsonDecode(jsonEncode(query))['transactions'][0]['id'],id);
    expect((await tools.executeReadOnly('get_summary',{'period':'week'}))['foodExpense'],18);
    final update=tools.previewAction('2','update_transaction',{'transaction_id':id,'amount':25,'account_name':'乙'});
    expect(ledger.transactions.single.amount,18); await tools.executeConfirmedAction(update);
    expect(ledger.totalBalance,1475); expect((await storage.getAccount(a.id))!.balance,1000);
    final del=tools.previewAction('3','delete_transaction',{'transaction_id':id,'reason':'重复'});
    expect(ledger.transactions.single.amount,25);await tools.executeConfirmedAction(del);
    expect(ledger.transactions,isEmpty);expect(ledger.totalBalance,1500);
    final goal=SavingsGoal(name:'目标',targetAmount:100,trackingMode:GoalTrackingMode.manual);
    await ledger.saveGoal(goal);
    final adjust=tools.previewAction('4','update_savings_goal',{'goal_name':'目标','delta_amount':25,'new_target_amount':200});
    expect(ledger.goals.single.currentManualAmount,0);await tools.executeConfirmedAction(adjust);
    expect(ledger.goalProgress(ledger.goals.single),0.125);
    expect((await tools.executeReadOnly('get_wallet_overview',{}))['totalBalance'],1500);
  });

  test('multi-step chat returns read results and confirmation receipts; cancellation and double tap are safe',() async {
    final client=ScriptedAi();
    final chat=AiChatProvider(ledger,client:client);
    addTearDown(chat.dispose);
    final args={'type':'expense','account_name':'微信零钱','amount':10};
    client.replies.addAll([toolReply('r','list_accounts_and_categories',{}),toolReply('w','add_transaction',args),
      {'role':'assistant','content':'请确认执行。'}]);
    final before=ledger.totalBalance;
    await chat.sendMessage('记一笔十元支出');
    expect(jsonDecode(client.calls[1].last['content'] as String)['accounts'],hasLength(4));
    expect(client.calls.last.last['content'],'已生成操作确认卡，等待用户确认执行');
    var message=chat.messages.last;
    expect(message.isError,false);expect(ledger.totalBalance,before);
    final id=message.pendingActions.single.id;
    chat.cancelAction(message.id,id);await chat.confirmAction(message.id,id);
    expect(chat.messages.last.pendingActions.single.status,PendingToolActionStatus.cancelled);
    expect(ledger.totalBalance,before);
    client.replies.addAll([toolReply('w2','add_transaction',args),{'role':'assistant','content':'请确认执行。'}]);
    await chat.sendMessage('再记一次');message=chat.messages.last;
    await Future.wait([for(var i=0;i<2;i++)chat.confirmAction(message.id,message.pendingActions.single.id)]);
    expect(chat.messages.last.pendingActions.single.status,PendingToolActionStatus.confirmed);
    expect(ledger.totalBalance,before-10);
  });

  test('editing after preview invalidates the old confirmation card', () async {
    final tools = LedgerToolExecutor(ledger);
    final bill = ledger.transactionsForSelectedDate.first;
    final card = tools.previewAction('old', 'delete_transaction', {'transaction_id':bill.id});
    await ledger.updateTransaction(bill.copyWith(note:'已核对'));
    await expectLater(tools.executeConfirmedAction(card), throwsStateError);
    expect((await storage.getTransaction(bill.id))!.deletedAt, isNull);
  });

  test('conversation stops after six tool rounds and settings reload', () async {
    const settings = AiSettings(model:'local-model', systemPromptExtra:'简短回复');
    await ledger.saveAiSettings(settings);
    final next = LedgerProvider(repo, today:today);
    addTearDown(next.dispose);
    await next.init();
    expect(next.aiSettings.toJson(), settings.toJson());
    final client = ScriptedAi();
    final chat = AiChatProvider(next,client:client);
    addTearDown(chat.dispose);
    client.replies.addAll([for(var i=0;i<6;i++)toolReply('r$i','get_wallet_overview',{})]);
    await chat.sendMessage('查看钱包');
    expect(client.calls.length,6);
    expect(chat.isSending,false);
    expect(chat.messages.last.text,contains('上限'));
  });

  test('web store persists one coherent JSON snapshot and rolls back failed callbacks',() async {
    final web=WebLedgerStorage();await web.init();
    final a=Account(name:'网页钱包',type:AccountType.cash,balance:200);
    await web.putAccount(a);
    await expectLater(web.runInTransaction<void>((tx) async {
      await tx.putAccount(a.copyWith(balance:0));await tx.setMeta('bad','true');throw StateError('rollback');
    }),throwsStateError);
    await web.close();
    final reopened=WebLedgerStorage();await reopened.init();
    expect((await reopened.getAccount(a.id))!.balance,200);expect(await reopened.getMeta('bad'),isNull);
    expect((await reopened.exportAllAsJson())['accounts'],[a.toJson()]);
    await reopened.close();
  });

  test('OpenAI-compatible requests encode image parts, Chinese content and trailing slash',() async {
    final client=MockClient((request) async {
      expect(request.url.toString(),'https://example.test/v1/chat/completions');
      expect(request.headers['Authorization'],'Bearer test');
      final json=jsonDecode(utf8.decode(request.bodyBytes));
      expect(json['messages'][0]['content'][0]['text'],'小票');
      expect(json['messages'][0]['content'][1]['image_url']['url'],'data:image/png;base64,YQ==');
      return http.Response.bytes(utf8.encode(jsonEncode({'choices':[{'message':{'role':'assistant','content':'收到'}}]})),200);
    });
    final message=ChatMessage(role:'user',text:'小票',attachments:[ChatAttachment(fileName:'票.png',mimeType:'image/png',base64Data:'YQ==')]);
    final service=OpenAiAiService(client:client);
    final reply=await service.complete(const AiSettings(baseUrl:'https://example.test/v1/',apiKey:'test'),
      [OpenAiAiService.messageContent(message)]);
    expect(reply['content'],'收到'); client.close();
  });

  test('all default category and account icon keys resolve to distinct non-fallback icons',() {
    for (final c in DefaultCategories.all()) {
      expect(lumiIconForKey(c.iconKey), isNot(Icons.receipt_long_rounded), reason: 'category ${c.name}:${c.iconKey}');
    }
    for (final key in const ['wechat', 'alipay', 'credit_card', 'payments']) {
      expect(lumiIconForKey(key), isNot(Icons.receipt_long_rounded), reason: 'account $key');
    }
  });

  test('Overview and Calendar date selections synchronize bidirectionally',() async {
    SharedPreferences.setMockInitialValues({});
    final ledger = LedgerProvider(LedgerRepository(MemoryLedgerStorage()));
    await ledger.init();
    final target = DateTime(2026, 11, 18);
    ledger.selectDate(target);
    expect(ledger.calendarMonth, DateTime(2026, 11));
    expect(ledger.selectedCalendarDay, 18);

    ledger.selectCalendarDay(5);
    expect(ledger.selectedDate, DateTime(2026, 11, 5));
  });

  test('empty API key returns friendly guidance instead of throwing HTTP 401',() async {
    SharedPreferences.setMockInitialValues({});
    final ledger = LedgerProvider(LedgerRepository(MemoryLedgerStorage()));
    await ledger.init();
    final chat = AiChatProvider(ledger);
    addTearDown(chat.dispose);
    await chat.sendMessage('中午吃面 25 元');
    expect(chat.messages.last.isError, false);
    expect(chat.messages.last.text, contains('还没有配置 AI 接口密钥'));
  });
}
