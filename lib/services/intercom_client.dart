import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../intercom/intercom_join.dart';
import 'intercom_store.dart';

class IntercomFloatMessage {
  final String nickname;
  final String text;
  IntercomFloatMessage({required this.nickname, required this.text});
}

/// 기존 인터컴 게스트 입장과 동일:
/// POST /api/join-token → Socket.IO room:join → caption:text / macro:event
class IntercomClient {
  io.Socket? _socket;
  final _messages = StreamController<IntercomFloatMessage>.broadcast();
  final _status = StreamController<String>.broadcast();

  Stream<IntercomFloatMessage> get messages => _messages.stream;
  Stream<String> get status => _status.stream;

  Future<void> start(IntercomSettings s) async {
    await stop();
    if (!s.canJoin) {
      _status.add('인터컴: 비밀번호·이름·소속·서버를 설정에서 확인하세요');
      return;
    }
    final base = s.signalingUrl.trim().replaceAll(RegExp(r'/$'), '');
    _status.add('인터컴 입장 중…');
    try {
      final tokenBody = await _postJson('$base/api/join-token', {
        'inviteSecret': s.inviteSecret.trim(),
      });
      final token = tokenBody['token'] as String?;
      final roomId = (tokenBody['roomId'] as String?)?.trim().toUpperCase();
      if (token == null || roomId == null || roomId.isEmpty) {
        _status.add((tokenBody['message'] as String?) ?? '입장 티켓을 받지 못했습니다');
        return;
      }
      final spec = intercomJoinSpec(s.affiliation);
      final socket = io.io(
        base,
        io.OptionBuilder()
            .setTransports(['websocket', 'polling'])
            .enableReconnection()
            .setReconnectionDelay(800)
            .setReconnectionDelayMax(5000)
            .build(),
      );
      _socket = socket;
      final connected = Completer<void>();
      socket.onConnect((_) {
        if (!connected.isCompleted) connected.complete();
      });
      socket.onConnectError((err) {
        if (!connected.isCompleted) {
          connected.completeError(err ?? 'connect_error');
        }
      });
      socket.connect();
      await connected.future.timeout(const Duration(seconds: 12));

      final ack = Completer<Map<String, dynamic>>();
      socket.emitWithAck('room:join', {
        'roomId': roomId,
        'nickname': s.nickname.trim(),
        'role': spec.role,
        'channel': spec.channel,
        'joinToken': token,
        'branchPath': spec.branchPath,
      }, ack: (dynamic res) {
        if (res is Map) {
          ack.complete(Map<String, dynamic>.from(res));
        } else {
          ack.complete({'ok': false, 'message': '입장 응답 없음'});
        }
      });
      final joinRes = await ack.future.timeout(const Duration(seconds: 12));
      if (joinRes['ok'] != true) {
        _status.add((joinRes['message'] as String?) ?? '입장에 실패했습니다');
        await stop();
        return;
      }
      _status.add('인터컴 연결 · ${s.nickname.trim()} · ${spec.label}');
      socket.on('caption:text', (dynamic raw) {
        if (raw is! Map) return;
        final text = (raw['text'] as String?)?.trim() ?? '';
        if (text.isEmpty) return;
        _messages.add(IntercomFloatMessage(
          nickname: (raw['nickname'] as String?)?.trim() ?? '인터컴',
          text: text,
        ));
      });
      socket.on('macro:event', (dynamic raw) {
        if (raw is! Map) return;
        final text = (raw['label'] as String?)?.trim() ?? '';
        if (text.isEmpty) return;
        _messages.add(IntercomFloatMessage(
          nickname: (raw['nickname'] as String?)?.trim() ?? '인터컴',
          text: text,
        ));
      });
      socket.onDisconnect((_) {
        _status.add('인터컴 연결 끊김');
      });
    } catch (e) {
      _status.add('인터컴 연결 실패');
      await stop();
    }
  }

  Future<void> stop() async {
    final s = _socket;
    _socket = null;
    if (s != null) {
      try {
        s.emit('room:leave');
      } catch (_) {}
      s.dispose();
    }
  }

  Future<void> dispose() async {
    await stop();
    await _messages.close();
    await _status.close();
  }

  Future<Map<String, dynamic>> _postJson(String url, Map<String, dynamic> body) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse(url)).timeout(const Duration(seconds: 12));
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(const Duration(seconds: 12));
      final text = await utf8.decodeStream(res);
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'ok': false, 'message': '응답 형식 오류'};
    } finally {
      client.close(force: true);
    }
  }
}
