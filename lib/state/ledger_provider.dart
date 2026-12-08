import 'dart:convert';
import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/models/models.dart';
import '../data/repositories/ledger_repository.dart';
import '../data/repositories/ledger_snapshot.dart';

class LedgerProvider extends ChangeNotifier {
  LedgerProvider(this.repository,{DateTime? today}):
    _selectedDate=ledgerDay(today??DateTime.now()), _calendarMonth=ledgerDay(today??DateTime.now()) {
    _calendarMonth=DateTime(_selectedDate.year,_selectedDate.month);
    _derive();
  }
  final LedgerRepository repository;
  LedgerSnapshot _data=LedgerSnapshot();
  LedgerSnapshot get snapshot=>_data;
  DateTime _selectedDate,_calendarMonth;
  DateTime get selectedDate=>_selectedDate;
  DateTime get calendarMonth=>_calendarMonth;
  int? _selectedCalendarDay;
  int? get selectedCalendarDay=>_selectedCalendarDay;
  int _busy=0;
  bool get isLoading=>_busy>0;
  AiSettings _settings=const AiSettings();
  AiSettings get aiSettings=>_settings;
  List<Account> get accounts=>_data.accounts;
  List<Category> get categories=>_data.categories;
  List<SavingsGoal> get goals=>_data.goals;
  List<LedgerTransaction> get transactions=>_data.transactions;
  double get totalBalance=>_data.totalBalance;
  double goalCurrentAmount(SavingsGoal goal)=>_data.goalCurrentAmount(goal);
  double goalProgress(SavingsGoal goal)=>_data.goalProgress(goal);

  late DailySummary _daily;
  late MonthlySummary _monthly;
  late List<LedgerTransaction> _dayEntries,_monthEntries;
  DailySummary get dailySummary=>_daily;
  MonthlySummary get monthlySummary=>_monthly;
  List<LedgerTransaction> get transactionsForSelectedDate=>_dayEntries;
  List<LedgerTransaction> get monthlyTransactions=>_monthEntries;
  void _derive(){
    _dayEntries=List.unmodifiable(_data.forDate(_selectedDate));
    _daily=_data.summarize(_selectedDate,_dayEntries);
    _monthly=_data.monthly(_calendarMonth.year,_calendarMonth.month);
    _monthEntries=List.unmodifiable(_data.forMonth(_calendarMonth.year,_calendarMonth.month,dayFilter:_selectedCalendarDay));
  }
  void selectDate(DateTime date){
    _selectedDate=ledgerDay(date);
    _calendarMonth=DateTime(_selectedDate.year,_selectedDate.month);
    _selectedCalendarDay=_selectedDate.day;
    _derive(); notifyListeners();
  }
  void setCalendarMonth(DateTime month){
    _calendarMonth=DateTime(month.year,month.month);
    _selectedCalendarDay=null;
    _derive(); notifyListeners();
  }
  void selectCalendarDay(int? day){
    if(day!=null && (day<1 || day>DateTime(_calendarMonth.year,_calendarMonth.month+1,0).day)) throw RangeError.value(day);
    _selectedCalendarDay=day;
    if(day!=null) {
      _selectedDate=DateTime(_calendarMonth.year,_calendarMonth.month,day);
    }
    _derive(); notifyListeners();
  }

  Future<void> init()=>_write(() async {
    await repository.init();
    final prefs=await SharedPreferences.getInstance();
    final raw=prefs.getString('lumi_ai_settings');
    if(raw!=null) _settings=AiSettings.fromJson(jsonDecode(raw) as Map<String,dynamic>);
  });
  Future<void> reload()=>_write(() async {});
  Future<void> _write(Future<void> Function() operation) async {
    _busy++;
    notifyListeners();
    try {
      await operation();
      _data=await repository.snapshot();
      _derive();
    } finally { _busy--; notifyListeners(); }
  }

  Future<void> saveAiSettings(AiSettings settings) async {
    final prefs=await SharedPreferences.getInstance();
    if(!await prefs.setString('lumi_ai_settings',jsonEncode(settings.toJson()))) throw StateError('AI 设置保存失败');
    _settings=settings;
    notifyListeners();
  }
  Future<void> saveAccount(Account value)=>_write(()=>repository.saveAccount(value));
  Future<void> saveCategory(Category value)=>_write(()=>repository.saveCategory(value));
  Future<void> saveGoal(SavingsGoal value)=>_write(()=>repository.saveGoal(value));
  Future<void> deleteAccount(String id)=>_write(()=>repository.deleteAccount(id));
  Future<void> deleteCategory(String id)=>_write(()=>repository.deleteCategory(id));
  Future<void> deleteGoal(String id)=>_write(()=>repository.deleteGoal(id));
  Future<void> calibrateAccountBalance(String id,double balance)=>_write(()=>repository.calibrateAccountBalance(id,balance));
  Future<void> clearDemoData()=>_write(repository.clearDemoData);
  Future<void> reseedDemoData()=>_write(repository.reseedDemoData);
  Future<void> depositToManualGoal(String id,double amount,{String? fromAccountId})=>
    _write(()=>repository.depositToManualGoal(id,amount,fromAccountId:fromAccountId));
  Future<void> addTransaction(LedgerTransaction t,{String? actionId})=>_write(()=>repository.addTransaction(t,actionId:actionId));
  Future<void> updateTransaction(LedgerTransaction t,{String? actionId,DateTime? expectedUpdatedAt})=>
    _write(()=>repository.updateTransaction(t,actionId:actionId,expectedUpdatedAt:expectedUpdatedAt));
  Future<void> deleteTransaction(String id,{String? actionId,DateTime? expectedUpdatedAt})=>
    _write(()=>repository.deleteTransaction(id,actionId:actionId,expectedUpdatedAt:expectedUpdatedAt));
  Future<void> updateSavingsGoal(String id,{double? deltaAmount,double? newTargetAmount,String? actionId,DateTime? expectedUpdatedAt})=>
    _write(()=>repository.updateSavingsGoal(id,deltaAmount:deltaAmount,newTargetAmount:newTargetAmount,actionId:actionId,expectedUpdatedAt:expectedUpdatedAt));
}
