import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../qr/connect_payload.dart';
import '../services/intercom_store.dart';
import '../services/native_streamer.dart';
import '../services/profile_store.dart';
import '../services/saved_device.dart';
import 'advanced_sheet.dart';
import 'intercom_sheet.dart';
import 'live_screen.dart';

/// 야외 기본: 저장 기기에서 골라 바로 재연결.
/// 백업: QR 스캔 · 고급/Relay 수동 입력.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _store = ProfileStore();
  final _intercomStore = IntercomStore();
  final _streamer = NativeStreamer();
  IntercomSettings _intercom = IntercomSettings(
    enabled: false,
    nickname: '',
    phone: '',
    password: '',
    inviteSecret: '',
    affiliation: 'crew-video',
    signalingUrl: '',
  );
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.normal);
  List<SavedDevice> _devices = [];
  String? _selectedId;
  String? _error;
  bool _scanning = false;
  bool _editMode = false;
  bool _loading = true;
  bool _handlingQr = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await Permission.camera.request();
    await Permission.microphone.request();
    // 첫 화면에서 로컬 네트워크 권한 다이얼로그 유도 (Bonjour+UDP 프로브)
    await _streamer.probeLocalNetwork();
    await _store.purgePlaceholderRelays();
    _intercom = await _intercomStore.load();
    await _reload();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _reload() async {
    final list = await _store.listDevices();
    final selected = await _store.selectedDevice();
    if (!mounted) return;
    setState(() {
      _devices = list;
      _selectedId = selected?.id;
      // 저장된 기기가 있으면 스캔 대신 목록 우선
      if (list.isNotEmpty) {
        _scanning = false;
      } else if (!_scanning) {
        _scanning = true;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (!_scanning || _handlingQr) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final p = ConnectPayload.tryParse(raw);
      if (p == null) {
        final looksRelayPlaceholder = raw.contains('TENANT') || raw.contains('TOKEN');
        setState(() {
          _error = looksRelayPlaceholder
              ? 'Relay 토큰이 비어 있는 QR입니다. 브리지 서버 설정에 테넌트·토큰을 넣고 외부 Relay QR을 다시 스캔하세요.'
              : '브리지 QR이 아닙니다. LTE-NDI-Bridge 화면의 외부 Relay QR을 스캔하세요.';
        });
        continue;
      }
      if (ConnectPayload.hasPlaceholderRelayAuth(p)) {
        setState(() {
          _error =
              'Relay 자리표시자(TENANT/TOKEN) QR입니다. 브리지에 테넌트·토큰을 입력한 뒤 외부 Relay QR을 스캔하세요.';
        });
        continue;
      }
      if (ConnectPayload.isUnsupportedLanTarget(p)) {
        setState(() {
          _error = ConnectPayload.lanUnsupportedKo;
        });
        continue;
      }
      if (ConnectPayload.isUnsupportedRelayRtmp(p)) {
        setState(() {
          _error = ConnectPayload.relayRtmpUnsupportedKo;
        });
        continue;
      }
      // 스캔한 mode/host를 즉시 저장하고 Live로 진입
      _handlingQr = true;
      _savePayload(p, goLive: true);
      break;
    }
  }

  Future<void> _savePayload(
    ConnectPayload p, {
    String? name,
    bool goLive = false,
  }) async {
    if (ConnectPayload.hasPlaceholderRelayAuth(p)) {
      _handlingQr = false;
      if (!mounted) return;
      setState(() {
        _error =
            'Relay 자리표시자(TENANT/TOKEN)는 연결할 수 없습니다. 브리지에 테넌트·토큰을 넣고 외부 Relay QR을 스캔하세요.';
      });
      return;
    }
    if (ConnectPayload.isUnsupportedLanTarget(p)) {
      _handlingQr = false;
      if (!mounted) return;
      setState(() {
        _error = ConnectPayload.lanUnsupportedKo;
      });
      return;
    }
    if (ConnectPayload.isUnsupportedRelayRtmp(p)) {
      _handlingQr = false;
      if (!mounted) return;
      setState(() {
        _error = ConnectPayload.relayRtmpUnsupportedKo;
      });
      return;
    }
    // QR 저장 직후 다시 프로브 — 첫 연결 맥락에서 권한 다이얼로그
    await _streamer.probeLocalNetwork();
    await _store.purgePlaceholderRelays();
    final d = await _store.upsertFromPayload(p, name: name);
    if (!mounted) return;
    setState(() {
      _error = null;
      _scanning = false;
      _selectedId = d.id;
    });
    // 스캐너가 카메라를 붙잡은 채 Live로 가면 미리보기/송출이 실패할 수 있음
    try {
      await _controller.stop();
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await _reload();
    if (goLive && mounted) {
      await _goLive(d);
    }
    _handlingQr = false;
  }

  SavedDevice? get _selected {
    for (final d in _devices) {
      if (d.id == _selectedId) return d;
    }
    return _devices.isEmpty ? null : _devices.first;
  }

  Future<void> _openIntercom() async {
    final next = await showModalBottomSheet<IntercomSettings>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF12141A),
      builder: (_) => IntercomSheet(initial: _intercom),
    );
    if (next == null) return;
    await _intercomStore.save(next);
    if (mounted) setState(() => _intercom = next);
  }

  Future<void> _goLive([SavedDevice? device]) async {
    final d = device ?? _selected;
    if (d == null) return;
    if (_intercom.enabled && !_intercom.canJoin) {
      setState(() {
        _error = '인터컴을 켜려면 이름·전화번호·비밀번호와 초대 비밀번호를 먼저 저장하세요.';
      });
      await _openIntercom();
      if (!_intercom.canJoin) return;
    }
    await _streamer.probeLocalNetwork();
    await _store.select(d.id);
    if (!mounted) return;
    setState(() => _selectedId = d.id);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LiveScreen(payload: d.payload)),
    );
  }

  Future<void> _renameDevice(SavedDevice d) async {
    final ctrl = TextEditingController(text: d.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF12141A),
        title: const Text('기기 이름', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: '예: 본당 맥미니',
            hintStyle: TextStyle(color: Colors.white38),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('저장', style: TextStyle(color: Color(0xFF3DD6C6))),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.trim().isEmpty) return;
    await _store.rename(d.id, name);
    await _reload();
  }

  Future<void> _deleteDevice(SavedDevice d) async {
    await _store.delete(d.id);
    await _reload();
  }

  Future<void> _confirmDelete(SavedDevice d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF12141A),
        title: const Text('기기 삭제', style: TextStyle(color: Colors.white)),
        content: Text(
          '‘${d.name}’을(를) 목록에서 지울까요?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제', style: TextStyle(color: Color(0xFFF07178))),
          ),
        ],
      ),
    );
    if (ok == true) await _deleteDevice(d);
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
              Text(
                _scanning ? 'QR 스캔으로 연결' : '저장한 기기로 연결',
                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                _scanning
                    ? '브리지 Direct QR → 목록에 저장 · 바로 송출'
                    : '야외에서는 목록에서 골라 재연결. 스캔·Relay는 백업.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 13),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF3DD6C6)))
                    : _scanning
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: MobileScanner(controller: _controller, onDetect: _onDetect),
                          )
                        : _deviceList(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Color(0xFFF07178), fontSize: 13)),
              ],
              const SizedBox(height: 12),
              if (!_scanning && _selected != null)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF3DD6C6),
                    foregroundColor: const Color(0xFF0B0D12),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: () => _goLive(),
                  child: Text(
                    '재연결 · ${_selected!.name}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      _scanning = true;
                      _editMode = false;
                      _error = null;
                    }),
                    child: const Text('QR 스캔', style: TextStyle(color: Color(0xFF3DD6C6))),
                  ),
                  if (_devices.isNotEmpty && _scanning)
                    TextButton(
                      onPressed: () => setState(() => _scanning = false),
                      child: const Text('목록', style: TextStyle(color: Colors.white70)),
                    ),
                  if (_devices.isNotEmpty && !_scanning)
                    TextButton(
                      onPressed: () => setState(() => _editMode = !_editMode),
                      child: Text(
                        _editMode ? '완료' : '편집',
                        style: TextStyle(
                          color: _editMode ? const Color(0xFF3DD6C6) : Colors.white54,
                        ),
                      ),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: _openIntercom,
                    child: Text(
                      _intercom.enabled ? '인터컴 켜짐' : '인터컴',
                      style: TextStyle(
                        color: _intercom.enabled ? const Color(0xFF3DD6C6) : Colors.white54,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      final p = await showModalBottomSheet<ConnectPayload>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: const Color(0xFF12141A),
                        builder: (_) => const AdvancedSheet(),
                      );
                      if (p != null && mounted) {
                        await _savePayload(p, name: p.isDirect ? null : 'Relay ${p.host}');
                      }
                    },
                    child: Text(
                      '고급 / Relay',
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

  Widget _deviceList() {
    if (_devices.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF12141A),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_scanner, color: Colors.white24, size: 48),
            const SizedBox(height: 12),
            Text(
              '저장된 기기가 없습니다.\nQR을 스캔하면 여기에 남습니다.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => setState(() => _scanning = true),
              child: const Text('QR 스캔 시작', style: TextStyle(color: Color(0xFF3DD6C6))),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF12141A),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListView.separated(
        itemCount: _devices.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: Colors.white.withValues(alpha: 0.06)),
        itemBuilder: (context, i) {
          final d = _devices[i];
          final selected = d.id == _selectedId;
          final tile = ListTile(
            onTap: _editMode
                ? () => _renameDevice(d)
                : () async {
                    await _store.select(d.id);
                    setState(() => _selectedId = d.id);
                  },
            onLongPress: () => _renameDevice(d),
            leading: Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? const Color(0xFF3DD6C6) : Colors.white38,
            ),
            title: Text(
              d.name,
              style: TextStyle(
                color: Colors.white,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            subtitle: Text(
              '${d.subtitle}\n${d.payload.recommendedBitrateKbps} kbps · ${d.payload.isDirect ? 'Direct' : 'Relay'}',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 12),
            ),
            isThreeLine: true,
            trailing: _editMode
                ? IconButton(
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFF07178)),
                    onPressed: () => _confirmDelete(d),
                  )
                : IconButton(
                    tooltip: '바로 송출',
                    icon: const Icon(Icons.play_circle_outline, color: Color(0xFF3DD6C6)),
                    onPressed: () => _goLive(d),
                  ),
          );

          return Dismissible(
            key: ValueKey(d.id),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              color: const Color(0xFFB00020),
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            confirmDismiss: (_) async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  backgroundColor: const Color(0xFF12141A),
                  title: const Text('기기 삭제', style: TextStyle(color: Colors.white)),
                  content: Text(
                    '‘${d.name}’을(를) 목록에서 지울까요?',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('삭제', style: TextStyle(color: Color(0xFFF07178))),
                    ),
                  ],
                ),
              );
              return ok == true;
            },
            onDismissed: (_) async {
              await _deleteDevice(d);
            },
            child: tile,
          );
        },
      ),
    );
  }
}
