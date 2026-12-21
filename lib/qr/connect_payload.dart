import 'dart:convert';

import 'device_presets.dart';

/// LTE-NDI-Bridge 와 공유하는 QR JSON 스키마 v1 (+ 기기 확장 필드)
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
  });

  bool get isDirect => mode == 'direct';
  bool get isSrt => protocol == 'srt';

  /// 내부망(LAN)은 제품에서 지원·권장하지 않음 — 같은 망이면 NDI.
  static const lanUnsupportedKo =
      '내부망(같은 Wi‑Fi/LAN)은 지원·권장하지 않습니다. 같은 망이면 NDI를 쓰세요. Bridge/Cam은 외부 LTE·5G·외부 네트워크 전용입니다.';

  /// 사설 LAN / CGNAT / Tailscale — 외부 LTE 릴레이 호스트가 아님
  static bool isPrivateOrLocalHost(String ip) {
    final h = ip.trim().toLowerCase();
    if (h.isEmpty || h == 'localhost' || h == '127.0.0.1') return true;
    if (h.startsWith('192.168.') || h.startsWith('10.')) return true;
    if (RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(h)) return true;
    if (h.startsWith('100.')) return true; // Tailscale / CGNAT
    return false;
  }

  /// Direct 모드이거나 사설 호스트면 외부 전용 정책에 맞지 않음
  static bool isUnsupportedLanTarget(ConnectPayload p) {
    if (p.isDirect) return true;
    return isPrivateOrLocalHost(p.host);
  }

  /// 외부 LTE cleartext RTMP는 셀룰러에서 opened→EOF — Relay는 SRT만
  static const relayRtmpUnsupportedKo =
      '외부 Relay는 SRT(UDP 8890)만 지원합니다. Bridge에서 최신 SRT QR을 다시 스캔하세요. (셀룰러 RTMP는 연결이 바로 끊깁니다)';

  static bool isUnsupportedRelayRtmp(ConnectPayload p) {
    if (p.isDirect) return false;
    return !p.isSrt;
  }

  /// Bridge가 토큰 없이 만든 자리표시자 Relay (연결 불가)
  static bool hasPlaceholderRelayAuth(ConnectPayload p) {
    if (p.isDirect) return false;
    final blob =
        '${p.path ?? ''}|${p.streamid ?? ''}|${p.rtmpUrl ?? ''}|${p.srtUrl ?? ''}|${p.publishUrl}';
    if (RegExp(r'(^|[/:?=|_])TENANT([/:?=|_]|$)').hasMatch(blob) ||
        RegExp(r'(^|[/:?=|_])TOKEN([/:?=|_]|$)').hasMatch(blob) ||
        blob.contains('/TENANT/') ||
        blob.contains(':TENANT:') ||
        blob.contains('pass=TOKEN') ||
        blob.contains('user=TENANT')) {
      return true;
    }
    // RTMP만 user/pass 쿼리 검사. SRT는 streamid(위 blob)에 인증이 있음.
    if (p.isSrt) {
      final sid = p.streamid ?? '';
      // publish:live/<tenant>/<path>:<user>:<pass> → 콜론 3개(파트 4)
      if (sid.isEmpty || ':'.allMatches(sid).length < 3) {
        return true;
      }
      return false;
    }
    final url = p.rtmpUrl ?? p.publishUrl;
    final u = Uri.tryParse(url);
    if (u != null) {
      final user = u.queryParameters['user'] ?? '';
      final pass = u.queryParameters['pass'] ?? '';
      final relayPath = (p.path ?? '').startsWith('live/') || url.contains('/live/');
      if (relayPath && (user.isEmpty || pass.isEmpty || user == 'TENANT' || pass == 'TOKEN')) {
        return true;
      }
    }
    return false;
  }

  /// 외부 LTE 전용 — Direct/LAN 폴백 없음
  ConnectPayload? directFallbackFromHosts() => null;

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
      // MediaMTX/libsrt는 streamid를 URL-decode하지 않음.
      // Uri.toString()/encodeComponent 로 %3A·%2F 가 들어가면 서버가 invalid stream ID 로 거절한다.
      final sid = rawSrtStreamId;
      return 'srt://$h:$port?streamid=$sid&latency=$latencyMs&mode=caller';
    }
    if (rtmpUrl != null && rtmpUrl!.isNotEmpty) {
      return _rewriteRtmpHost(rtmpUrl!, h);
    }
    final p = path ?? 'vidiu';
    return 'rtmp://$h:$port/$p';
  }

  /// 디코드된 SRT streamid (콜론·슬래시 유지)
  String get rawSrtStreamId {
    final direct = streamid?.trim();
    if (direct != null && direct.isNotEmpty) {
      return direct.contains('%') ? Uri.decodeComponent(direct) : direct;
    }
    final fromUrl = srtUrl?.trim();
    if (fromUrl != null && fromUrl.isNotEmpty) {
      final u = Uri.tryParse(fromUrl);
      final sid = u?.queryParameters['streamid']?.trim();
      if (sid != null && sid.isNotEmpty) return sid;
    }
    return 'publish:liveu';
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
    );
  }
}
