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
  });

  bool get isDirect => mode == 'direct';
  bool get isSrt => protocol == 'srt';

  /// 실제 송출에 쓸 URL
  String get publishUrl {
    if (isSrt) {
      if (srtUrl != null && srtUrl!.isNotEmpty) {
        return _ensureSrtCallerMode(srtUrl!);
      }
      final sid = streamid ?? 'publish:liveu';
      // mode=caller: HaishinKit SRT 호출 모드 명시
      return 'srt://$host:$port?streamid=$sid&latency=$latencyMs&mode=caller';
    }
    if (rtmpUrl != null && rtmpUrl!.isNotEmpty) return rtmpUrl!;
    final p = path ?? 'vidiu';
    return 'rtmp://$host:$port/$p';
  }

  static String _ensureSrtCallerMode(String url) {
    if (url.contains('mode=')) return url;
    return url.contains('?') ? '$url&mode=caller' : '$url?mode=caller';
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
      );
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode(toJson());
}
