import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'memory_ledger_storage.dart';

class WebLedgerStorage extends MemoryLedgerStorage {
  static const _key = 'lumi_ledger_v1';
  late SharedPreferences _prefs;
  @override
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(_key);
    if (saved != null) restore(jsonDecode(saved) as Map<String,dynamic>);
  }
  @override
  Future<void> persist(Map<String,dynamic> data) async {
    if (!await _prefs.setString(_key,jsonEncode(data))) {
      throw StateError('账本保存失败');
    }
  }
}
