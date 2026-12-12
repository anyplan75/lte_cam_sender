import 'package:flutter/material.dart';

import '../qr/connect_payload.dart';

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
  });

  factory LiveSettings.fromPayload(ConnectPayload p) {
    return LiveSettings(
      width: 1280,
      height: 720,
      fps: 30,
      bitrateKbps: p.recommendedBitrateKbps.clamp(1000, 10000),
      codec: 'h264',
    );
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
            const SizedBox(height: 12),
            _label('해상도'),
            Wrap(spacing: 8, children: [
              _chip('720p', s.height == 720, () => setState(() {
                    s.width = 1280;
                    s.height = 720;
                  })),
              _chip('1080p', s.height == 1080, () => setState(() {
                    s.width = 1920;
                    s.height = 1080;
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
              min: 1000,
              max: 10000,
              divisions: 18,
              value: s.bitrateKbps.toDouble(),
              activeColor: const Color(0xFF3DD6C6),
              onChanged: (v) => setState(() => s.bitrateKbps = v.round()),
            ),
            SwitchListTile(
              title: const Text('자동 비트레이트(ABR)', style: TextStyle(color: Colors.white70)),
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
