import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../qr/connect_payload.dart';
import '../services/profile_store.dart';
import 'advanced_sheet.dart';
import 'live_screen.dart';

/// 첫 화면: QR 스캔이 기본. 수동/Relay는 고급.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _store = ProfileStore();
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.normal);
  ConnectPayload? _payload;
  String? _error;
  bool _scanning = true;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await Permission.camera.request();
    final last = await _store.loadLast();
    if (last != null && mounted) {
      setState(() {
        _payload = last;
        _scanning = false;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (!_scanning) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final p = ConnectPayload.tryParse(raw);
      if (p == null) {
        setState(() => _error = '브리지 QR이 아닙니다. LTE-NDI-Bridge 화면의 QR을 스캔하세요.');
        continue;
      }
      setState(() {
        _payload = p;
        _error = null;
        _scanning = false;
      });
      _store.save(p);
      break;
    }
  }

  Future<void> _goLive() async {
    final p = _payload;
    if (p == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LiveScreen(payload: p)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0D12),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'LTE-Cam-Sender',
                style: TextStyle(
                  color: Color(0xFF3DD6C6),
                  fontSize: 13,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'QR 스캔으로 연결',
                style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '브리지 Direct QR → 바로 송출. IP 입력 불필요.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 13),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _scanning
                      ? MobileScanner(controller: _controller, onDetect: _onDetect)
                      : _payloadCard(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Color(0xFFF07178), fontSize: 13)),
              ],
              const SizedBox(height: 12),
              if (_payload != null)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF3DD6C6),
                    foregroundColor: const Color(0xFF0B0D12),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _goLive,
                  child: const Text('송출 준비', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      _scanning = true;
                      _error = null;
                    }),
                    child: const Text('다시 스캔', style: TextStyle(color: Color(0xFF3DD6C6))),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      final p = await showModalBottomSheet<ConnectPayload>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: const Color(0xFF12141A),
                        builder: (_) => const AdvancedSheet(),
                      );
                      if (p != null && mounted) {
                        setState(() {
                          _payload = p;
                          _scanning = false;
                        });
                        await _store.save(p);
                      }
                    },
                    child: Text(
                      '고급 / 수동',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _payloadCard() {
    final p = _payload!;
    return Container(
      color: const Color(0xFF12141A),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.isDirect ? 'Direct' : 'Relay',
            style: const TextStyle(color: Color(0xFF3DD6C6), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text('${p.protocol.toUpperCase()}  ${p.host}:${p.port}',
              style: const TextStyle(color: Colors.white, fontFamily: 'monospace')),
          const SizedBox(height: 6),
          Text(
            p.publishUrl,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 12, fontFamily: 'monospace'),
          ),
          const Spacer(),
          Text(
            '권장 ${p.recommendedBitrateKbps} kbps · 지연 ${p.latencyMs} ms',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 12),
          ),
          if (p.note != null) ...[
            const SizedBox(height: 8),
            Text(p.note!, style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 11)),
          ],
        ],
      ),
    );
  }
}
