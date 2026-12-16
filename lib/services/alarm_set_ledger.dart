import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Which installed alarms still match the set file that last wrote them.
class AlarmSetLedgerStore {
  static const _key = 'alarm_set_ledger';

  static Future<Map<String, String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    return decoded.map((key, value) => MapEntry(key.toString(), value.toString()));
  }

  static Future<void> save(Map<String, String> ledger) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(ledger));
  }
}
