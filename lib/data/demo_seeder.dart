import 'dart:convert';
import 'models/models.dart';
import 'storage/ledger_storage.dart';

class DemoSeeder {
  DemoSeeder(this.storage,{DateTime Function()? clock}):clock=clock??DateTime.now;
  final LedgerStorage storage;
  final DateTime Function() clock;

  Future<void> clearDemoData() => storage.runInTransaction(clear);
  Future<void> reseedDemoData() => storage.runInTransaction((tx) async {
    await clear(tx);
    await populate(tx);
  });

  // Calibration supersedes all demo effects up to this point. Later edits
  // to demo entries must still be reversed when clearing the demo.
  static Future<void> markCalibration(LedgerStorageExecutor tx, String id) async {
    final effects = <String, double>{};
    for (final entry in await tx.getTransactions()) {
      if (entry.source == 'seed') _accumulate(effects, entry);
    }
    await tx.setMeta('demo_baseline_$id', (effects[id] ?? 0.0).toString());
  }

  static double adjustmentFor(
    Map<String, String> meta, Account account, Map<String, dynamic> opening,
    Map<String, double> effects,
  ) {
    final id = account.id;
    final effect = effects[id] ?? 0.0;
    if (account.isSeed) {
      return addMoney((opening[id] as num?)?.toDouble() ?? 0.0, effect);
    }
    // A v1.2.0 wallet already promoted by calibration has no baseline.
    final baseline = double.tryParse(meta['demo_baseline_$id'] ?? '') ??
        (opening.containsKey(id) ? effect : 0.0);
    return addMoney(effect, -baseline);
  }

  Future<void> clear(LedgerStorageExecutor tx) async {
    final entries=await tx.getTransactions(includeDeleted:true);
    final goals=await tx.getGoals(includeDeleted:true);
    final keep={
      for(final t in entries.where((t)=>t.source!='seed')) ...[t.accountId, ?t.toAccountId],
      for(final g in goals.where((g)=>!g.isSeed)) ?g.linkedAccountId,
    };
    final meta = await tx.metadata();
    final opening=jsonDecode(meta['demo_openings'] ?? '{}') as Map<String,dynamic>;
    final effects=<String,double>{};
    for(final t in entries.where((t)=>t.source=='seed' && t.deletedAt==null)){
      _accumulate(effects,t);
    }
    for(final a in await tx.getAccounts(includeDeleted:true)) {
      if (a.isSeed && !keep.contains(a.id)) continue;
      final adjustment = adjustmentFor(meta, a, opening, effects);
      if (meta.containsKey('demo_baseline_${a.id}')) {
        await tx.deleteMeta('demo_baseline_${a.id}');
      }
      if(a.isSeed || adjustment!=0){
        await tx.putAccount(a.copyWith(isSeed:false,balance:addMoney(a.balance,-adjustment),
          updatedAt:clock(),syncStatus:'local'));
      }
    }
    await tx.deleteSeedData();
    await tx.setMeta('demo_openings','{}');
    await tx.setMeta('demo_cleared','true');
    await tx.setMeta('seeded_v1','true');
  }

  static void _accumulate(Map<String,double> effects,LedgerTransaction t){
    effects[t.accountId]=addMoney(effects[t.accountId]??0,t.type==TransactionType.income?t.amount:-t.amount);
    if(t.type==TransactionType.transfer){
      final id=t.toAccountId!;
      effects[id]=addMoney(effects[id]??0,t.amount);
    }
  }

  Future<void> populate(LedgerStorageExecutor tx) async {
    final now=clock().toLocal();
    final accounts=[
      for(final (i,(name,type,balance,color,icon)) in const [
        ('微信零钱',AccountType.wechat,1842.50,0xff5d8f7b,'wechat'),
        ('支付宝',AccountType.alipay,3620.00,0xff587fa3,'alipay'),
        ('招商储蓄卡',AccountType.bankCard,28450.00,0xff53637f,'credit_card'),
        ('现金',AccountType.cash,520.00,0xffa88962,'payments'),
      ].indexed) Account(name:name,type:type,balance:balance,colorHex:color,iconKey:icon,sortOrder:i,
        isSeed:true,createdAt:now,updatedAt:now),
    ];
    for(final a in accounts){ await tx.putAccount(a); }
    final categories={for(final c in await tx.getCategories()) c.name:c.id};
    final effects=<String,double>{};
    // Day offset, hour, merchant, amount, category, payment account.
    for(final (days,hour,merchant,amount,category,account) in const [
      (0,8,'瑞幸冰美式',18.0,'奶茶零食',0),(0,12,'兰州牛肉面',28.0,'午餐',1),
      (0,17,'地铁通勤',6.0,'交通出行',1),(0,19,'晚间鲜果切',24.5,'餐饮',0),
      (1,9,'楼下包子铺',8.5,'早餐',0),(2,18,'盒马鲜生',86.8,'买菜生鲜',1),
      (3,12,'小杨生煎',32.0,'午餐',0),(4,16,'优衣库',149.0,'购物消费',2),
      (5,11,'Spotify',25.0,'数码订阅',2),(6,18,'社区电影院',48.0,'休闲娱乐',1),
      (7,9,'地铁月票',80.0,'交通出行',1),(8,8,'全家早餐',16.5,'早餐',0),
      (9,19,'海底捞',168.0,'晚餐',1),(10,14,'Claude 订阅',145.0,'数码订阅',2),
      (11,17,'永辉超市',73.6,'日用百货',0),(12,12,'沙县小吃',22.0,'午餐',3),
      (13,10,'工资到账',9800.0,'工资收入',2),(14,14,'钱包转入',500.0,'转账',2),
      (15,17,'喜茶',19.0,'奶茶零食',0),(16,11,'宽带月费',99.0,'数码订阅',1),
      (17,18,'川菜小馆',76.0,'晚餐',0),(18,9,'共享单车',3.5,'交通出行',1),
      (20,13,'社区药房',35.8,'医疗健康',2),(21,9,'市集鲜蔬',46.0,'买菜生鲜',3),
      (23,16,'水电缴费',128.6,'住房水电',1),(25,15,'周末羽毛球',40.0,'休闲娱乐',0),
      (27,13,'书店购书',59.0,'购物消费',2),(29,8,'豆浆油条',9.0,'早餐',3),
    ]){
      final type=category=='转账'?TransactionType.transfer:
        category=='工资收入'?TransactionType.income:TransactionType.expense;
      final t=LedgerTransaction(type:type,amount:amount,categoryId:categories[category],
        accountId:accounts[account].id,toAccountId:type==TransactionType.transfer?accounts.first.id:null,
        occurredAt:DateTime(now.year,now.month,now.day-days,hour),merchant:merchant,source:'seed',
        createdAt:now,updatedAt:now);
      await tx.putTransaction(t);
      _accumulate(effects,t);
    }
    await tx.setMeta('demo_openings',jsonEncode({
      for(final a in accounts) a.id:addMoney(a.balance,-(effects[a.id]??0)),
    }));
    await tx.putGoal(SavingsGoal(name:'年度攒钱计划',targetAmount:50000,
      trackingMode:GoalTrackingMode.totalBalance,isSeed:true,createdAt:now,updatedAt:now));
    await tx.putGoal(SavingsGoal(name:'川西旅行基金',targetAmount:5000,currentManualAmount:2350,
      trackingMode:GoalTrackingMode.manual,isSeed:true,iconKey:'landscape',createdAt:now,updatedAt:now));
    await tx.setMeta('demo_cleared','false');
    await tx.setMeta('seeded_v1','true');
  }
}
