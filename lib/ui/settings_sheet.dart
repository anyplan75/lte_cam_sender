import 'package:flutter/material.dart';

import '../qr/connect_payload.dart';
import '../qr/device_presets.dart';

/// 송출 품질 프리셋. 우선순위: 실시간 안정 > 단순함 > 화질.
enum QualityPreset {
  /// LTE용 최저 부하: 480p · 저비트레이트 · ABR
  lteStable,

  /// 현장 기본: 720p · 중간 비트레이트 · ABR
  balanced,

  /// 고화질: 1080p · 높은 비트레이트 (ABR 권장 유지)
  high,
}

extension QualityPresetX on QualityPreset {
  String get labelKo => switch (this) {
        QualityPreset.lteStable => 'LTE 안정 (480p)',
        QualityPreset.balanced => '균형 (720p)',
        QualityPreset.high => '고화질 (1080p)',
      };

  String get hintKo => switch (this) {
        QualityPreset.lteStable => '끊김 최소화 · 낮은 비트레이트',
        QualityPreset.balanced => '일반 LTE · 추천',
        QualityPreset.high => '와이파이·좋은 LTE용',
      };

  int get width => switch (this) {
        QualityPreset.lteStable => 854,
        QualityPreset.balanced => 1280,
        QualityPreset.high => 1920,
      };

  int get height => switch (this) {
        QualityPreset.lteStable => 480,
        QualityPreset.balanced => 720,
        QualityPreset.high => 1080,
      };

  int get fps => 30;

  int get bitrateKbps => switch (this) {
        QualityPreset.lteStable => 800,
        QualityPreset.balanced => 2500,
        QualityPreset.high => 5000,
      };
}

class LiveSettings {
  int width;
  int height;
  int fps;
  int bitrateKbps;
  String codec; // h264 | hevc
  String lens; // back | front | ultra | wide | tele
  bool aeAfLock;
  bool wbLock;
  bool showGuides;
  bool abr;
  QualityPreset preset;

  LiveSettings({
    required this.width,
    required this.height,
    required this.fps,
    required this.bitrateKbps,
    required this.codec,
    this.lens = 'back',
    this.aeAfLock = false,
    this.wbLock = false,
    this.showGuides = true,
    this.abr = true,
    this.preset = QualityPreset.lteStable,
  });

  /// QR/제품 연결 직후: 카탈로그 bridgeDefaults를 세션 기본으로 적용.
  /// 안정성 우선이므로 ABR은 켜 두고, 사용자는 설정에서 최저(LTE 안정)로 내릴 수 있음.
  factory LiveSettings.fromPayload(ConnectPayload p) {
    final product = productById(p.deviceType);
    final d = product.bridgeDefaults;
    final recommended = p.recommendedBitrateKbps > 0
        ? p.recommendedBitrateKbps
        : d.recommendedBitrateKbps;
    final QualityPreset preset;
    if (recommended <= 1200 || d.height <= 480) {
      preset = QualityPreset.lteStable;
    } else if (recommended >= 4500 || d.height >= 1080) {
      preset = QualityPreset.high;
    } else {
      preset = QualityPreset.balanced;
    }
    // 제품 기본 해상도·FPS·비트레이트를 우선 적용(오버라이드 가능)
    return LiveSettings(
      width: d.width,
      height: d.height,
      fps: d.fps,
      bitrateKbps: recommended.clamp(500, 10000),
      codec: 'h264',
      abr: true,
      preset: preset,
    );
  }

  void applyPreset(QualityPreset p) {
    preset = p;
    width = p.width;
    height = p.height;
    fps = p.fps;
    bitrateKbps = p.bitrateKbps;
    abr = true; // 안정성 우선: 프리셋 적용 시 ABR 켜기
  }

