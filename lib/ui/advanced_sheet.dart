import 'package:flutter/material.dart';

import '../qr/connect_payload.dart';
import '../qr/device_presets.dart';

/// 수동·Relay 프로필 — 기기 프리셋 + Custom(SRT/RTMP·경로·NDI)
class AdvancedSheet extends StatefulWidget {
  const AdvancedSheet({super.key});

  @override
  State<AdvancedSheet> createState() => _AdvancedSheetState();
}

class _AdvancedSheetState extends State<AdvancedSheet> {
  String _mode = 'direct';
  String _deviceType = 'liveu';
  String _protocol = 'srt';
  final _host = TextEditingController();
  final _port = TextEditingController(text: '8890');
  final _streamid = TextEditingController(text: 'publish:liveu');
  final _path = TextEditingController(text: 'vidiu');
  final _ndiName = TextEditingController(text: 'LIVEU-IN');
  final _label = TextEditingController(text: 'LiveU');
  final _tenant = TextEditingController();
  final _token = TextEditingController();

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _streamid.dispose();
    _path.dispose();
    _ndiName.dispose();
    _label.dispose();
    _tenant.dispose();
    _token.dispose();
    super.dispose();
  }

  void _applyPreset(String id) {
    final p = presetById(id);
    setState(() {
      _deviceType = id;
      _protocol = p.protocol;
      _port.text = p.protocol == 'srt' ? '8890' : '1935';
      _path.text = p.path;
      _streamid.text = 'publish:${p.path}';
      _ndiName.text = p.ndiName;
      _label.text = p.label;
    });
  }

  void _save() {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? (_protocol == 'srt' ? 8890 : 1935);
    if (host.isEmpty) return;

    final preset = presetById(_deviceType);
    String? streamid = _streamid.text.trim();
    String? path = _path.text.trim();
    String? srtUrl;
    String? rtmpUrl;
    final label = _label.text.trim().isNotEmpty ? _label.text.trim() : preset.label;
    final ndi = _ndiName.text.trim().isNotEmpty ? _ndiName.text.trim() : preset.ndiName;

    if (_mode == 'relay' && _tenant.text.trim().isNotEmpty) {
      final t = _tenant.text.trim();
      final tok = _token.text.trim();
      final p = 'live/$t/${path.isNotEmpty ? path : preset.path}';
      streamid = 'publish:$p:$t:$tok';
      path = p;
      srtUrl =
          'srt://$host:$port?streamid=${Uri.encodeComponent(streamid)}&latency=500&mode=caller';
      rtmpUrl =
          'rtmp://$host:$port/$p?user=${Uri.encodeComponent(t)}&pass=${Uri.encodeComponent(tok)}';
    }

    final payload = ConnectPayload(
      v: 1,
      app: ConnectPayload.appId,
      mode: _mode,
      protocol: _protocol,
      host: host,
      port: port,
      streamid: _protocol == 'srt' ? streamid : null,
      path: path.isNotEmpty ? path : null,
      srtUrl: _protocol == 'srt'
          ? (srtUrl ??
              'srt://$host:$port?streamid=$streamid&latency=500&mode=caller')
          : null,
      rtmpUrl: _protocol == 'rtmp' ? (rtmpUrl ?? 'rtmp://$host:$port/$path') : null,
      latencyMs: 500,
      recommendedBitrateKbps: preset.recommendedBitrateKbps,
      note: '수동 · $label',
      deviceType: _deviceType,
      deviceLabel: label,
      ndiName: ndi,
    );
    Navigator.pop(context, payload);
  }

  @override
  Widget build(BuildContext context) {
    final isCustom = _deviceType == 'custom';
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('고급 / 수동 연결',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text('기기 종류', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: kDevicePresets
                  .map(
                    (p) => ChoiceChip(
                      label: Text(p.label),
                      selected: _deviceType == p.id,
                      onSelected: (_) => _applyPreset(p.id),
                      selectedColor: const Color(0xFF3DD6C6),
                      labelStyle: TextStyle(
                        color: _deviceType == p.id ? Colors.black : Colors.white70,
                      ),
                      backgroundColor: const Color(0xFF1C2230),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 12),
            _seg(['direct', 'relay'], _mode, (v) => setState(() => _mode = v)),
            const SizedBox(height: 8),
            if (isCustom)
              _seg(['srt', 'rtmp'], _protocol, (v) {
                setState(() {
                  _protocol = v;
                  _port.text = v == 'srt' ? '8890' : '1935';
                });
              })
            else
              Text(
                '${_protocol.toUpperCase()} · path ${_path.text}',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            const SizedBox(height: 12),
            _field(_host, '호스트'),
            _field(_port, '포트', keyboard: TextInputType.number),
            if (_protocol == 'srt') _field(_streamid, 'streamid'),
            if (_protocol == 'rtmp' || isCustom) _field(_path, '경로 (path)'),
            _field(_label, '표시 이름'),
            _field(_ndiName, 'NDI 이름'),
            if (_mode == 'relay') ...[
              _field(_tenant, '테넌트 ID'),
              _field(_token, '토큰', obscure: true),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF3DD6C6),
                foregroundColor: Colors.black,
              ),
              child: const Text('프로필 적용'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _seg(List<String> values, String current, ValueChanged<String> onChanged) {
    return Wrap(
      spacing: 8,
      children: values
          .map(
            (v) => ChoiceChip(
              label: Text(v),
              selected: current == v,
              onSelected: (_) => onChanged(v),
              selectedColor: const Color(0xFF3DD6C6),
              labelStyle: TextStyle(color: current == v ? Colors.black : Colors.white70),
              backgroundColor: const Color(0xFF1C2230),
            ),
          )
          .toList(),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    TextInputType? keyboard,
    bool obscure = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        obscureText: obscure,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white54),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
          ),
          focusedBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF3DD6C6)),
          ),
        ),
      ),
    );
  }
}
