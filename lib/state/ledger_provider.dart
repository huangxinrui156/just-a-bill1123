import 'dart:async';
import 'package:flutter/foundation.dart' hide Category;
import '../data/storage/settings_store.dart';
import '../data/models/models.dart';
import '../data/repositories/ledger_repository.dart';
import '../data/repositories/ledger_snapshot.dart';
import '../data/sync/cloud_sync_service.dart';

class LedgerProvider extends ChangeNotifier {
  LedgerProvider(this.repository,{DateTime? today, CloudSyncService? syncService}):
    _selectedDate=ledgerDay(today??DateTime.now()),
    _calendarMonth=ledgerDay(today??DateTime.now()),
    _syncService=syncService ?? CloudSyncService(repository.storage),
    _ownsSyncService=syncService == null {
    _calendarMonth=DateTime(_selectedDate.year,_selectedDate.month);
    _derive();
  }
  final LedgerRepository repository;
  final CloudSyncService _syncService;
  final bool _ownsSyncService;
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

  CloudSyncSettings _cloudSettings=const CloudSyncSettings();
  CloudSyncSettings get cloudSettings=>_cloudSettings;
  CloudSyncPhase _syncPhase=CloudSyncPhase.idle;
  CloudSyncPhase get syncPhase=>_syncPhase;
  DateTime? _lastSyncedAt;
  DateTime? get lastSyncedAt=>_lastSyncedAt;
  String? _lastSyncError;
  String? get lastSyncError=>_lastSyncError;
  int _pendingSyncOps=0;
  int get pendingSyncOpCount=>_pendingSyncOps;
  List<SyncConflictItem> _syncConflicts=const [];
  List<SyncConflictItem> get syncConflicts=>_syncConflicts;
  bool _syncInFlight=false;
  Timer? _autoSyncTimer;
  bool _syncRequested = false;
  bool _disposed = false;
  int _retrySeconds = 5;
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
    for (final key in [SettingsStore.ai, SettingsStore.cloud]) {
      try {
        final data = await SettingsStore.read(key);
        if (data == null) continue;
        if (key == SettingsStore.ai) {
          _settings = AiSettings.fromJson(data);
        } else {
          _cloudSettings = CloudSyncSettings.fromJson(data);
        }
      } catch (_) {
        // A locked keystore must not block access to the local ledger.
        _syncPhase = CloudSyncPhase.error;
        _lastSyncError = '无法读取安全配置，请解锁设备后重启应用';
      }
    }
    _lastSyncedAt=await _syncService.lastSyncedAt();
    _pendingSyncOps=await _syncService.pendingOpCount();
    _syncConflicts=List.unmodifiable(await _syncService.loadConflicts());
  }, triggerSync: false);
  Future<void> reload()=>_write(() async {}, triggerSync: false);
  Future<void> _write(Future<void> Function() operation, {bool triggerSync = true}) async {
    _busy++;
    notifyListeners();
    try {
      await operation();
      _data=await repository.snapshot();
      _pendingSyncOps=await _syncService.pendingOpCount();
      _derive();
    } finally { _busy--; notifyListeners(); }
    if (triggerSync) _scheduleAutoSync();
  }

  void _scheduleAutoSync() {
    if (_disposed || !_cloudSettings.isReady || !_cloudSettings.autoSync) return;
    if (_syncInFlight) {
      _syncRequested = true;
      return;
    }
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(const Duration(milliseconds: 1200), () {
      syncNow(silent: true);
    });
  }

  Future<void> saveAiSettings(AiSettings settings) async {
    await SettingsStore.save(SettingsStore.ai, settings.toJson());
    _settings=settings;
    notifyListeners();
  }

  Future<void> saveCloudSyncSettings(CloudSyncSettings settings) async {
    await SettingsStore.save(SettingsStore.cloud, settings.toJson());
    _cloudSettings=settings;
    if (!settings.enabled || !settings.autoSync) {
      _syncRequested = false;
      _autoSyncTimer?.cancel();
    }
    if (!settings.enabled) {
      _syncPhase=CloudSyncPhase.idle;
      _lastSyncError=null;
    }
    notifyListeners();
  }

  Future<CloudConnectionResult> testCloudConnection(CloudSyncSettings settings) =>
    _syncService.testConnection(settings);

  Future<CloudSyncOutcome> syncNow({bool silent = false}) async {
    if (_syncInFlight) {
      return CloudSyncOutcome(
        ok: false,
        serverSeq: 0,
        syncedAt: DateTime.now(),
        pendingCount: _pendingSyncOps,
        message: '正在同步中',
      );
    }
    if (!_cloudSettings.isReady) {
      return CloudSyncOutcome(
        ok: false,
        serverSeq: 0,
        syncedAt: DateTime.now(),
        pendingCount: _pendingSyncOps,
        message: '请先开启云同步并填写地址与密钥',
      );
    }
    _autoSyncTimer?.cancel();
    _syncInFlight = true;
    var retryOffline = false;
    _syncPhase = CloudSyncPhase.syncing;
    if (!silent) _lastSyncError = null;
    notifyListeners();
    try {
      final outcome = await _syncService.sync(_cloudSettings);
      if (_disposed) return outcome;
      retryOffline = outcome.offline;
      if (!retryOffline) _retrySeconds = 5;
      _pendingSyncOps = await _syncService.pendingOpCount();
      _syncConflicts = List.unmodifiable(await _syncService.loadConflicts());
      if (outcome.ok || outcome.hasConflicts) {
        _data = await repository.snapshot();
        _derive();
      }
      if (outcome.ok) {
        _lastSyncedAt = outcome.syncedAt;
        _lastSyncError = outcome.message;
        _syncPhase = CloudSyncPhase.success;
      } else {
        _syncPhase = outcome.offline ? CloudSyncPhase.offline : CloudSyncPhase.error;
        _lastSyncError = outcome.message;
      }
      return outcome;
    } catch (e) {
      _syncPhase = CloudSyncPhase.error;
      _lastSyncError = '同步异常：$e';
      return CloudSyncOutcome(
        ok: false,
        serverSeq: 0,
        syncedAt: DateTime.now(),
        pendingCount: _pendingSyncOps,
        message: _lastSyncError,
      );
    } finally {
      _syncInFlight = false;
      if (!_disposed) {
        if (retryOffline && _cloudSettings.isReady && _cloudSettings.autoSync) {
          _autoSyncTimer = Timer(Duration(seconds: _retrySeconds), () {
            syncNow(silent: true);
          });
          if (_retrySeconds < 160) _retrySeconds *= 2;
        } else if (_syncRequested) {
          _scheduleAutoSync();
        }
        _syncRequested = false;
        notifyListeners();
      }
    }
  }

  Future<void> retrySyncConflict(String opId) async {
    await _syncService.retryConflict(opId);
    _pendingSyncOps = await _syncService.pendingOpCount();
    _syncConflicts = List.unmodifiable(await _syncService.loadConflicts());
    notifyListeners();
    if (_cloudSettings.isReady) {
      await syncNow(silent: false);
    }
  }

  Future<void> dismissSyncConflict(String opId) async {
    await _syncService.dismissConflict(opId);
    _syncConflicts = List.unmodifiable(await _syncService.loadConflicts());
    if (_syncConflicts.isEmpty && _syncPhase == CloudSyncPhase.error) {
      _syncPhase = CloudSyncPhase.idle;
      _lastSyncError = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _autoSyncTimer?.cancel();
    if (_ownsSyncService) _syncService.dispose();
    super.dispose();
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