  QualityPreset detectPreset() {
    if (height <= 480) return QualityPreset.lteStable;
    if (height <= 720) return QualityPreset.balanced;
    return QualityPreset.high;
  }
}

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({super.key, required this.initial});
  final LiveSettings initial;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late LiveSettings s;

  @override
  void initState() {
    super.initState();
    s = LiveSettings(
      width: widget.initial.width,
      height: widget.initial.height,
      fps: widget.initial.fps,
      bitrateKbps: widget.initial.bitrateKbps,
      codec: widget.initial.codec,
      lens: widget.initial.lens,
      aeAfLock: widget.initial.aeAfLock,
      wbLock: widget.initial.wbLock,
      showGuides: widget.initial.showGuides,
      abr: widget.initial.abr,
      preset: widget.initial.preset,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('송출 설정', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            const Text(
              '우선: 끊김 없는 실시간 · 외부 LTE/5G Relay QR',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 12),
            _label('품질 프리셋'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in QualityPreset.values)
                  _chip(
                    p.labelKo,
                    s.preset == p && s.height == p.height,
                    () => setState(() => s.applyPreset(p)),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                s.preset.hintKo,
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
            _label('해상도 (수동)'),
            Wrap(spacing: 8, children: [
              _chip('480p', s.height == 480, () => setState(() {
                    s.width = 854;
                    s.height = 480;
                    s.preset = QualityPreset.lteStable;
                    if (s.bitrateKbps > 1500) s.bitrateKbps = 800;
                  })),
              _chip('720p', s.height == 720, () => setState(() {
                    s.width = 1280;
                    s.height = 720;
                    s.preset = QualityPreset.balanced;
                  })),
              _chip('1080p', s.height == 1080, () => setState(() {
                    s.width = 1920;
                    s.height = 1080;
                    s.preset = QualityPreset.high;
                  })),
            ]),
            _label('프레임'),
            Wrap(spacing: 8, children: [
              _chip('30', s.fps == 30, () => setState(() => s.fps = 30)),
              _chip('60', s.fps == 60, () => setState(() => s.fps = 60)),
            ]),
            _label('코덱'),
            Wrap(spacing: 8, children: [
              _chip('H.264', s.codec == 'h264', () => setState(() => s.codec = 'h264')),
              _chip('HEVC', s.codec == 'hevc', () => setState(() => s.codec = 'hevc')),
            ]),
            _label('비트레이트 ${s.bitrateKbps} kbps'),
            Slider(
              min: 500,
              max: 10000,
              divisions: 19,
              value: s.bitrateKbps.clamp(500, 10000).toDouble(),
              activeColor: const Color(0xFF3DD6C6),
              onChanged: (v) => setState(() => s.bitrateKbps = v.round()),
            ),
            SwitchListTile(
              title: const Text('자동 비트레이트(ABR)', style: TextStyle(color: Colors.white70)),
              subtitle: const Text('LTE에서 끊김 줄이기 — 기본 켜짐', style: TextStyle(color: Colors.white38, fontSize: 12)),
              value: s.abr,
              activeThumbColor: const Color(0xFF3DD6C6),
              onChanged: (v) => setState(() => s.abr = v),
            ),
            SwitchListTile(
              title: const Text('AE/AF 잠금', style: TextStyle(color: Colors.white70)),
              value: s.aeAfLock,
              onChanged: (v) => setState(() => s.aeAfLock = v),
            ),
            SwitchListTile(
              title: const Text('화이트밸런스 잠금', style: TextStyle(color: Colors.white70)),
              value: s.wbLock,
              onChanged: (v) => setState(() => s.wbLock = v),
            ),
            SwitchListTile(
              title: const Text('수평·삼분할 가이드', style: TextStyle(color: Colors.white70)),
              value: s.showGuides,
              onChanged: (v) => setState(() => s.showGuides = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3DD6C6), foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(context, s),
              child: const Text('적용'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Text(t, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      );

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: const Color(0xFF3DD6C6),
      labelStyle: TextStyle(color: selected ? Colors.black : Colors.white70),
      backgroundColor: const Color(0xFF1C2230),
    );
  }
}
