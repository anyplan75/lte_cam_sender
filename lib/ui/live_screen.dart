import 'dart:async';
import 'dart:io' show Platform, Socket;

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../qr/connect_payload.dart';
import '../services/intercom_client.dart';
import '../services/intercom_store.dart';
import '../services/native_streamer.dart';
import 'settings_sheet.dart';

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key, required this.payload});
  final ConnectPayload payload;

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  final _streamer = NativeStreamer();
  final _battery = Battery();
  final _intercom = IntercomClient();
  StreamSubscription<IntercomFloatMessage>? _intercomMsgSub;
  StreamSubscription<String>? _intercomStatusSub;
  StreamSubscription<List<String>>? _intercomRoomsSub;
  /// 최근 인터컴 메시지. 화면에는 최대 두 줄만 보여 준다.
  final List<String> _intercomLines = [];
  Timer? _intercomClear;
  String? _intercomStatus;
  List<String> _intercomRooms = const [];
  Timer? _clock;
  Duration _liveFor = Duration.zero;
  bool _live = false;
  bool _locked = false;
  bool _muted = false;
  int _batteryLevel = 100;
  double _bitrateMbps = 0;
  double _audioDb = -60;
  String? _failMessage;
  late ConnectPayload _active;
  LiveSettings _settings = LiveSettings.fromPayload(ConnectPayload(
    v: 1,
    app: 'lte-cam-sender',
    mode: 'direct',
    protocol: 'srt',
    host: 'x',
    port: 8890,
    latencyMs: 500,
    recommendedBitrateKbps: 4000,
  ));

  @override
  void initState() {
    super.initState();
    _active = widget.payload;
    _settings = LiveSettings.fromPayload(_active);
    _streamer.listen();
    _streamer.events.listen(_onEvent);
    _tickBattery();
    unawaited(_startIntercom());
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    // 화면 진입 즉시 미리보기 → 로컬망 권한 여유 뒤 자동 GO LIVE(재시도)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _startPreviewSafe();
      if (mounted && !_live) {
        await _autoStartWithRetries();
      }
    });
  }

  Future<void> _startPreviewSafe() async {
    try {
      await _streamer.probeLocalNetwork();
      await _streamer.startPreview();
    } on StreamerException catch (e) {
      if (!mounted) return;
      setState(() => _failMessage = e.code.messageKo);
    } catch (_) {
      // 미리보기 실패해도 GO LIVE는 시도 가능
    }
  }

  /// 로컬 네트워크 허용 다이얼로그·Wi‑Fi 전환을 기다리며 여러 번 연결 시도
  Future<void> _autoStartWithRetries() async {
    for (var i = 0; i < 8 && mounted && !_live; i++) {
      await _streamer.probeLocalNetwork();
      final host = _active.effectiveHost;
      final port = _active.port;
      if (i > 0) {
        if (!mounted) return;
        setState(() {
          _failMessage =
              '브리지 연결 재시도 ${i + 1}/8 · $host:$port\n외부 LTE/5G·Relay 호스트·테넌트 토큰 확인';
        });
        await Future<void>.delayed(Duration(milliseconds: 1200 + i * 400));
      } else {
        // 첫 시도 전 짧게 대기(스캐너 해제·권한 다이얼로그)
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
      if (!mounted || _live) return;
      // SRT는 UDP(8890). TCP Socket.connect는 항상 실패 → 「호스트에 닿지 않음」 거짓 양성.
      // LIVE·Mbps가 나와도 빨간 박스가 남는 레이스도 여기서 난다.
      if (!_active.isSrt) {
        final reachable = await _tcpReachable(host, port);
        if (!mounted || _live) return;
        if (!reachable && i < 7) {
          setState(() {
            _failMessage =
                '호스트에 닿지 않음 · $host:$port\n셀룰러(LTE/5G)에서 외부 Relay에 붙는지 확인 · ${ConnectPayload.lanUnsupportedKo}';
          });
          continue;
        }
      }
      await _startLiveOnce();
      if (_live) return;
    }
  }

  Future<bool> _tcpReachable(String host, int port) async {
    try {
      // RTMP(TCP) 전용. 해외 Relay·LTE는 2초면 타임아웃이 잦아 5초.
      final s = await Socket.connect(host, port, timeout: const Duration(seconds: 5));
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _tickBattery() async {
    try {
      _batteryLevel = await _battery.batteryLevel;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _onEvent(StreamerEvent e) {
    if (!mounted) return;
    if (e.kind == StreamerEventKind.error) {
      setState(() {
        _live = false;
        _failMessage = e.code?.messageKo ?? e.message ?? '오류';
        _locked = false;
      });
      _clock?.cancel();
      return;
    }
    if (e.kind == StreamerEventKind.state) {
      final s = e.message ?? '';
      if (s == 'reconnecting') {
        setState(() {
          _live = true;
          _failMessage = e.detail ?? '재연결 중…';
        });
        return;
      }
      if (s == 'streaming') {
        setState(() {
          _live = true;
          _failMessage = null;
        });
        return;
      }
      if (s == 'preview' || s == 'idle') {
        // 네이티브가 송출만 멈춘 경우(자동 재연결 중이면 reconnecting이 옴)
        return;
      }
    }
    if (e.kind == StreamerEventKind.stats) {
      setState(() {
        _bitrateMbps = e.bitrateMbps ?? _bitrateMbps;
        _audioDb = e.audioDb ?? _audioDb;
      });
    }
  }

  Future<void> _toggleLive() async {
    if (_live) {
      await _streamer.stop();
      _clock?.cancel();
      setState(() {
        _live = false;
        _locked = false;
        _liveFor = Duration.zero;
      });
      return;
    }
    await _startLiveOnce();
  }

  Future<void> _startLiveOnce() async {
    if (_live) return;
    setState(() => _failMessage = null);
    // 외부 Relay cleartext RTMP는 셀룰러 EOF — SRT QR만 GO LIVE
    if (ConnectPayload.isUnsupportedRelayRtmp(_active)) {
      setState(() {
        _failMessage =
            '${ConnectPayload.relayRtmpUnsupportedKo}\n대상: ${_active.publishUrl}';
      });
      return;
    }
    try {
      await _streamer.start(
        url: _active.publishUrl,
        protocol: _active.isSrt ? 'srt' : _active.protocol,
        width: _settings.width,
        height: _settings.height,
        fps: _settings.fps,
        bitrateKbps: _settings.bitrateKbps,
        codec: _settings.codec,
        muted: _muted,
      );
      if (!mounted) return;
      setState(() {
        _live = true;
        _locked = true;
        _liveFor = Duration.zero;
        _failMessage = null;
      });
      _clock?.cancel();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _liveFor += const Duration(seconds: 1));
      });
    } on StreamerException catch (e) {
      if (!mounted) return;
      setState(() {
        _failMessage = '${e.code.messageKo}\n대상: ${_active.publishUrl}';
      });
    } on PlatformException catch (e) {
      final msg = '${e.code} ${e.message ?? ''}';
      if (!mounted) return;
      if (msg.contains('not_implemented') || msg.contains('MissingPlugin')) {
        setState(() {
          _failMessage =
              '네이티브 송출 모듈 연동 전입니다 (RootEncoder/HaishinKit).\n대상: ${_active.publishUrl}';
        });
      } else {
        setState(() {
          _failMessage =
              '${NativeStreamer.classifyPublic(msg).messageKo}\n대상: ${_active.publishUrl}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      if (s.contains('MissingPluginException')) {
        setState(() {
          _failMessage =
              '네이티브 송출 모듈 연동 전입니다.\n대상: ${_active.publishUrl}';
        });
      } else {
        setState(() => _failMessage = '$s\n대상: ${_active.publishUrl}');
      }
    }
  }

  String get _timeLabel {
    final m = _liveFor.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _liveFor.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = _liveFor.inHours;
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
  }

  Future<void> _startIntercom() async {
    final s = await IntercomStore().load();
    if (!s.enabled) return;
    _intercomMsgSub = _intercom.messages.listen((m) {
      if (!mounted) return;
      final line = '${m.nickname}: ${m.text}';
      setState(() {
        _intercomLines.add(line);
        // 두 줄만 남기고 오래된 말은 지운다
        if (_intercomLines.length > 2) {
          _intercomLines.removeRange(0, _intercomLines.length - 2);
        }
      });
      _intercomClear?.cancel();
      _intercomClear = Timer(const Duration(seconds: 10), () {
        if (!mounted) return;
        setState(_intercomLines.clear);
      });
    });
    _intercomStatusSub = _intercom.status.listen((t) {
      if (mounted) setState(() => _intercomStatus = t);
    });
    _intercomRoomsSub = _intercom.roomChoices.listen((rooms) {
      if (mounted) setState(() => _intercomRooms = rooms);
    });
    await _intercom.start(s);
  }

  @override
  void dispose() {
    _clock?.cancel();
    _intercomClear?.cancel();
    _intercomMsgSub?.cancel();
    _intercomStatusSub?.cancel();
    _intercomRoomsSub?.cancel();
    unawaited(_intercom.dispose());
    // 미리보기·송출 모두 해제
    unawaited(_streamer.stopPreview());
    _streamer.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // iOS: HaishinKit MTHKView PlatformView · Android: 플레이스홀더(GO LIVE 시 네이티브 프리뷰)
          const _CameraPreviewPane(),
          // 오버레이: LIVE 시간 · 비트레이트 · 오디오 · 배터리
          Positioned(
            left: 16,
            right: 16,
            top: MediaQuery.of(context).padding.top + 8,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _live ? const Color(0xFFB00020) : Colors.white12,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _live ? 'LIVE  $_timeLabel' : 'READY',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                const Spacer(),
                Text(
                  '${_bitrateMbps.toStringAsFixed(1)} Mbps',
                  style: const TextStyle(color: Colors.white70, fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(width: 12),
                Icon(Icons.battery_std, color: _batteryLevel < 20 ? Colors.orange : Colors.white70, size: 16),
                Text(' $_batteryLevel%', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: MediaQuery.of(context).padding.top + 44,
            child: Text(
              _active.publishUrl,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'monospace'),
            ),
          ),
          // 아래쪽: 마이크·잠금은 위, 인터컴은 맨 아래(세이프에어리어 바로 위)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LiveBottomChrome(
              audioDb: _audioDb,
              locked: _locked,
              live: _live,
              muted: _muted,
              failMessage: _failMessage,
              intercomStatus: _intercomStatus,
              intercomMessages: List<String>.unmodifiable(_intercomLines),
              intercomRooms: _intercomRooms,
              onOpenSettings: () async {
                final s = await showModalBottomSheet<LiveSettings>(
                  context: context,
                  backgroundColor: const Color(0xFF12141A),
                  isScrollControlled: true,
                  builder: (_) => SettingsSheet(initial: _settings),
                );
                if (s != null) setState(() => _settings = s);
              },
              onToggleMute: () async {
                setState(() => _muted = !_muted);
                try {
                  await _streamer.setMuted(_muted);
                } catch (_) {}
              },
              onToggleLive: _toggleLive,
              onUnlock: () => setState(() => _locked = false),
              onPickRoom: (id) => unawaited(_intercom.pickRoom(id)),
            ),
          ),
        ],
      ),
    );
  }
}

