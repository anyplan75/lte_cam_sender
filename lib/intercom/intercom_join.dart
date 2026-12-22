/// 스마트인터컴 게스트 입장 — 기존 앱과 같은 소속(역할) 선택지.
/// 서버 주소·비밀번호는 여기 두지 않습니다.

class IntercomJoinSpec {
  final String role;
  final String channel;
  final String? branchPath;
  final String label;
  const IntercomJoinSpec({
    required this.role,
    required this.channel,
    this.branchPath,
    required this.label,
  });
}

const intercomAffiliations = <Map<String, String>>[
  {'id': 'video', 'label': '영상감독'},
  {'id': 'audio', 'label': '음향감독'},
  {'id': 'lighting', 'label': '조명감독'},
  {'id': 'floor', 'label': '무대감독'},
  {'id': 'crew-video', 'label': '팀원 · 영상'},
  {'id': 'crew-audio', 'label': '팀원 · 음향'},
  {'id': 'crew-lighting', 'label': '팀원 · 조명'},
  {'id': 'crew-floor', 'label': '팀원 · 무대'},
];

IntercomJoinSpec intercomJoinSpec(String affiliation) {
  switch (affiliation) {
    case 'video':
      return const IntercomJoinSpec(role: 'mid', channel: 'VIDEO', branchPath: '2', label: '영상감독');
    case 'audio':
      return const IntercomJoinSpec(role: 'mid', channel: 'AUDIO', branchPath: '1', label: '음향감독');
    case 'lighting':
      return const IntercomJoinSpec(role: 'mid', channel: 'LIGHT', branchPath: '3', label: '조명감독');
    case 'floor':
      return const IntercomJoinSpec(role: 'mid', channel: 'FLOOR', branchPath: '4', label: '무대감독');
    case 'crew-audio':
      return const IntercomJoinSpec(role: 'crew', channel: 'AUDIO', branchPath: '1', label: '팀원 · 음향');
    case 'crew-lighting':
      return const IntercomJoinSpec(role: 'crew', channel: 'LIGHT', branchPath: '3', label: '팀원 · 조명');
    case 'crew-floor':
      return const IntercomJoinSpec(role: 'crew', channel: 'FLOOR', branchPath: '4', label: '팀원 · 무대');
    case 'crew-video':
    default:
      return const IntercomJoinSpec(role: 'crew', channel: 'VIDEO', branchPath: '2', label: '팀원 · 영상');
  }
}
