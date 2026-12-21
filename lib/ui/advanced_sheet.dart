import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../qr/connect_payload.dart';
import '../qr/device_presets.dart';

/// 수동·Relay 프로필 — 회사 → 제품 → 세팅 안내 · Custom
class AdvancedSheet extends StatefulWidget {
  const AdvancedSheet({super.key});

  @override
  State<AdvancedSheet> createState() => _AdvancedSheetState();
}

class _AdvancedSheetState extends State<AdvancedSheet> {
  static const _keyCompany = 'last_company_id';
  static const _keyDevice = 'last_device_type_id';

  String _mode = 'relay';
  String _companyId = 'liveu';
  String _deviceType = 'liveu';
  String _protocol = 'srt';
  bool _showGuide = true;
  final _host = TextEditingController();
  final _port = TextEditingController(text: '8890');
  final _streamid = TextEditingController(text: 'publish:liveu');
  final _path = TextEditingController(text: 'vidiu');
  final _ndiName = TextEditingController(text: 'LIVEU-IN');
  final _label = TextEditingController(text: 'LiveU');
  final _tenant = TextEditingController();
  final _token = TextEditingController();

  @override
  void initState() {
    super.initState();
    _restoreLast();
  }

  Future<void> _restoreLast() async {
    final prefs = await SharedPreferences.getInstance();
    final co = prefs.getString(_keyCompany);
    final dt = prefs.getString(_keyDevice);
    if (!mounted) return;
    if (co != null || dt != null) {
      final company = companyById(co);
      final product = productById(dt ?? company.productIds.first);
      setState(() {
        _companyId = company.id;
        _deviceType = product.companyId == company.id
            ? product.id
            : company.productIds.first;
      });
      _applyPreset(_deviceType, persist: false);
    }
  }

  Future<void> _persistLast() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCompany, _companyId);
    await prefs.setString(_keyDevice, _deviceType);
  }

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

  void _selectCompany(String id) {
    final products = productsForCompany(id);
    setState(() {
      _companyId = id;
      _deviceType = products.first.id;
    });
    _applyPreset(_deviceType);
  }

  void _applyPreset(String id, {bool persist = true}) {
    final p = productById(id);
    setState(() {
      _deviceType = id;
      _companyId = p.companyId;
      _protocol = p.protocol;
      _port.text = p.protocol == 'srt' ? '8890' : '1935';
      _path.text = p.path;
      _streamid.text = 'publish:${p.path}';
      _ndiName.text = p.ndiName;
      _label.text = p.label;
    });
    if (persist) _persistLast();
  }

  void _save() {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? (_protocol == 'srt' ? 8890 : 1935);
    if (host.isEmpty) return;
    if (_mode == 'direct' || ConnectPayload.isPrivateOrLocalHost(host)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(ConnectPayload.lanUnsupportedKo)),
      );
      return;
    }

    final preset = productById(_deviceType);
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
      // streamid는 MediaMTX용 원문 유지(% 인코딩 금지)
      srtUrl = 'srt://$host:$port?streamid=$streamid&latency=500&mode=caller';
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
      latencyMs: preset.bridgeDefaults.latencyMs,
      recommendedBitrateKbps: preset.recommendedBitrateKbps,
      note: '수동 · $label',
      deviceType: _deviceType,
      deviceLabel: label,
      ndiName: ndi,
    );
    _persistLast();
    Navigator.pop(context, payload);
  }

  @override
  Widget build(BuildContext context) {
    final isCustom = _deviceType == 'custom';
    final product = productById(_deviceType);
    final products = productsForCompany(_companyId);
    final guide = product.userFacingSetupGuide.formatFull(
      caveats: product.characteristics.caveatsKo,
    );
    final d = product.bridgeDefaults;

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
            const SizedBox(height: 4),
            const Text('회사 → 제품 선택 후 기본 세팅이 적용됩니다',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 12),
            const Text('회사', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: kDeviceCompanies
                  .map(
                    (c) => ChoiceChip(
                      label: Text(c.label),
                      selected: _companyId == c.id,
                      onSelected: (_) => _selectCompany(c.id),
                      selectedColor: const Color(0xFF3DD6C6),
                      labelStyle: TextStyle(
                        color: _companyId == c.id ? Colors.black : Colors.white70,
                      ),
                      backgroundColor: const Color(0xFF1C2230),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            const Text('제품', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: products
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
            const SizedBox(height: 8),
            Text(product.blurbKo, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              '기본 ${d.protocol.toUpperCase()} · ${d.width}x${d.height}@${d.fps} · ${d.recommendedBitrateKbps}kbps · ${d.ndiName}',
              style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'monospace'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => setState(() => _showGuide = !_showGuide),
              icon: Icon(_showGuide ? Icons.expand_less : Icons.menu_book_outlined,
                  color: Colors.white70, size: 18),
              label: Text(_showGuide ? '세팅 안내 접기' : '하드웨어 세팅 안내',
                  style: const TextStyle(color: Colors.white70)),
            ),
            if (_showGuide) ...[
              const SizedBox(height: 4),
              Container(
                constraints: const BoxConstraints(maxHeight: 220),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    guide,
                    style: const TextStyle(color: Colors.white60, fontSize: 11, height: 1.45),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _seg(['relay', 'direct'], _mode, (v) {
              if (v == 'direct') {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text(ConnectPayload.lanUnsupportedKo)),
                );
                setState(() => _mode = 'relay');
                return;
              }
              setState(() => _mode = v);
            }),
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                '외부 Relay 전용 · Direct/LAN은 지원하지 않습니다',
                style: TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ),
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
              child: const Text('프로필 적용 (제품 기본 세팅)'),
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