/// 라이브 화면 아래쪽 조작·인터컴.
/// 가로·세로 모두 인터컴은 세이프에어리어 바로 위에 붙이고,
/// 마이크·잠금 버튼은 그 위에 두어 겹치지 않게 한다.
class LiveBottomChrome extends StatelessWidget {
  const LiveBottomChrome({
    super.key,
    required this.audioDb,
    required this.locked,
    required this.live,
    required this.muted,
    required this.failMessage,
    required this.intercomStatus,
    required this.intercomMessages,
    required this.intercomRooms,
    required this.onOpenSettings,
    required this.onToggleMute,
    required this.onToggleLive,
    required this.onUnlock,
    required this.onPickRoom,
  });

  final double audioDb;
  final bool locked;
  final bool live;
  final bool muted;
  final String? failMessage;
  final String? intercomStatus;
  final List<String> intercomMessages;
  final List<String> intercomRooms;
  final VoidCallback onOpenSettings;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleLive;
  final VoidCallback onUnlock;
  final ValueChanged<String> onPickRoom;

  bool get _showIntercom =>
      intercomStatus != null || intercomMessages.isNotEmpty || intercomRooms.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    // immersive 모드에서는 padding.bottom이 0일 수 있어 viewPadding을 쓴다
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: _AudioMeter(db: audioDb, height: landscape ? 72 : 120),
          ),
          if (failMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF3A1520),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF07178)),
              ),
              child: Text(failMessage!, style: const TextStyle(color: Color(0xFFF07178), fontSize: 13)),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            key: const Key('live-controls'),
            children: [
              IconButton(
                onPressed: locked ? null : onOpenSettings,
                icon: const Icon(Icons.tune, color: Colors.white70),
              ),
              IconButton(
                key: const Key('live-mic-button'),
                onPressed: onToggleMute,
                icon: Icon(muted ? Icons.mic_off : Icons.mic, color: Colors.white70),
              ),
              const Spacer(),
              if (locked)
                Expanded(
                  child: _SlideUnlock(onUnlock: onUnlock),
                )
              else
                FilledButton(
                  key: const Key('live-go-button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: live ? const Color(0xFFF07178) : const Color(0xFF3DD6C6),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  ),
                  onPressed: onToggleLive,
                  child: Text(live ? '정지' : 'GO LIVE', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
            ],
          ),
          if (_showIntercom) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('live-intercom-bar'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xE612141A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF3B82F6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (intercomStatus != null)
                    Text(
                      intercomStatus!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  if (intercomMessages.isNotEmpty)
                    Text(
                      intercomMessages.join('\n'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  if (intercomRooms.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final id in intercomRooms)
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF3B82F6),
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => onPickRoom(id),
                            child: Text(id),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// iOS 네이티브 카메라 미리보기. 그 외는 어두운 플레이스홀더.
class _CameraPreviewPane extends StatelessWidget {
  const _CameraPreviewPane();

  @override
  Widget build(BuildContext context) {
    final useNative = !kIsWeb && Platform.isIOS;
    if (!useNative) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1A1E28), Color(0xFF0B0D12)],
          ),
        ),
        child: const Center(
          child: Icon(Icons.videocam, color: Colors.white24, size: 72),
        ),
      );
    }
    return const UiKitView(
      viewType: 'com.anyplan.lte_cam_sender/preview',
      layoutDirection: TextDirection.ltr,
      creationParamsCodec: StandardMessageCodec(),
    );
  }
}

class _AudioMeter extends StatelessWidget {
  const _AudioMeter({required this.db, this.height = 120});
  final double db;
  final double height;

  @override
  Widget build(BuildContext context) {
    final norm = ((db + 60) / 60).clamp(0.0, 1.0);
    return SizedBox(
      width: 10,
      height: height,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: 10,
          height: height * norm,
          decoration: BoxDecoration(
            color: norm > 0.85 ? const Color(0xFFF07178) : const Color(0xFF3DDC97),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}

class _SlideUnlock extends StatelessWidget {
  const _SlideUnlock({required this.onUnlock});
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: const Key('unlock'),
      direction: DismissDirection.startToEnd,
      onDismissed: (_) => onUnlock(),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 16),
        decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(8)),
        child: const Text('밀어서 잠금 해제 →', style: TextStyle(color: Colors.white70)),
      ),
      child: Container(
        key: const Key('live-lock-bar'),
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: const Text('LIVE 잠금 · 밀어 해제', style: TextStyle(color: Colors.white60)),
      ),
    );
  }
}
