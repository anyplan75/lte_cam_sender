// Copyright (c) 2026 anyplan75. All rights reserved.
// Relay·토큰이 섞일 수 있는 연결 JSON은 키체인/Keystore에 둡니다.

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecurePayloadStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _prefix = 'lte_cam_payload_';

  Future<void> write(String id, String json) async {
    try {
      await _storage.write(key: '$_prefix$id', value: json);
    } on MissingPluginException {
      /* 단위 테스트·미등록 플러그인 — prefs 요약만으로 동작 */
    } catch (_) {}
  }

  Future<String?> read(String id) async {
    try {
      return await _storage.read(key: '$_prefix$id');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> delete(String id) async {
    try {
      await _storage.delete(key: '$_prefix$id');
    } on MissingPluginException {
      /* ignore */
    } catch (_) {}
  }

  Future<void> writeLast(String json) async {
    await write('last', json);
  }

  Future<String?> readLast() async {
    return read('last');
  }
}
