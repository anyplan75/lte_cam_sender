// Copyright (c) 2026 anyplan75. All rights reserved.
// Relay QR 티켓 → 송출 URL 교환. Direct는 호출하지 않음.

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../qr/connect_payload.dart';

class RedeemedPublish {
  RedeemedPublish({this.srtUrl, this.rtmpUrl, this.streamid, this.path});
  final String? srtUrl;
  final String? rtmpUrl;
  final String? streamid;
  final String? path;
}

class RelayTicketClient {
  /// ticketId가 있으면 redeem. 실패 시 null (Direct·레거시 URL 폴백은 호출측).
  static Future<RedeemedPublish?> redeem(ConnectPayload p) async {
    final ticketId = p.ticketId?.trim();
    final base = p.redeemBaseUrl?.trim();
    if (ticketId == null || ticketId.isEmpty || base == null || base.isEmpty) {
      return null;
    }
    final uri = Uri.parse(base.endsWith('/')
        ? '${base}v1/qr/redeem'
        : '$base/v1/qr/redeem');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'ticketId': ticketId}),
        )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    return RedeemedPublish(
      srtUrl: j['srtUrl'] as String?,
      rtmpUrl: j['rtmpUrl'] as String?,
      streamid: j['streamid'] as String?,
      path: j['path'] as String?,
    );
  }
}
