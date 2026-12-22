import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/intercom/intercom_join.dart';

void main() {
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
