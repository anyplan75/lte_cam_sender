import 'dart:async';

import 'package:flutter/services.dart';

/// 네이티브 RootEncoder(Android) / HaishinKit(iOS) 브리지
class NativeStreamer {
  static const _method = MethodChannel('com.anyplan.lte_cam_sender/stream');
  static const _events = EventChannel('com.anyplan.lte_cam_sender/stream_events');

  StreamSubscription<dynamic>? _sub;
  final _controller = StreamController<StreamerEvent>.broadcast();

  Stream<StreamerEvent> get events => _controller.stream;

  void listen() {
    _sub?.cancel();
    _sub = _events.receiveBroadcastStream().listen((raw) {
      if (raw is! Map) return;
      final map = Map<String, dynamic>.from(raw);
      _controller.add(StreamerEvent.fromMap(map));
    }, onError: (Object e) {
      _controller.add(StreamerEvent(
        kind: StreamerEventKind.error,
        message: e.toString(),
        code: _classifyError(e.toString()),
      ));
    });
  }

  Future<void> start({
    required String url,
    required String protocol,
    required int width,
    required int height,
    required int fps,
    required int bitrateKbps,
    required String codec, // h264 | hevc
    required bool muted,
  }) async {
    try {
      await _method.invokeMethod('start', {
        'url': url,
        'protocol': protocol,
        'width': width,
        'height': height,
        'fps': fps,
        'bitrateKbps': bitrateKbps,
        'codec': codec,
        'muted': muted,
      });
    } on PlatformException catch (e) {
      throw StreamerException(
        code: _classifyError('${e.code} ${e.message ?? ''}'),
        message: e.message ?? e.code,
      );
    }
  }

  Future<void> stop() async {
    try {
      await _method.invokeMethod('stop');
    } on PlatformException {
      // 이미 정지된 경우 무시
    }
  }

  Future<void> setMuted(bool muted) async {
    await _method.invokeMethod('setMuted', {'muted': muted});
  }

  Future<void> setBitrate(int kbps) async {
    await _method.invokeMethod('setBitrate', {'bitrateKbps': kbps});
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    await _controller.close();
  }

  static StreamFailCode classifyPublic(String msg) => _classifyError(msg);

  static StreamFailCode _classifyError(String msg) {
    final m = msg.toLowerCase();
    // 네이티브가 이미 코드 문자열을 넘긴 경우 우선
    if (m.contains('host_unreachable')) return StreamFailCode.hostUnreachable;
    if (m.contains('port_blocked')) return StreamFailCode.portBlocked;
    if (m.contains('stream_timeout')) return StreamFailCode.streamTimeout;
    if (m.contains('auth_failed')) return StreamFailCode.authFailed;
    if (m.contains('unreachable') || m.contains('no route') || m.contains('enotfound')) {
      return StreamFailCode.hostUnreachable;
    }
    if (m.contains('timed out') || m.contains('timeout')) {
      return StreamFailCode.streamTimeout;
    }
    if (m.contains('refused') || m.contains('blocked') || m.contains('econnrefused')) {
      return StreamFailCode.portBlocked;
    }
    if (m.contains('auth') || m.contains('401') || m.contains('forbidden')) {
      return StreamFailCode.authFailed;
    }
    return StreamFailCode.unknown;
  }
}

enum StreamFailCode {
  hostUnreachable,
  portBlocked,
  streamTimeout,
  authFailed,
  unknown,
}

extension StreamFailCodeKo on StreamFailCode {
  String get messageKo {
    switch (this) {
      case StreamFailCode.hostUnreachable:
        return '호스트에 닿지 않습니다. 같은 망·Tailscale·주소를 확인하세요.';
      case StreamFailCode.portBlocked:
        return '포트가 막혀 있습니다. 방화벽·포트포워딩을 확인하세요.';
      case StreamFailCode.streamTimeout:
        return '스트림 응답이 없습니다. 브리지 시작·경로를 확인하세요.';
      case StreamFailCode.authFailed:
        return '인증에 실패했습니다. 구독 토큰·테넌트를 확인하세요.';
      case StreamFailCode.unknown:
        return '연결에 실패했습니다.';
    }
  }
}

class StreamerException implements Exception {
  final StreamFailCode code;
  final String message;
  StreamerException({required this.code, required this.message});

  @override
  String toString() => message;
}

enum StreamerEventKind { stats, state, error }

class StreamerEvent {
  final StreamerEventKind kind;
  final String? message;
  final StreamFailCode? code;
  final double? bitrateMbps;
  final double? audioDb;
  final int? retransmit;
  final int? dropped;

  StreamerEvent({
    required this.kind,
    this.message,
    this.code,
    this.bitrateMbps,
    this.audioDb,
    this.retransmit,
    this.dropped,
  });

  factory StreamerEvent.fromMap(Map<String, dynamic> m) {
    final t = m['type'] as String? ?? 'stats';
    if (t == 'error') {
      return StreamerEvent(
        kind: StreamerEventKind.error,
        message: m['message'] as String?,
        code: NativeStreamer._classifyError('${m['code'] ?? ''} ${m['message'] ?? ''}'),
      );
    }
    if (t == 'state') {
      return StreamerEvent(kind: StreamerEventKind.state, message: m['state'] as String?);
    }
    return StreamerEvent(
      kind: StreamerEventKind.stats,
      bitrateMbps: (m['bitrateMbps'] as num?)?.toDouble(),
      audioDb: (m['audioDb'] as num?)?.toDouble(),
      retransmit: (m['retransmit'] as num?)?.toInt(),
      dropped: (m['dropped'] as num?)?.toInt(),
    );
  }
}
