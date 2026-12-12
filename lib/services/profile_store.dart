import 'package:shared_preferences/shared_preferences.dart';

import '../qr/connect_payload.dart';

class ProfileStore {
  static const _keyLast = 'last_connect_json';

  Future<void> save(ConnectPayload p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLast, p.encode());
  }

  Future<ConnectPayload?> loadLast() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyLast);
    if (raw == null) return null;
    return ConnectPayload.tryParse(raw);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLast);
  }
}
