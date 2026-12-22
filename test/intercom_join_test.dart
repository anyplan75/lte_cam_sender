import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/intercom/intercom_join.dart';
import 'package:lte_cam_sender/services/intercom_store.dart';

void main() {
  test('비밀번호만 있으면 입장 가능', () {
    final s = IntercomSettings(
      enabled: true,
      nickname: '',
      inviteSecret: 'abcd',
      affiliation: 'crew-video',
      signalingUrl: '',
    );
    expect(s.canJoin, isTrue);
    expect(s.resolvedNickname, 'CAM');
  });

  test('비밀번호가 짧으면 입장 불가', () {
    final s = IntercomSettings(
      enabled: true,
      nickname: 'CAM1',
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
