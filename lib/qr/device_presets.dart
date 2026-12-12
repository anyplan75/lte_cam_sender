/// 브리지와 공유하는 기기 프리셋 (LiveU / LiveU Plus / VidiU Go / YoloBox Pro / Custom).
class DevicePreset {
  final String id;
  final String label;
  final String protocol; // srt | rtmp
  final String path;
  final String ndiName;
  final int recommendedBitrateKbps;
  final bool editable;

  const DevicePreset({
    required this.id,
    required this.label,
    required this.protocol,
    required this.path,
    required this.ndiName,
    required this.recommendedBitrateKbps,
    this.editable = false,
  });
}

const kDevicePresets = <DevicePreset>[
  DevicePreset(
    id: 'liveu',
    label: 'LiveU',
    protocol: 'srt',
    path: 'liveu',
    ndiName: 'LIVEU-IN',
    recommendedBitrateKbps: 4000,
  ),
  DevicePreset(
    id: 'liveu-plus',
    label: 'LiveU Plus',
    protocol: 'srt',
    path: 'liveu-plus',
    ndiName: 'LIVEU-PLUS-IN',
    recommendedBitrateKbps: 6000,
  ),
  DevicePreset(
    id: 'vidiu-go',
    label: 'VidiU Go',
    protocol: 'rtmp',
    path: 'vidiu',
    ndiName: 'VIDIU-IN',
    recommendedBitrateKbps: 4000,
  ),
  DevicePreset(
    id: 'yolobox-pro',
    label: 'YoloBox Pro',
    protocol: 'rtmp',
    path: 'yolobox',
    ndiName: 'YOLOBOX-IN',
    recommendedBitrateKbps: 4500,
  ),
  DevicePreset(
    id: 'custom',
    label: 'Custom',
    protocol: 'srt',
    path: 'custom',
    ndiName: 'CUSTOM-IN',
    recommendedBitrateKbps: 4000,
    editable: true,
  ),
];

DevicePreset presetById(String? id) {
  for (final p in kDevicePresets) {
    if (p.id == id) return p;
  }
  return kDevicePresets.last;
}
