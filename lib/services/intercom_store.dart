import 'package:shared_preferences/shared_preferences.dart';

/// 기존 스마트인터컴과 같은 Funnel 호스트. 화면에는 주소를 필수로 두지 않음.
const defaultIntercomSignalingUrl = 'https://juns-macmini.tail894959.ts.net';

/// 전화번호에서 숫자만 남김. 10~11자리가 아니면 빈 문자열.
String digitsPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 10 || digits.length > 11) return '';
  return digits;
}

/// 인터컴 설정. 비밀번호·서버 주소는 기기 SharedPreferences에만 둡니다.
class IntercomStore {
  static const _enabled = 'intercom_enabled';
  static const _nickname = 'intercom_nickname';
  static const _phone = 'intercom_phone';
  static const _password = 'intercom_password';
  static const _secret = 'intercom_invite_secret';
  static const _affiliation = 'intercom_affiliation';
  static const _url = 'intercom_signaling_url';

  Future<IntercomSettings> load() async {
    final p = await SharedPreferences.getInstance();
    final savedUrl = (p.getString(_url) ?? '').trim();
    return IntercomSettings(
      enabled: p.getBool(_enabled) ?? false,
      nickname: p.getString(_nickname) ?? '',
      phone: p.getString(_phone) ?? '',
      password: p.getString(_password) ?? '',
      inviteSecret: p.getString(_secret) ?? '',
      affiliation: p.getString(_affiliation) ?? 'crew-video',
      signalingUrl: savedUrl.isEmpty ? defaultIntercomSignalingUrl : savedUrl,
    );
  }

  Future<void> save(IntercomSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_enabled, s.enabled);
    await p.setString(_nickname, s.nickname);
    await p.setString(_phone, s.phone);
    await p.setString(_password, s.password);
    await p.setString(_secret, s.inviteSecret);
    await p.setString(_affiliation, s.affiliation);
    await p.setString(_url, s.signalingUrl.trim().isEmpty ? defaultIntercomSignalingUrl : s.signalingUrl);
  }
}

class IntercomSettings {
  bool enabled;
  String nickname;
  String phone;
  String password;
  String inviteSecret;
  String affiliation;
  String signalingUrl;
  String roomId;

  IntercomSettings({
    required this.enabled,
    required this.nickname,
    this.phone = '',
    this.password = '',
    required this.inviteSecret,
    required this.affiliation,
    required this.signalingUrl,
    this.roomId = '',
  });

  String get resolvedNickname {
    final n = nickname.trim();
    return n.isEmpty ? 'CAM' : n;
  }

  String get resolvedPhone => digitsPhone(phone);

  String get resolvedUrl {
    final u = signalingUrl.trim().replaceAll(RegExp(r'/$'), '');
    return u.isEmpty ? defaultIntercomSignalingUrl : u;
  }

  /// 이름·전화번호·비밀번호와 초대 비밀번호가 맞아야 입장.
  bool get canJoin =>
      enabled &&
      nickname.trim().isNotEmpty &&
      resolvedPhone.isNotEmpty &&
      password.trim().length >= 4 &&
      inviteSecret.trim().length >= 4;
}
