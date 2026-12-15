import 'dart:convert';

import 'device_presets.dart';

/// LTE-NDI-Bridge 와 공유하는 QR JSON 스키마 v1 (+ 기기·티켓 확장)
class ConnectPayload {
  static const schemaVersion = 1;
  static const appId = 'lte-cam-sender';

  final int v;
  final String app;
  final String mode; // direct | relay
  final String protocol; // srt | rtmp
  final String host;
  final int port;
  final String? streamid;
  final String? path;
  final String? srtUrl;
  final String? rtmpUrl;
  final int latencyMs;
  final int recommendedBitrateKbps;
  final String? note;
  final String? hostLan;
  final String? hostTailscale;
  /// 유니버설 기기 (LiveU / LiveU Plus / VidiU Go / YoloBox Pro / Custom)
  final String? deviceType;
  final String? deviceLabel;
  final String? ndiName;
  final String? connectionId;
  /// Relay: 장기 토큰 대신 단기 티켓
  final String? ticketId;
  final String? redeemBaseUrl;
  final int? ticketExpiresAtMs;

  const ConnectPayload({
    required this.v,
    required this.app,
    required this.mode,
    required this.protocol,
    required this.host,
    required this.port,
    this.streamid,
    this.path,
    this.srtUrl,
    this.rtmpUrl,
    required this.latencyMs,
    required this.recommendedBitrateKbps,
    this.note,
    this.hostLan,
    this.hostTailscale,
    this.deviceType,
    this.deviceLabel,
    this.ndiName,
    this.connectionId,
    this.ticketId,
    this.redeemBaseUrl,
    this.ticketExpiresAtMs,
  });

  bool get needsTicketRedeem =>
      mode == 'relay' &&
      ticketId != null &&
      ticketId!.trim().isNotEmpty &&
      redeemBaseUrl != null &&
      redeemBaseUrl!.trim().isNotEmpty;

  bool get isDirect => mode == 'direct';
  bool get isSrt => protocol == 'srt';

  String get displayDeviceLabel {
    if (deviceLabel != null && deviceLabel!.trim().isNotEmpty) {
      return deviceLabel!.trim();
    }
    return presetById(deviceType).label;
  }

  /// Hyper-V Default Switch(172.31)만 아이폰 Wi‑Fi에서 거의 도달 불가.
  /// 172.16–30 은 맥북/호텔 Wi‑Fi에 흔하므로 여기서 바꾸면 안 됨
  /// (바꾸면 Tailscale 100.x 로 떨어져 MediaMTX와 어긋남).
  static bool isLikelyUnreachableLan(String ip) {
    return ip.startsWith('172.31.');
  }

  static bool _isTailscaleOrCgnat(String ip) => ip.startsWith('100.');

  String get effectiveHost {
    if (!isDirect) return host;
    if (!isLikelyUnreachableLan(host)) return host;
    // Hyper-V host → hosts.lan(192.168/10 등)만 우선. Tailscale로 함부로 바꾸지 않음.
    final lan = hostLan?.trim();
    if (lan != null &&
        lan.isNotEmpty &&
        lan != host &&
        !isLikelyUnreachableLan(lan) &&
        !_isTailscaleOrCgnat(lan)) {
      return lan;
    }
    // lan 후보가 없을 때만 Tailscale
    final ts = hostTailscale?.trim();
    if (ts != null && ts.isNotEmpty) return ts;
    return host;
  }

  String get publishUrl {
    final h = effectiveHost;
    if (isSrt) {
      if (srtUrl != null && srtUrl!.isNotEmpty) {
        return _rewriteSrtHost(_ensureSrtCallerMode(srtUrl!), h);
      }
      final sid = streamid ?? 'publish:liveu';
      return 'srt://$h:$port?streamid=$sid&latency=$latencyMs&mode=caller';
    }
    if (rtmpUrl != null && rtmpUrl!.isNotEmpty) {
      return _rewriteRtmpHost(rtmpUrl!, h);
    }
    final p = path ?? 'vidiu';
    return 'rtmp://$h:$port/$p';
  }

  /// 티켓 교환 후 URL이 채워진 복사본
  ConnectPayload withRedeemed({
    String? srtUrl,
    String? rtmpUrl,
    String? streamid,
    String? path,
  }) {
    return ConnectPayload(
      v: v,
      app: app,
      mode: mode,
      protocol: protocol,
      host: host,
      port: port,
      streamid: streamid ?? this.streamid,
      path: path ?? this.path,
      srtUrl: srtUrl ?? this.srtUrl,
      rtmpUrl: rtmpUrl ?? this.rtmpUrl,
      latencyMs: latencyMs,
      recommendedBitrateKbps: recommendedBitrateKbps,
      note: note,
      hostLan: hostLan,
      hostTailscale: hostTailscale,
      deviceType: deviceType,
      deviceLabel: deviceLabel,
      ndiName: ndiName,
      connectionId: connectionId,
      ticketId: ticketId,
      redeemBaseUrl: redeemBaseUrl,
      ticketExpiresAtMs: ticketExpiresAtMs,
    );
  }

