import 'dart:convert';

/// LTE-NDI-Bridge 와 공유하는 QR JSON 스키마 v1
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
  /// Direct QR의 대체 호스트 (브리지가 보낸 hosts)
  final String? hostLan;
  final String? hostTailscale;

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
  });

  bool get isDirect => mode == 'direct';
  bool get isSrt => protocol == 'srt';

  /// Hyper-V Default Switch 등 — 폰 Wi‑Fi에서 보통 안 닿음
  static bool isLikelyUnreachableLan(String ip) {
    final p = ip.split('.');
    if (p.length != 4) return false;
    if (ip.startsWith('172.31.')) return true;
    final a = int.tryParse(p[0]) ?? 0;
    final b = int.tryParse(p[1]) ?? 0;
    // 172.16–30 사설도 가상망일 때가 많음 → 192.168 대안이 있으면 피함
    if (a == 172 && b >= 16 && b <= 30) return true;
    return false;
  }

  /// 실제 송출 호스트 (QR host가 가상 LAN이면 hosts.lan 우선)
  String get effectiveHost {
    if (!isDirect) return host;
    if (!isLikelyUnreachableLan(host)) return host;
    final lan = hostLan?.trim();
    if (lan != null &&
        lan.isNotEmpty &&
        lan != host &&
        !isLikelyUnreachableLan(lan)) {
      return lan;
    }
    final ts = hostTailscale?.trim();
    if (ts != null && ts.isNotEmpty) return ts;
    return host;
  }

  /// 실제 송출에 쓸 URL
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
      );
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode(toJson());
}
