import 'package:shared_preferences/shared_preferences.dart';

/// 인터컴 설정. 비밀번호·서버 주소는 기기 SharedPreferences에만 둡니다.
class IntercomStore {
  static const _enabled = 'intercom_enabled';
  static const _nickname = 'intercom_nickname';
  static const _secret = 'intercom_invite_secret';
  static const _affiliation = 'intercom_affiliation';
  static const _url = 'intercom_signaling_url';

  Future<IntercomSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return IntercomSettings(
      enabled: p.getBool(_enabled) ?? false,
      nickname: p.getString(_nickname) ?? '',
      inviteSecret: p.getString(_secret) ?? '',
      affiliation: p.getString(_affiliation) ?? 'crew-video',
      signalingUrl: p.getString(_url) ?? '',
    );
  }

  Future<void> save(IntercomSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_enabled, s.enabled);
    await p.setString(_nickname, s.nickname);
    await p.setString(_secret, s.inviteSecret);
    await p.setString(_affiliation, s.affiliation);
    await p.setString(_url, s.signalingUrl);
  }
}

class IntercomSettings {
  bool enabled;
  String nickname;
  String inviteSecret;
  String affiliation;
  String signalingUrl;

  IntercomSettings({
    required this.enabled,
    required this.nickname,
    required this.inviteSecret,
    required this.affiliation,
    required this.signalingUrl,
  });

  bool get canJoin =>
      enabled &&
      nickname.trim().isNotEmpty &&
      inviteSecret.trim().length >= 4 &&
      signalingUrl.trim().isNotEmpty;
}
