import 'dart:convert';

import '../qr/connect_payload.dart';

/// QR/수동으로 저장한 송출 대상(브리지 기기).
/// host·path/streamid·토큰(URL 안)·protocol·권장 비트레이트를 유지한다.
class SavedDevice {
  final String id;
  final String name;
  final ConnectPayload payload;
  final int updatedAtMs;

  const SavedDevice({
    required this.id,
    required this.name,
    required this.payload,
    required this.updatedAtMs,
  });

  String get subtitle {
    final p = payload;
    final pathOrSid = p.isSrt ? (p.streamid ?? '') : (p.path ?? '');
    final device = p.displayDeviceLabel;
    final tail = pathOrSid.isEmpty ? '' : ' · $pathOrSid';
    return '$device · ${p.protocol.toUpperCase()} ${p.host}:${p.port}$tail';
  }

  /// 같은 브리지 대상을 구분하는 키 (이름 변경해도 유지).
  static String identityOf(ConnectPayload p) {
    final pathOrSid = p.isSrt ? (p.streamid ?? '') : (p.path ?? '');
    final conn = p.connectionId ?? '';
    return '${p.mode}|${p.protocol}|${p.host}|${p.port}|$pathOrSid|$conn';
  }

  static String defaultNameFor(ConnectPayload p) {
    final mode = p.isDirect ? 'Direct' : 'Relay';
    return '${p.displayDeviceLabel} · $mode ${p.host}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'payload': payload.toJson(),
        'updatedAtMs': updatedAtMs,
      };

  static SavedDevice? tryParse(Map<String, dynamic> j) {
    try {
      final payloadRaw = j['payload'];
      final ConnectPayload? payload;
      if (payloadRaw is Map<String, dynamic>) {
        payload = ConnectPayload.tryParse(jsonEncode(payloadRaw));
      } else if (payloadRaw is String) {
        payload = ConnectPayload.tryParse(payloadRaw);
      } else {
        return null;
      }
      if (payload == null) return null;
      final id = (j['id'] as String?)?.trim();
      final name = (j['name'] as String?)?.trim();
      if (id == null || id.isEmpty || name == null || name.isEmpty) return null;
      return SavedDevice(
        id: id,
        name: name,
        payload: payload,
        updatedAtMs: (j['updatedAtMs'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  SavedDevice copyWith({
    String? name,
    ConnectPayload? payload,
    int? updatedAtMs,
  }) {
    return SavedDevice(
      id: id,
      name: name ?? this.name,
      payload: payload ?? this.payload,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}
