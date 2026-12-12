import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../qr/connect_payload.dart';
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
  Timer? _clock;
  Duration _liveFor = Duration.zero;
  bool _live = false;
  bool _locked = false;
  bool _muted = false;
  int _batteryLevel = 100;
  double _bitrateMbps = 0;
  double _audioDb = -60;
  String? _failMessage;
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
    _settings = LiveSettings.fromPayload(widget.payload);
    _streamer.listen();
    _streamer.events.listen(_onEvent);
    _tickBattery();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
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
    setState(() => _failMessage = null);
    try {
      await _streamer.start(
        url: widget.payload.publishUrl,
        protocol: widget.payload.protocol,
        width: _settings.width,
        height: _settings.height,
        fps: _settings.fps,
        bitrateKbps: _settings.bitrateKbps,
        codec: _settings.codec,
        muted: _muted,
      );
      setState(() {
        _live = true;
        _locked = true;
        _liveFor = Duration.zero;
      });
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _liveFor += const Duration(seconds: 1));
      });
    } on StreamerException catch (e) {
      setState(() => _failMessage = e.code.messageKo);
    } on PlatformException catch (e) {
      final msg = '${e.code} ${e.message ?? ''}';
      if (msg.contains('not_implemented') || msg.contains('MissingPlugin')) {
        setState(() {
          _failMessage =
              '네이티브 송출 모듈 연동 전입니다 (RootEncoder/HaishinKit).\n대상: ${widget.payload.publishUrl}';
        });
      } else {
        setState(() => _failMessage = NativeStreamer.classifyPublic(msg).messageKo);
      }
    } catch (e) {
      final s = e.toString();
      if (s.contains('MissingPluginException')) {
        setState(() {
          _failMessage =
              '네이티브 송출 모듈 연동 전입니다.\n대상: ${widget.payload.publishUrl}';
        });
      } else {
        setState(() => _failMessage = s);
      }
    }
  }

  String get _timeLabel {
    final m = _liveFor.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _liveFor.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = _liveFor.inHours;
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
  }

  @override
  void dispose() {
    _clock?.cancel();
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
          // 미리보기 자리(네이티브 텍스처 연결 전 플레이스홀더)
          Container(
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
          ),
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
            bottom: MediaQuery.of(context).padding.bottom + 100,
            child: _AudioMeter(db: _audioDb),
          ),
          if (_failMessage != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.of(context).padding.bottom + 160,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF3A1520),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFF07178)),
                ),
                child: Text(_failMessage!, style: const TextStyle(color: Color(0xFFF07178), fontSize: 13)),
              ),
            ),
          // 하단 한 손 조작
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).padding.bottom + 16,
            child: Row(
              children: [
                IconButton(
                  onPressed: _locked
                      ? null
                      : () async {
                          final s = await showModalBottomSheet<LiveSettings>(
                            context: context,
                            backgroundColor: const Color(0xFF12141A),
                            isScrollControlled: true,
                            builder: (_) => SettingsSheet(initial: _settings),
                          );
                          if (s != null) setState(() => _settings = s);
                        },
                  icon: const Icon(Icons.tune, color: Colors.white70),
                ),
                IconButton(
                  onPressed: () async {
                    setState(() => _muted = !_muted);
                    try {
                      await _streamer.setMuted(_muted);
                    } catch (_) {}
                  },
                  icon: Icon(_muted ? Icons.mic_off : Icons.mic, color: Colors.white70),
                ),
                const Spacer(),
                if (_locked)
                  Expanded(
                    child: _SlideUnlock(onUnlock: () => setState(() => _locked = false)),
                  )
                else
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _live ? const Color(0xFFF07178) : const Color(0xFF3DD6C6),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                    ),
                    onPressed: _toggleLive,
                    child: Text(_live ? '정지' : 'GO LIVE', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioMeter extends StatelessWidget {
  const _AudioMeter({required this.db});
  final double db;

  @override
  Widget build(BuildContext context) {
    final norm = ((db + 60) / 60).clamp(0.0, 1.0);
    return SizedBox(
      width: 10,
      height: 120,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: 10,
          height: 120 * norm,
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
