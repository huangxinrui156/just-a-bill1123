import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keep each endpoint and its credentials in one encrypted record.
class SettingsStore {
  static const ai = 'lumi_ai_settings';
  static const cloud = 'lumi_cloud_sync_settings';
  static const _secure = FlutterSecureStorage();

  static Future<Map<String, dynamic>?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(key);
    final encryptedValue = await _secure.read(key: key);
    final raw = encryptedValue ?? legacy;
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (legacy != null) {
      if (encryptedValue == null) {
        await _secure.write(key: key, value: raw);
        if (await _secure.read(key: key) != raw) {
          throw StateError('未能验证安全存储，已保留旧配置');
        }
      }
      await prefs.remove(key);
    }
    return data;
  }

  static Future<void> save(String key, Map<String, dynamic> data) async {
    await _secure.write(key: key, value: jsonEncode(data));
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(key)) await prefs.remove(key);
  }
}
