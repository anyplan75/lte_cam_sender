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

/// 기존 인터컴 게스트 입장:
/// POST /api/join-token → Socket.IO room:join → caption:text / macro:event
/// 비밀번호만 필수. 같은 비밀번호 방이 여러 개면 목록을 돌려 고르게 함.
class IntercomClient {
  io.Socket? _socket;
  final _messages = StreamController<IntercomFloatMessage>.broadcast();
  final _status = StreamController<String>.broadcast();
  final _rooms = StreamController<List<String>>.broadcast();
  IntercomSettings? _last;

  Stream<IntercomFloatMessage> get messages => _messages.stream;
  Stream<String> get status => _status.stream;
  Stream<List<String>> get roomChoices => _rooms.stream;

  Future<void> start(IntercomSettings s, {String? roomId}) async {
    await stop();
    _last = s;
    if (!s.canJoin) {
      _status.add('인터컴: 초대 비밀번호(4자 이상)를 설정에서 확인하세요');
      return;
    }
    final base = s.resolvedUrl;
    _status.add('인터컴 입장 중…');
    try {
      final payload = <String, dynamic>{
        'inviteSecret': s.inviteSecret.trim(),
      };
      final picked = (roomId ?? s.roomId).trim().toUpperCase();
      if (picked.isNotEmpty) payload['roomId'] = picked;
      final tokenBody = await _postJson('$base/api/join-token', payload);
      if (tokenBody['code'] == 'invite_overlap') {
        final rooms = <String>[];
        final raw = tokenBody['rooms'];
        if (raw is List) {
          for (final item in raw) {
            if (item is Map && item['roomId'] != null) {
              final id = item['roomId'].toString().trim().toUpperCase();
              if (id.isNotEmpty) rooms.add(id);
            }
          }
        }
        _rooms.add(rooms);
        _status.add((tokenBody['message'] as String?) ?? '같은 비밀번호의 방이 여러 개입니다. 목록에서 고르세요');
        return;
      }
      _rooms.add(const []);
      final token = tokenBody['token'] as String?;
      final resolvedRoom = (tokenBody['roomId'] as String?)?.trim().toUpperCase();
      if (token == null || resolvedRoom == null || resolvedRoom.isEmpty) {
        _status.add((tokenBody['message'] as String?) ?? '입장 티켓을 받지 못했습니다');
        return;
      }
      final spec = intercomJoinSpec(s.affiliation);
      final nick = s.resolvedNickname;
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
        'roomId': resolvedRoom,
        'nickname': nick,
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
      _status.add('인터컴 연결 · $nick · ${spec.label}');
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

  Future<void> pickRoom(String roomId) async {
    final s = _last;
    if (s == null) return;
    await start(s, roomId: roomId);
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
    await _rooms.close();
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
