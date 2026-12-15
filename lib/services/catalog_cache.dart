// Copyright (c) 2026 anyplan75. All rights reserved.
// 원격 기기 카탈로그 캐시. 실패 시 번들 device_presets 폴백.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class CatalogCache {
  static const _keyJson = 'catalog_devices_cache_v1';
  static const _keyAt = 'catalog_devices_cache_at_v1';

  static Future<void> syncIfPossible(String? apiBase) async {
    final base = apiBase?.trim();
    if (base == null || base.isEmpty) return;
    try {
      final uri = Uri.parse(base.endsWith('/')
          ? '${base}v1/catalog/devices'
          : '$base/v1/catalog/devices');
      final res = await http.get(uri).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyJson, res.body);
      await prefs.setInt(_keyAt, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      /* 오프라인 — 번들 유지 */
    }
  }

  static Future<Map<String, dynamic>?> readCached() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyJson);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}
