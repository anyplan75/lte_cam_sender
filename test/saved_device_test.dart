import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/qr/connect_payload.dart';
import 'package:lte_cam_sender/services/saved_device.dart';
import 'package:lte_cam_sender/ui/settings_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lte_cam_sender/services/profile_store.dart';

ConnectPayload _payload({
  String host = '192.168.1.10',
  int port = 8890,
  String mode = 'direct',
  String? streamid = 'publish:liveu',
  int bitrate = 2500,
}) {
  return ConnectPayload(
    v: 1,
    app: ConnectPayload.appId,
    mode: mode,
    protocol: 'srt',
    host: host,
    port: port,
    streamid: streamid,
    latencyMs: 500,
    recommendedBitrateKbps: bitrate,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SavedDevice identity ignores display name', () {
    final a = _payload();
    final b = _payload();
    expect(SavedDevice.identityOf(a), SavedDevice.identityOf(b));
    // deviceType 없으면 Custom 라벨
    expect(SavedDevice.defaultNameFor(a), 'Custom · Direct 192.168.1.10');
  });

  test('제품 기본값 적용 · LTE 안정으로 낮출 수 있음', () {
    final s = LiveSettings.fromPayload(_payload(bitrate: 4000));
    // deviceType 없음 → Custom bridgeDefaults(720p) + 추천 4000
    expect(s.height, 720);
    expect(s.abr, isTrue);
    expect(s.bitrateKbps, 4000);
    s.applyPreset(QualityPreset.lteStable);
    expect(s.preset, QualityPreset.lteStable);
    expect(s.height, 480);
    expect(s.bitrateKbps, lessThanOrEqualTo(1500));
  });

  test('ProfileStore upsert select rename delete', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ProfileStore();

    final d1 = await store.upsertFromPayload(_payload(), name: '본당');
    expect(d1.name, '본당');
    expect((await store.listDevices()).length, 1);

    final d2 = await store.upsertFromPayload(
      _payload(host: '10.0.0.2'),
      name: '야외',
    );
    expect((await store.listDevices()).length, 2);

    // same host/path updates in place
    await store.upsertFromPayload(_payload(), name: '본당-맥');
    final all = await store.listDevices();
    expect(all.length, 2);
    expect(all.any((d) => d.name == '본당-맥'), isTrue);

    await store.select(d2.id);
    expect((await store.selectedDevice())?.id, d2.id);

    await store.rename(d2.id, '야외중계');
    expect((await store.listDevices()).firstWhere((d) => d.id == d2.id).name, '야외중계');

    await store.delete(d2.id);
    final left = await store.listDevices();
    expect(left.length, 1);
    expect(left.first.id, d1.id);
  });
}
