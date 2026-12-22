import 'package:shared_preferences/shared_preferences.dart';

/// 기존 스마트인터컴과 같은 Funnel 호스트. 화면에는 주소를 필수로 두지 않음.
const defaultIntercomSignalingUrl = 'https://juns-macmini.tail894959.ts.net';

/// 인터컴 설정. 비밀번호·서버 주소는 기기 SharedPreferences에만 둡니다.
class IntercomStore {
  static const _enabled = 'intercom_enabled';
  static const _nickname = 'intercom_nickname';
  static const _secret = 'intercom_invite_secret';
  static const _affiliation = 'intercom_affiliation';
  static const _url = 'intercom_signaling_url';

  Future<IntercomSettings> load() async {
    final p = await SharedPreferences.getInstance();
    final savedUrl = (p.getString(_url) ?? '').trim();
    return IntercomSettings(
      enabled: p.getBool(_enabled) ?? false,
      nickname: p.getString(_nickname) ?? '',
      inviteSecret: p.getString(_secret) ?? '',
      affiliation: p.getString(_affiliation) ?? 'crew-video',
      signalingUrl: savedUrl.isEmpty ? defaultIntercomSignalingUrl : savedUrl,
    );
  }

  Future<void> save(IntercomSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_enabled, s.enabled);
    await p.setString(_nickname, s.nickname);
    await p.setString(_secret, s.inviteSecret);
    await p.setString(_affiliation, s.affiliation);
    await p.setString(_url, s.signalingUrl.trim().isEmpty ? defaultIntercomSignalingUrl : s.signalingUrl);
  }
}

class IntercomSettings {
  bool enabled;
  String nickname;
  String inviteSecret;
  String affiliation;
  String signalingUrl;
  String roomId;

  IntercomSettings({
    required this.enabled,
    required this.nickname,
    required this.inviteSecret,
    required this.affiliation,
    required this.signalingUrl,
    this.roomId = '',
  });

  String get resolvedNickname {
    final n = nickname.trim();
    return n.isEmpty ? 'CAM' : n;
  }

  String get resolvedUrl {
    final u = signalingUrl.trim().replaceAll(RegExp(r'/$'), '');
    return u.isEmpty ? defaultIntercomSignalingUrl : u;
  }

  /// 비밀번호만 맞으면 입장. 이름·소속·서버는 비워도 됨.
  bool get canJoin => enabled && inviteSecret.trim().length >= 4;
}
