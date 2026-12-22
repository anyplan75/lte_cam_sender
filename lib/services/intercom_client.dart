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

/// 스마트인터컴 입장:
/// POST /api/login { name, phone, password } → POST /api/join-token
/// → Socket.IO room:join(loginToken) → caption:text / macro:event
/// 비밀번호·전화번호가 여러 방에 해당할 때만 목록을 돌려 고르게 함.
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
      _status.add('인터컴: 이름·전화번호·비밀번호를 설정에서 확인하세요');
      return;
    }
    final base = s.resolvedUrl;
    _status.add('인터컴 입장 중…');
    try {
      final loginBody = await _postJson('$base/api/login', {
        'name': s.nickname.trim(),
        'phone': s.resolvedPhone,
        'password': s.password.trim(),
      });
      final loginToken = loginBody['token'] as String?;
      final loginName = (loginBody['name'] as String?)?.trim();
      if (loginToken == null || loginToken.isEmpty) {
        _status.add((loginBody['message'] as String?) ?? '이름·전화번호·비밀번호를 확인하세요');
        return;
      }
      final payload = <String, dynamic>{
        'name': s.nickname.trim(),
        'phone': s.resolvedPhone,
        'password': s.password.trim(),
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
        _status.add((tokenBody['message'] as String?) ?? '비밀번호와 전화번호가 여러 방에 해당합니다. 목록에서 고르세요');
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
      final nick = (loginName != null && loginName.isNotEmpty) ? loginName : s.resolvedNickname;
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
        'loginToken': loginToken,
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
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        if (res.statusCode == 404) {
          return {'ok': false, 'message': '인터컴 서버가 이름·전화번호·비밀번호 로그인을 아직 받지 않습니다'};
        }
      }
      return {'ok': false, 'message': '응답 형식 오류'};
    } finally {
      client.close(force: true);
    }
  }
}
