import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/qr/device_presets.dart';
import 'package:lte_cam_sender/ui/settings_sheet.dart';
import 'package:lte_cam_sender/qr/connect_payload.dart';

void main() {
  test('회사별 제품 목록', () {
    expect(productsForCompany('liveu').map((p) => p.id), ['liveu', 'liveu-plus']);
    expect(productsForCompany('teradek').single.id, 'vidiu-go');
    expect(productsForCompany('yololiv').single.id, 'yolobox-pro');
    expect(companyIdForDevice('vidiu-go'), 'teradek');
  });

  test('제품 기본값·세팅 안내 존재', () {
    final p = productById('vidiu-go');
    expect(p.bridgeDefaults.protocol, 'rtmp');
    expect(p.bridgeDefaults.path, 'vidiu');
    expect(p.userFacingSetupGuide.steps, isNotEmpty);
    expect(p.userFacingSetupGuide.formatFull(), contains('RTMP'));
  });

  test('연결 시 LiveSettings에 제품 기본 해상도 적용', () {
    final payload = ConnectPayload(
      v: 1,
      app: ConnectPayload.appId,
      mode: 'direct',
      protocol: 'rtmp',
      host: '192.168.1.1',
      port: 1935,
      path: 'yolobox',
      latencyMs: 500,
      recommendedBitrateKbps: 4000,
      deviceType: 'yolobox-pro',
    );
    final s = LiveSettings.fromPayload(payload);
    expect(s.width, 1920);
    expect(s.height, 1080);
    expect(s.bitrateKbps, 4000);
  });
}
