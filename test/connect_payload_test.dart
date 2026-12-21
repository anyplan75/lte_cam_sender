import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/qr/connect_payload.dart';

void main() {
  test('Direct SRT QR JSON 파싱', () {
    const raw = '''
{
  "v": 1,
  "app": "lte-cam-sender",
  "mode": "direct",
  "protocol": "srt",
  "host": "192.168.10.20",
  "port": 8890,
  "streamid": "publish:liveu",
  "path": "liveu",
  "srtUrl": "srt://192.168.10.20:8890?streamid=publish:liveu&latency=500",
  "latencyMs": 500,
  "recommendedBitrateKbps": 4000,
  "note": "같은 망"
}
''';
    final p = ConnectPayload.tryParse(raw);
    expect(p, isNotNull);
    expect(p!.isDirect, isTrue);
    expect(p.isSrt, isTrue);
    expect(p.host, '192.168.10.20');
    expect(p.port, 8890);
    expect(p.publishUrl, contains('srt://192.168.10.20:8890'));
    expect(p.publishUrl, contains('publish:liveu'));
  });

  test('잘못된 app 거부', () {
    const raw = '{"v":1,"app":"other","mode":"direct","protocol":"srt","host":"1.1.1.1","port":8890}';
    expect(ConnectPayload.tryParse(raw), isNull);
  });

  test('Relay RTMP QR 파싱·외부 정책 거부', () {
    const raw = '''
{"v":1,"app":"lte-cam-sender","mode":"relay","protocol":"rtmp","host":"129.225.203.47","port":1935,
"path":"live/demo_user/vidiu","rtmpUrl":"rtmp://129.225.203.47:1935/live/demo_user/vidiu?user=demo_user&pass=x",
"latencyMs":500,"recommendedBitrateKbps":3500}
''';
    final p = ConnectPayload.tryParse(raw);
    expect(p, isNotNull);
    expect(p!.mode, 'relay');
    expect(p.publishUrl, startsWith('rtmp://'));
    expect(ConnectPayload.isUnsupportedRelayRtmp(p), isTrue);
  });

  test('Relay SRT QR 파싱·허용', () {
    const raw = '''
{"v":1,"app":"lte-cam-sender","mode":"relay","protocol":"srt","host":"129.225.203.47","port":8890,
"streamid":"publish:live/anyplan/iphone:anyplan:secret",
"path":"live/anyplan/iphone",
"srtUrl":"srt://129.225.203.47:8890?streamid=publish%3Alive%2Fanyplan%2Fiphone%3Aanyplan%3Asecret&latency=500",
"latencyMs":500,"recommendedBitrateKbps":1800}
''';
    final p = ConnectPayload.tryParse(raw)!;
    expect(p.isSrt, isTrue);
    expect(p.port, 8890);
    expect(p.publishUrl, contains('srt://'));
    expect(p.publishUrl, contains('8890'));
    expect(ConnectPayload.isUnsupportedRelayRtmp(p), isFalse);
    expect(ConnectPayload.hasPlaceholderRelayAuth(p), isFalse);
  });

  test('SRT publishUrl은 percent-encoded streamid 를 디코드해 원문으로 보냄', () {
    const raw = '''
{"v":1,"app":"lte-cam-sender","mode":"relay","protocol":"srt","host":"129.225.203.47","port":8890,
"streamid":"publish:live/anyplan/cam:anyplan:d66c7d51413c80949fa69aa41a12f41f",
"path":"live/anyplan/cam",
"srtUrl":"srt://129.225.203.47:8890?streamid=publish%3Alive%2Fanyplan%2Fcam%3Aanyplan%3Ad66c7d51413c80949fa69aa41a12f41f&latency=250",
"latencyMs":250,"recommendedBitrateKbps":1800}
''';
    final p = ConnectPayload.tryParse(raw)!;
    expect(p.publishUrl, isNot(contains('%3A')));
    expect(p.publishUrl, isNot(contains('%2F')));
    expect(
      p.publishUrl,
      'srt://129.225.203.47:8890?streamid=publish:live/anyplan/cam:anyplan:d66c7d51413c80949fa69aa41a12f41f&latency=250&mode=caller',
    );
    expect(p.rawSrtStreamId, 'publish:live/anyplan/cam:anyplan:d66c7d51413c80949fa69aa41a12f41f');
  });

  test('YoloBox Pro 기기 필드 파싱', () {
    const raw = '''
{
  "v": 1,
  "app": "lte-cam-sender",
  "mode": "direct",
  "protocol": "rtmp",
  "host": "192.168.10.20",
  "port": 1935,
  "path": "yolobox",
  "rtmpUrl": "rtmp://192.168.10.20:1935/yolobox",
  "latencyMs": 500,
  "recommendedBitrateKbps": 4500,
  "deviceType": "yolobox-pro",
  "deviceLabel": "YoloBox Pro",
  "ndiName": "YOLOBOX-IN"
}
''';
    final p = ConnectPayload.tryParse(raw)!;
    expect(p.deviceType, 'yolobox-pro');
    expect(p.displayDeviceLabel, 'YoloBox Pro');
    expect(p.ndiName, 'YOLOBOX-IN');
    expect(p.publishUrl, contains('yolobox'));
  });

  test('Hyper-V host falls back to hosts.lan', () {
    const raw = '''
{
  "v": 1,
  "app": "lte-cam-sender",
  "mode": "direct",
  "protocol": "srt",
  "host": "172.31.213.70",
  "port": 8890,
  "streamid": "publish:liveu",
  "srtUrl": "srt://172.31.213.70:8890?streamid=publish:liveu&latency=500",
  "latencyMs": 500,
  "recommendedBitrateKbps": 4000,
  "hosts": {"lan": "192.168.10.200", "tailscale": "100.113.203.66"}
}
''';
    final p = ConnectPayload.tryParse(raw)!;
    expect(p.effectiveHost, '192.168.10.200');
    expect(p.publishUrl, contains('192.168.10.200'));
    expect(p.publishUrl, contains('mode=caller'));
  });

  test('MacBook Wi-Fi 172.30 은 Tailscale로 바꾸지 않음', () {
    const raw = '''
{
  "v": 1,
  "app": "lte-cam-sender",
  "mode": "direct",
  "protocol": "rtmp",
  "host": "172.30.1.45",
  "port": 1935,
  "path": "iphone",
  "rtmpUrl": "rtmp://172.30.1.45:1935/iphone",
  "latencyMs": 500,
  "recommendedBitrateKbps": 1800,
  "hosts": {"lan": "172.30.1.45", "tailscale": "100.89.5.109"}
}
''';
    final p = ConnectPayload.tryParse(raw)!;
    expect(p.effectiveHost, '172.30.1.45');
    expect(p.publishUrl, 'rtmp://172.30.1.45:1935/iphone');
  });

  test('자리표시자 Relay TENANT/TOKEN 거부', () {
    const raw = '''
{"v":1,"app":"lte-cam-sender","mode":"relay","protocol":"rtmp",
 "host":"129.225.203.47","port":1935,"path":"live/TENANT/iphone",
 "rtmpUrl":"rtmp://129.225.203.47:1935/live/TENANT/iphone?user=TENANT&pass=TOKEN",
 "latencyMs":500,"recommendedBitrateKbps":1800}
''';
    final p = ConnectPayload.tryParse(raw)!;
    expect(ConnectPayload.hasPlaceholderRelayAuth(p), isTrue);
  });

  test('외부 전용 — Direct/LAN 폴백 없음', () {
    const raw = '''
{"v":1,"app":"lte-cam-sender","mode":"relay","protocol":"rtmp",
 "host":"129.225.203.47","port":1935,"path":"live/demo/iphone",
 "rtmpUrl":"rtmp://129.225.203.47:1935/live/demo/iphone?user=demo&pass=secret",
 "latencyMs":500,"recommendedBitrateKbps":1800,
 "hosts":{"lan":"192.168.10.59","tailscale":"100.64.193.121"}}
''';
    final p = ConnectPayload.tryParse(raw)!;
    expect(ConnectPayload.hasPlaceholderRelayAuth(p), isFalse);
    expect(p.directFallbackFromHosts(), isNull);
    expect(ConnectPayload.isUnsupportedLanTarget(p), isFalse);
  });

  test('Direct·사설 IP는 외부 전용 정책에서 거부', () {
    const directRaw = '''
{"v":1,"app":"lte-cam-sender","mode":"direct","protocol":"rtmp",
 "host":"192.168.10.59","port":1935,"path":"iphone",
 "rtmpUrl":"rtmp://192.168.10.59:1935/iphone",
 "latencyMs":500,"recommendedBitrateKbps":1800}
''';
    final d = ConnectPayload.tryParse(directRaw)!;
    expect(ConnectPayload.isUnsupportedLanTarget(d), isTrue);
    expect(ConnectPayload.isPrivateOrLocalHost('172.30.1.45'), isTrue);
    expect(ConnectPayload.isPrivateOrLocalHost('129.225.203.47'), isFalse);
  });
}