  static String _ensureSrtCallerMode(String url) {
    if (url.contains('mode=')) return url;
    return url.contains('?') ? '$url&mode=caller' : '$url?mode=caller';
  }

  static String _rewriteSrtHost(String url, String host) {
    final u = Uri.tryParse(url);
    if (u == null || !u.hasScheme) return url;
    return u.replace(host: host).toString();
  }

  static String _rewriteRtmpHost(String url, String host) {
    final u = Uri.tryParse(url);
    if (u == null || !u.hasScheme) return url;
    return u.replace(host: host).toString();
  }

  Map<String, dynamic> toJson() => {
        'v': v,
        'app': app,
        'mode': mode,
        'protocol': protocol,
        'host': host,
        'port': port,
        if (streamid != null) 'streamid': streamid,
        if (path != null) 'path': path,
        if (srtUrl != null) 'srtUrl': srtUrl,
        if (rtmpUrl != null) 'rtmpUrl': rtmpUrl,
        'latencyMs': latencyMs,
        'recommendedBitrateKbps': recommendedBitrateKbps,
        if (note != null) 'note': note,
        if (hostLan != null || hostTailscale != null)
          'hosts': {
            if (hostLan != null) 'lan': hostLan,
            if (hostTailscale != null) 'tailscale': hostTailscale,
          },
        if (deviceType != null) 'deviceType': deviceType,
        if (deviceLabel != null) 'deviceLabel': deviceLabel,
        if (ndiName != null) 'ndiName': ndiName,
        if (connectionId != null) 'connectionId': connectionId,
        if (ticketId != null) 'ticketId': ticketId,
        if (redeemBaseUrl != null) 'redeemBaseUrl': redeemBaseUrl,
        if (ticketExpiresAtMs != null) 'ticketExpiresAtMs': ticketExpiresAtMs,
      };

  static ConnectPayload? tryParse(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['v'] != schemaVersion || j['app'] != appId) return null;
      final host = j['host'] as String?;
      final port = j['port'];
      final protocol = j['protocol'] as String?;
      final mode = j['mode'] as String?;
      if (host == null || port == null || protocol == null || mode == null) {
        return null;
      }
      final hosts = j['hosts'];
      String? lan;
      String? ts;
      if (hosts is Map) {
        lan = hosts['lan'] as String?;
        ts = hosts['tailscale'] as String?;
      }
      return ConnectPayload(
        v: schemaVersion,
        app: appId,
        mode: mode,
        protocol: protocol,
        host: host,
        port: port is int ? port : int.parse('$port'),
        streamid: j['streamid'] as String?,
        path: j['path'] as String?,
        srtUrl: j['srtUrl'] as String?,
        rtmpUrl: j['rtmpUrl'] as String?,
        latencyMs: (j['latencyMs'] as num?)?.toInt() ?? 500,
        recommendedBitrateKbps:
            (j['recommendedBitrateKbps'] as num?)?.toInt() ?? 4000,
        note: j['note'] as String?,
        hostLan: lan,
        hostTailscale: ts,
        deviceType: j['deviceType'] as String?,
        deviceLabel: j['deviceLabel'] as String?,
        ndiName: j['ndiName'] as String?,
        connectionId: j['connectionId'] as String?,
        ticketId: j['ticketId'] as String?,
        redeemBaseUrl: j['redeemBaseUrl'] as String?,
        ticketExpiresAtMs: (j['ticketExpiresAtMs'] as num?)?.toInt(),
      );
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode(toJson());

  ConnectPayload copyWith({
    String? deviceType,
    String? deviceLabel,
    String? ndiName,
    String? protocol,
    String? path,
    String? streamid,
    String? srtUrl,
    String? rtmpUrl,
    int? recommendedBitrateKbps,
  }) {
    return ConnectPayload(
      v: v,
      app: app,
      mode: mode,
      protocol: protocol ?? this.protocol,
      host: host,
      port: port,
      streamid: streamid ?? this.streamid,
      path: path ?? this.path,
      srtUrl: srtUrl ?? this.srtUrl,
      rtmpUrl: rtmpUrl ?? this.rtmpUrl,
      latencyMs: latencyMs,
      recommendedBitrateKbps:
          recommendedBitrateKbps ?? this.recommendedBitrateKbps,
      note: note,
      hostLan: hostLan,
      hostTailscale: hostTailscale,
      deviceType: deviceType ?? this.deviceType,
      deviceLabel: deviceLabel ?? this.deviceLabel,
      ndiName: ndiName ?? this.ndiName,
      connectionId: connectionId,
      ticketId: ticketId,
      redeemBaseUrl: redeemBaseUrl,
      ticketExpiresAtMs: ticketExpiresAtMs,
    );
  }
}
