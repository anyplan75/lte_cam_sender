import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../qr/connect_payload.dart';
import 'saved_device.dart';
import 'secure_payload_store.dart';

/// 저장된 브리지 기기 목록 + 마지막 선택.
/// 페이로드 본문은 키체인/Keystore(SecurePayloadStore)에 두고,
/// SharedPreferences에는 메타·티켓 없는 Direct 요약만 둡니다.
class ProfileStore {
  static const _keyDevices = 'saved_devices_v1';
  static const _keySelectedId = 'selected_device_id';
  static const _keyLast = 'last_connect_json'; // 구버전 호환
  final _secure = SecurePayloadStore();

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
        var d = SavedDevice.tryParse(Map<String, dynamic>.from(item));
        if (d == null) continue;
        final secured = await _secure.read(d.id);
        if (secured != null) {
          final p = ConnectPayload.tryParse(secured);
          if (p != null) d = d.copyWith(payload: p);
        }
        out.add(d);
      }
      out.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      return out;
    } catch (_) {
      return [];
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
    await _secure.write(device.id, p.encode());
    await _secure.writeLast(p.encode());
    // prefs 마지막 연결은 티켓·URL 자격 없는 요약만 (평문 최소화)
    await prefs.setString(_keyLast, _publicSummary(p).encode());
    return device;
  }

  ConnectPayload _publicSummary(ConnectPayload p) {
    return ConnectPayload(
      v: p.v,
      app: p.app,
      mode: p.mode,
      protocol: p.protocol,
      host: p.host,
      port: p.port,
      streamid: p.isDirect ? p.streamid : null,
      path: p.path,
      latencyMs: p.latencyMs,
      recommendedBitrateKbps: p.recommendedBitrateKbps,
      note: p.note,
      hostLan: p.hostLan,
      hostTailscale: p.hostTailscale,
      deviceType: p.deviceType,
      deviceLabel: p.deviceLabel,
      ndiName: p.ndiName,
      connectionId: p.connectionId,
      ticketId: p.ticketId,
      redeemBaseUrl: p.redeemBaseUrl,
      ticketExpiresAtMs: p.ticketExpiresAtMs,
    );
  }

  Future<void> select(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await listDevices();
    if (!all.any((d) => d.id == id)) return;
    await prefs.setString(_keySelectedId, id);
    final d = all.firstWhere((e) => e.id == id);
    await _secure.writeLast(d.payload.encode());
    await prefs.setString(_keyLast, _publicSummary(d.payload).encode());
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
        await _secure.writeLast(all.first.payload.encode());
        await prefs.setString(_keyLast, _publicSummary(all.first.payload).encode());
      }
    }
    await _secure.delete(id);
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
    // prefs에는 공개 요약만, 본문은 secure에 개별 저장
    final slim = <Map<String, dynamic>>[];
    for (final d in all) {
      await _secure.write(d.id, d.payload.encode());
      slim.add({
        'id': d.id,
        'name': d.name,
        'payload': _publicSummary(d.payload).toJson(),
        'updatedAtMs': d.updatedAtMs,
      });
    }
    await prefs.setString(_keyDevices, jsonEncode(slim));
  }

  // —— 구 API 호환 ——
  Future<void> save(ConnectPayload p) async {
    await upsertFromPayload(p);
  }

  Future<ConnectPayload?> loadLast() async {
    final secured = await _secure.readLast();
    if (secured != null) {
      final p = ConnectPayload.tryParse(secured);
      if (p != null) return p;
    }
    final d = await selectedDevice();
    return d?.payload;
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final all = await listDevices();
    for (final d in all) {
      await _secure.delete(d.id);
    }
    await prefs.remove(_keyDevices);
    await prefs.remove(_keySelectedId);
    await prefs.remove(_keyLast);
  }
}
