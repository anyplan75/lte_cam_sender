import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/intercom/intercom_join.dart';
import 'package:lte_cam_sender/services/intercom_store.dart';

void main() {
  test('이름·전화·비밀번호·초대 비밀번호가 있으면 입장 가능', () {
    final s = IntercomSettings(
      enabled: true,
      nickname: '캠1',
      phone: '010-1234-5678',
      password: 'pass',
      inviteSecret: 'abcd',
      affiliation: 'crew-video',
      signalingUrl: '',
    );
    expect(s.canJoin, isTrue);
    expect(s.resolvedPhone, '01012345678');
    expect(s.resolvedNickname, '캠1');
  });

  test('이름만 있고 전화번호가 없으면 입장 불가', () {
    final s = IntercomSettings(
      enabled: true,
      nickname: '캠1',
      phone: '123',
      password: 'pass',
      inviteSecret: 'abcd',
      affiliation: 'crew-video',
      signalingUrl: '',
    );
    expect(s.canJoin, isFalse);
  });

  test('비밀번호가 짧으면 입장 불가', () {
    final s = IntercomSettings(
      enabled: true,
      nickname: 'CAM1',
      phone: '01012345678',
      password: 'ab',
      inviteSecret: 'abcd',
      affiliation: 'crew-video',
      signalingUrl: defaultIntercomSignalingUrl,
    );
    expect(s.canJoin, isFalse);
  });

  test('초대 비밀번호가 짧으면 입장 불가', () {
    final s = IntercomSettings(
      enabled: true,
      nickname: 'CAM1',
      phone: '01012345678',
      password: 'pass',
      inviteSecret: 'ab',
      affiliation: 'crew-video',
      signalingUrl: defaultIntercomSignalingUrl,
    );
    expect(s.canJoin, isFalse);
  });

  test('팀원·영상은 crew / VIDEO / 가지 2', () {
    final s = intercomJoinSpec('crew-video');
    expect(s.role, 'crew');
    expect(s.channel, 'VIDEO');
    expect(s.branchPath, '2');
  });

  test('영상감독은 mid / VIDEO', () {
    final s = intercomJoinSpec('video');
    expect(s.role, 'mid');
    expect(s.channel, 'VIDEO');
    expect(s.branchPath, '2');
  });
}
