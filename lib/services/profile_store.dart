import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../qr/connect_payload.dart';
import 'saved_device.dart';

/// 저장된 브리지 기기 목록 + 마지막 선택.
class ProfileStore {
  static const _keyDevices = 'saved_devices_v1';
  static const _keySelectedId = 'selected_device_id';
  static const _keyLast = 'last_connect_json'; // 구버전 호환

  Future<List<SavedDevice>> listDevices() async {
    final prefs = await SharedPreferences.getInstance();
    await _migrateLastIfNeeded(prefs);
    final raw = prefs.getString(_keyDevices);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final out = <SavedDevice>[];
      for (final item in list) {
        if (item is! Map) continue;
        final d = SavedDevice.tryParse(Map<String, dynamic>.from(item));
        if (d == null) continue;
        // TENANT/TOKEN 자리표시자 Relay는 목록에 두지 않음
        if (ConnectPayload.hasPlaceholderRelayAuth(d.payload)) continue;
        out.add(d);
      }
      out.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      return out;
    } catch (_) {
      return [];
    }
  }

  /// 저장소에서 자리표시자 Relay 기기를 지웁니다.
  Future<void> purgePlaceholderRelays() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyDevices);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final kept = <SavedDevice>[];
      for (final item in list) {
        if (item is! Map) continue;
        final d = SavedDevice.tryParse(Map<String, dynamic>.from(item));
        if (d == null) continue;
        if (ConnectPayload.hasPlaceholderRelayAuth(d.payload)) continue;
        kept.add(d);
      }
      await _writeAll(prefs, kept);
      final selected = prefs.getString(_keySelectedId);
      if (selected != null && !kept.any((d) => d.id == selected)) {
        if (kept.isEmpty) {
          await prefs.remove(_keySelectedId);
          await prefs.remove(_keyLast);
        } else {
          await prefs.setString(_keySelectedId, kept.first.id);
          await prefs.setString(_keyLast, kept.first.payload.encode());
        }
      }
    } catch (_) {
      /* ignore */
    }
  }

  Future<SavedDevice?> selectedDevice() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_keySelectedId);
    final all = await listDevices();
    if (all.isEmpty) return null;
    if (id != null) {
      for (final d in all) {
        if (d.id == id) return d;
      }
    }
    return all.first;
  }

  /// QR/수동 연결 후 목록에 추가하거나 같은 대상이면 갱신.
  Future<SavedDevice> upsertFromPayload(
    ConnectPayload p, {
    String? name,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await _migrateLastIfNeeded(prefs);
    final all = await listDevices();
    final identity = SavedDevice.identityOf(p);
    final now = DateTime.now().millisecondsSinceEpoch;
    final idx = all.indexWhere((d) => SavedDevice.identityOf(d.payload) == identity);

    late SavedDevice device;
    if (idx >= 0) {
      final prev = all[idx];
      device = prev.copyWith(
        name: name?.trim().isNotEmpty == true ? name!.trim() : prev.name,
        payload: p,
        updatedAtMs: now,
      );
      all[idx] = device;
    } else {
      device = SavedDevice(
        id: 'dev_$now',
        name: (name?.trim().isNotEmpty == true)
            ? name!.trim()
            : SavedDevice.defaultNameFor(p),
        payload: p,
        updatedAtMs: now,
      );
      all.insert(0, device);
    }

    await _writeAll(prefs, all);
    await prefs.setString(_keySelectedId, device.id);
    await prefs.setString(_keyLast, p.encode());
    return device;
  }

  Future<void> select(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await listDevices();
    if (!all.any((d) => d.id == id)) return;
    await prefs.setString(_keySelectedId, id);
    final d = all.firstWhere((e) => e.id == id);
    await prefs.setString(_keyLast, d.payload.encode());
  }

  Future<void> rename(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final all = await listDevices();
    final idx = all.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    all[idx] = all[idx].copyWith(
      name: trimmed,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _writeAll(prefs, all);
  }

  Future<void> delete(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await listDevices();
    all.removeWhere((d) => d.id == id);
    await _writeAll(prefs, all);
    final selected = prefs.getString(_keySelectedId);
    if (selected == id) {
      if (all.isEmpty) {
        await prefs.remove(_keySelectedId);
        await prefs.remove(_keyLast);
      } else {
        await prefs.setString(_keySelectedId, all.first.id);
        await prefs.setString(_keyLast, all.first.payload.encode());
      }
    }
  }

  /// 구버전: 마지막 연결만 있을 때 목록으로 옮김.
  Future<void> _migrateLastIfNeeded(SharedPreferences prefs) async {
    final existing = prefs.getString(_keyDevices);
    if (existing != null && existing.isNotEmpty) return;
    final raw = prefs.getString(_keyLast);
    if (raw == null) return;
    final p = ConnectPayload.tryParse(raw);
    if (p == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final d = SavedDevice(
      id: 'dev_migrated_$now',
      name: SavedDevice.defaultNameFor(p),
      payload: p,
      updatedAtMs: now,
    );
    await _writeAll(prefs, [d]);
    await prefs.setString(_keySelectedId, d.id);
  }

  Future<void> _writeAll(SharedPreferences prefs, List<SavedDevice> all) async {
    final encoded = jsonEncode(all.map((d) => d.toJson()).toList());
    await prefs.setString(_keyDevices, encoded);
  }

  // —— 구 API 호환 ——
  Future<void> save(ConnectPayload p) async {
    await upsertFromPayload(p);
  }

  Future<ConnectPayload?> loadLast() async {
    final d = await selectedDevice();
    return d?.payload;
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyDevices);
    await prefs.remove(_keySelectedId);
    await prefs.remove(_keyLast);
  }
}
