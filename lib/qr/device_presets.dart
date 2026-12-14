/// 브리지와 공유하는 기기 카탈로그: 회사 → 제품 → 특성·기본값·세팅 안내.
/// (lte_ndi_bridge/src/shared/deviceCatalog.ts 와 동기화)

class SetupGuideStep {
  final String title;
  final String detail;
  const SetupGuideStep({required this.title, required this.detail});
}

class SetupFieldMap {
  final String deviceField;
  final String bridgeValue;
  final String? tip;
  const SetupFieldMap({
    required this.deviceField,
    required this.bridgeValue,
    this.tip,
  });
}

class UserFacingSetupGuide {
  final String summary;
  final List<SetupGuideStep> steps;
  final List<SetupFieldMap> fieldMap;
  final List<String> tips;
  const UserFacingSetupGuide({
    required this.summary,
    required this.steps,
    required this.fieldMap,
    required this.tips,
  });

  String formatFull({List<String> caveats = const []}) {
    final buf = StringBuffer(summary)..writeln()..writeln();
    for (final s in steps) {
      buf.writeln('【${s.title}】');
      buf.writeln(s.detail);
      buf.writeln();
    }
    buf.writeln('【필드 대응】');
    for (final f in fieldMap) {
      buf.writeln('· ${f.deviceField} → ${f.bridgeValue}${f.tip != null ? ' (${f.tip})' : ''}');
    }
    buf.writeln();
    buf.writeln('【참고】');
    for (final t in tips) {
      buf.writeln('· $t');
    }
    if (caveats.isNotEmpty) {
      buf.writeln();
      buf.writeln('【주의】');
      for (final c in caveats) {
        buf.writeln('· $c');
      }
    }
    return buf.toString().trim();
  }
}

class DeviceCharacteristics {
  final List<String> supportedProtocols;
  final int maxVideoBitrateKbps;
  final List<String> typicalResolutions;
  final List<int> typicalFps;
  final String bondingNoteKo;
  final String lanVsBondedKo;
  final List<String> authFieldsKo;
  final List<String> caveatsKo;

  const DeviceCharacteristics({
    required this.supportedProtocols,
    required this.maxVideoBitrateKbps,
    required this.typicalResolutions,
    required this.typicalFps,
    required this.bondingNoteKo,
    required this.lanVsBondedKo,
    required this.authFieldsKo,
    required this.caveatsKo,
  });
}

class BridgeDefaults {
  final String protocol; // srt | rtmp
  final String path;
  final String ndiName;
  final int recommendedBitrateKbps;
  final int width;
  final int height;
  final int fps;
  final int latencyMs;

  const BridgeDefaults({
    required this.protocol,
    required this.path,
    required this.ndiName,
    required this.recommendedBitrateKbps,
    required this.width,
    required this.height,
    required this.fps,
    this.latencyMs = 500,
  });
}

class DeviceProduct {
  final String id;
  final String companyId;
  final String label;
  final String blurbKo;
  final DeviceCharacteristics characteristics;
  final BridgeDefaults bridgeDefaults;
  final UserFacingSetupGuide userFacingSetupGuide;
  final bool editable;

  const DeviceProduct({
    required this.id,
    required this.companyId,
    required this.label,
    required this.blurbKo,
    required this.characteristics,
    required this.bridgeDefaults,
    required this.userFacingSetupGuide,
    this.editable = false,
  });

  /// 구 API 호환
  String get protocol => bridgeDefaults.protocol;
  String get path => bridgeDefaults.path;
  String get ndiName => bridgeDefaults.ndiName;
  int get recommendedBitrateKbps => bridgeDefaults.recommendedBitrateKbps;
}

class DeviceCompany {
  final String id;
  final String label;
  final String blurbKo;
  final List<String> productIds;

  const DeviceCompany({
    required this.id,
    required this.label,
    required this.blurbKo,
    required this.productIds,
  });
}

/// 하위 호환 별칭
typedef DevicePreset = DeviceProduct;

const kDeviceCompanies = <DeviceCompany>[
  DeviceCompany(
    id: 'liveu',
    label: 'LiveU',
    blurbKo: 'Solo / Solo PRO 계열 · LRT 본딩 · 포털에서 목적지 설정',
    productIds: ['liveu', 'liveu-plus'],
  ),
  DeviceCompany(
    id: 'teradek',
    label: 'Teradek',
    blurbKo: 'VidiU Go · 본체/웹 UI에서 RTMP(S) 직접 입력',
    productIds: ['vidiu-go'],
  ),
  DeviceCompany(
    id: 'yololiv',
    label: 'YoloLiv',
    blurbKo: 'YoloBox Pro · Platform 탭 Custom RTMP(S)',
    productIds: ['yolobox-pro'],
  ),
  DeviceCompany(
    id: 'apple',
    label: 'Apple',
    blurbKo: 'iPhone · LTE-Cam-Sender QR Direct',
    productIds: ['iphone'],
  ),
  DeviceCompany(
    id: 'samsung',
    label: 'Samsung',
    blurbKo: 'Galaxy · LTE-Cam-Sender QR Direct',
    productIds: ['galaxy'],
  ),
  DeviceCompany(
    id: 'android',
    label: 'Android',
    blurbKo: '기타 안드로이드 폰 · LTE-Cam-Sender QR Direct',
    productIds: ['android-phone'],
  ),
  DeviceCompany(
    id: 'custom',
    label: '기타 / Custom',
    blurbKo: '목록에 없는 인코더 · SRT/RTMP 직접 지정',
    productIds: ['custom'],
  ),
];

const kDeviceProducts = <DeviceProduct>[
  DeviceProduct(
    id: 'liveu',
    companyId: 'liveu',
    label: 'LiveU Solo (LU 계열)',
    blurbKo: '표준 Solo · RTMP Generic / SRT(클라우드) · 본딩 중심',
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['srt', 'rtmp', 'rtmps'],
      maxVideoBitrateKbps: 6000,
      typicalResolutions: ['1920x1080', '1280x720', '854x480'],
      typicalFps: [30, 60],
      bondingNoteKo:
          'LRT로 여러 회선을 묶어 LiveU 클라우드로 올린 뒤, 클라우드가 RTMP/SRT로 최종 목적지에 보냅니다.',
      lanVsBondedKo:
          '본딩(기본): 유닛→클라우드→목적지. RTMP Direct: 단일 회선 직접 송출. 브리지 LAN에는 RTMP Direct가 단순. SRT는 LRT·펌웨어 7.1+·클라우드 Caller.',
      authFieldsKo: [
        'Generic RTMP: URL + Stream Key',
        'SRT-OUT-Caller-Solo: srt://호스트:포트 + Stream ID + Latency',
      ],
      caveatsKo: [
        '목적지는 solo.liveu.tv 포털에서 설정합니다.',
        '총 비트레이트는 리질리언시로 비디오 목표보다 높을 수 있습니다.',
      ],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'srt',
      path: 'liveu',
      ndiName: 'LIVEU-IN',
      recommendedBitrateKbps: 3500,
      width: 1280,
      height: 720,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary:
          'LiveU Solo는 solo.liveu.tv에서 목적지를 만듭니다. 브리지 게시 URL·streamid를 Generic RTMP 또는 SRT Caller에 넣으세요. 이 폰 앱은 QR만 스캔하면 같은 path로 송출합니다.',
      steps: [
        SetupGuideStep(
          title: '1. 브리지 LiveU 연결·QR',
          detail: '브리지에서 LiveU Solo 추가 후 QR을 이 앱으로 스캔하거나, 아래에서 회사·제품을 고릅니다.',
        ),
        SetupGuideStep(
          title: '2. (하드웨어) 포털 목적지',
          detail:
              'Generic RTMP: Primary Ingress URL = rtmp://브리지:1935/liveu , Stream Key 입력. SRT: SRT-OUT-Caller-Solo에 srt://호스트:8890 와 Stream ID(QR streamid).',
        ),
        SetupGuideStep(
          title: '3. 비트레이트',
          detail: 'Advanced Profile에서 2500~3500kbps·720p30부터. Go Live 후 브리지 NDI LIVEU-IN 확인.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'Primary Ingress URL',
          bridgeValue: 'rtmp://<호스트>:1935/liveu',
        ),
        SetupFieldMap(
          deviceField: 'Stream ID (SRT)',
          bridgeValue: 'QR의 streamid',
          tip: '그대로 복사',
        ),
      ],
      tips: [
        '목적지 설정은 현장 전에 포털에서.',
        '폰 Cam Sender는 하드웨어 Solo 대신 QR 송출용입니다.',
      ],
    ),
  ),
  DeviceProduct(
    id: 'liveu-plus',
    companyId: 'liveu',
    label: 'LiveU Plus / Solo PRO',
    blurbKo: '고비트레이트·HEVC(PRO)·SRT 존',
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['srt', 'rtmp', 'rtmps'],
      maxVideoBitrateKbps: 8000,
      typicalResolutions: ['1920x1080', '1280x720', '3840x2160'],
      typicalFps: [30, 60],
      bondingNoteKo: 'Solo와 동일 LRT. Solo PRO는 SRT 존·HEVC 선택 가능.',
      lanVsBondedKo: '고화질은 업링크·구독 존 확인. 브리지 path는 liveu-plus.',
      authFieldsKo: ['Generic RTMP', 'SRT-OUT-Caller-Solo (+ Codec)'],
      caveatsKo: [
        '앱의 “Plus” 프리셋은 Solo PRO급 기본값입니다.',
        '브리지 NDI는 LIVEU-PLUS-IN.',
      ],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'srt',
      path: 'liveu-plus',
      ndiName: 'LIVEU-PLUS-IN',
      recommendedBitrateKbps: 5500,
      width: 1920,
      height: 1080,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary: 'Solo PRO/고사양 LiveU용. path liveu-plus · NDI LIVEU-PLUS-IN. 포털 설정은 Solo와 같고 비트레이트·코덱만 올립니다.',
      steps: [
        SetupGuideStep(
          title: '1. Plus 연결',
          detail: '회사 LiveU → Plus/PRO 선택. QR 또는 수동 연결.',
        ),
        SetupGuideStep(
          title: '2. 포털',
          detail: 'RTMP rtmp://호스트:1935/liveu-plus 또는 SRT Caller + streamid. Codec은 H.264 권장.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'URL / Stream ID',
          bridgeValue: 'liveu-plus 경로 · QR streamid',
        ),
      ],
      tips: ['안정이 우선이면 720p·3500kbps로 내리세요.'],
    ),
  ),
  DeviceProduct(
    id: 'vidiu-go',
    companyId: 'teradek',
    label: 'VidiU Go',
    blurbKo: '본체·웹 UI RTMP/RTMPS · 네이티브 SRT 송출 없음',
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['rtmp', 'rtmps'],
      maxVideoBitrateKbps: 12000,
      typicalResolutions: ['1920x1080', '1280x720', '960x540'],
      typicalFps: [30, 60, 24],
      bondingNoteKo: '직접 RTMP는 단일 회선. 본딩·SRT는 Teradek Core 경유.',
      lanVsBondedKo: 'Broadcast → RTMP/RTMPS에 서버 URL·키. HD 프리셋=720p 5Mbps.',
      authFieldsKo: ['RTMP/RTMPS Server URL', 'Stream Key'],
      caveatsKo: [
        '네이티브 SRT 없음.',
        'Core 후 HEVC면 H.264로 복귀.',
        '업로드의 ~70% 이하 비트레이트 권장.',
      ],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'rtmp',
      path: 'vidiu',
      ndiName: 'VIDIU-IN',
      recommendedBitrateKbps: 3500,
      width: 1280,
      height: 720,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary:
          'VidiU Go: Settings > Broadcast > Platform에서 RTMP/RTMPS(구 Manual). URL rtmp://브리지:1935/vidiu , Stream에 키. Quality는 HD 또는 Custom 720p·3500kbps.',
      steps: [
        SetupGuideStep(
          title: '1. 브리지·QR',
          detail: 'Teradek → VidiU Go. 폰은 QR 스캔으로 동일 path 송출.',
        ),
        SetupGuideStep(
          title: '2. 웹 UI',
          detail: '전면 Info IP로 브라우저 → Broadcast → RTMP/RTMPS → Apply → Broadcast.',
        ),
        SetupGuideStep(
          title: '3. Quality',
          detail: 'HD(720p 5M) 또는 Custom 1280x720 @30 · 3500kbps · H.264.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'Server URL',
          bridgeValue: 'rtmp://<호스트>:1935/vidiu',
        ),
        SetupFieldMap(
          deviceField: 'Stream',
          bridgeValue: '스트림 키 / path',
        ),
      ],
      tips: ['1080p는 Custom으로. Best=12Mbps는 업로드가 충분할 때만.'],
    ),
  ),
  DeviceProduct(
    id: 'yolobox-pro',
    companyId: 'yololiv',
    label: 'YoloBox Pro',
    blurbKo: 'Platform 탭 Custom RTMP(S) · SRT는 주로 입력',
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['rtmp', 'rtmps'],
      maxVideoBitrateKbps: 8000,
      typicalResolutions: ['1920x1080', '1280x720'],
      typicalFps: [30, 60],
      bondingNoteKo: '본딩은 옵션 구독인 경우가 많음. 기본은 RTMP(S) 송출.',
      lanVsBondedKo: '출력은 Custom RTMP(S)가 확실. SRT 출력은 펌웨어별 불명확.',
      authFieldsKo: ['Server URL', 'Stream Key'],
      caveatsKo: [
        '직접 입력 또는 이메일/YoloCast로 목적지 추가.',
        '송출 코덱 H.264 권장.',
      ],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'rtmp',
      path: 'yolobox',
      ndiName: 'YOLOBOX-IN',
      recommendedBitrateKbps: 4000,
      width: 1920,
      height: 1080,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary:
          '라이브 이벤트 → Platform → + → RTMP(S). Server URL rtmp://브리지:1935/yolobox , Stream Key 입력. H.264 · 1080p30 · ~4000kbps.',
      steps: [
        SetupGuideStep(
          title: '1. 브리지 YOLOBOX',
          detail: 'YoloLiv → YoloBox Pro 연결·QR.',
        ),
        SetupGuideStep(
          title: '2. Platform RTMP',
          detail: '직접 입력 또는 Send the Link/YoloCast에 URL·Key. Ready 후 Go Live.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'Server URL',
          bridgeValue: 'rtmp://<호스트>:1935/yolobox',
        ),
        SetupFieldMap(
          deviceField: 'Stream Key',
          bridgeValue: '브리지 키',
          tip: 'URL과 Key를 바꾸지 마세요',
        ),
      ],
      tips: ['이메일이 없으면 스팸함·다른 브라우저.'],
    ),
  ),
  DeviceProduct(
    id: 'iphone',
    companyId: 'apple',
    label: 'iPhone (LTE-Cam-Sender)',
    blurbKo: '아이폰 · QR Direct · 안정성 우선 720p',
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['rtmp', 'srt'],
      maxVideoBitrateKbps: 6000,
      typicalResolutions: ['1280x720', '960x540', '640x360', '1920x1080'],
      typicalFps: [30, 24],
      bondingNoteKo: '본딩 없음. Wi‑Fi/LTE 단일 경로. 안정성 우선.',
      lanVsBondedKo: 'Direct QR(RTMP) 권장. Relay는 고급.',
      authFieldsKo: ['QR에 호스트·path 포함', 'Direct 보통 인증 없음'],
      caveatsKo: [
        '카메라·마이크 권한 필요',
        '백그라운드·저전력 모드가 송출을 끊을 수 있음',
        '저화질 프리셋 선택 가능',
      ],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'rtmp',
      path: 'iphone',
      ndiName: 'IPHONE-IN',
      recommendedBitrateKbps: 1800,
      width: 1280,
      height: 720,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary: '브리지 Direct QR을 스캔해 아이폰에서 송출합니다. 기본 720p·1.8Mbps.',
      steps: [
        SetupGuideStep(
          title: '1. 브리지 Apple → iPhone',
          detail: 'Direct 시작 후 QR 표시. path iphone · NDI IPHONE-IN.',
        ),
        SetupGuideStep(
          title: '2. 이 앱에서 QR 스캔',
          detail: '카메라/마이크 허용 → 송출. 저장 목록에 장비가 남습니다.',
        ),
        SetupGuideStep(
          title: '3. 끊기면 저화질',
          detail: '540p/360p 등 낮은 프리셋으로 안정성을 우선하세요.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'QR Direct',
          bridgeValue: 'host · 1935 · path iphone · rtmp',
        ),
        SetupFieldMap(
          deviceField: 'NDI',
          bridgeValue: 'IPHONE-IN',
        ),
      ],
      tips: ['송출 중 앱을 앞에 두세요.', '기억된 장비로 재연결 가능.'],
    ),
  ),
  DeviceProduct(
    id: 'galaxy',
    companyId: 'samsung',
    label: 'Galaxy (LTE-Cam-Sender)',
    blurbKo: '갤럭시 · QR Direct · 안정성 우선 720p',
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['rtmp', 'srt'],
      maxVideoBitrateKbps: 6000,
      typicalResolutions: ['1280x720', '960x540', '640x360', '1920x1080'],
      typicalFps: [30, 24],
      bondingNoteKo: '본딩 없음. 배터리 최적화 예외 권장.',
      lanVsBondedKo: 'Direct QR(RTMP). 같은 Wi‑Fi/Tailscale.',
      authFieldsKo: ['QR Direct', 'Direct 보통 인증 없음'],
      caveatsKo: [
        '배터리 사용량 제한 없음으로 설정',
        '저화질 프리셋 선택 가능',
      ],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'rtmp',
      path: 'galaxy',
      ndiName: 'GALAXY-IN',
      recommendedBitrateKbps: 1800,
      width: 1280,
      height: 720,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary: '브리지 Direct QR을 갤럭시에서 스캔합니다. 기본 720p·1.8Mbps.',
      steps: [
        SetupGuideStep(
          title: '1. 브리지 Samsung → Galaxy',
          detail: 'path galaxy · NDI GALAXY-IN · Direct QR.',
        ),
        SetupGuideStep(
          title: '2. 권한·배터리',
          detail: '카메라/마이크 허용, 배터리 최적화 예외.',
        ),
        SetupGuideStep(
          title: '3. 스캔·송출',
          detail: 'QR 스캔 후 송출. 끊기면 저화질.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'QR Direct',
          bridgeValue: 'path galaxy · rtmp · 1935',
        ),
        SetupFieldMap(
          deviceField: 'NDI',
          bridgeValue: 'GALAXY-IN',
        ),
      ],
      tips: ['원 UI 절전이 강하면 화면 켠 채 송출.'],
    ),
  ),
  DeviceProduct(
    id: 'android-phone',
    companyId: 'android',
    label: 'Android 폰 (LTE-Cam-Sender)',
    blurbKo: '기타 안드로이드 · QR Direct · 안정성 우선',
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['rtmp', 'srt'],
      maxVideoBitrateKbps: 6000,
      typicalResolutions: ['1280x720', '960x540', '640x360', '1920x1080'],
      typicalFps: [30, 24],
      bondingNoteKo: '본딩 없음. OEM 절전 예외 확인.',
      lanVsBondedKo: 'Direct QR 권장.',
      authFieldsKo: ['QR Direct'],
      caveatsKo: ['저화질 프리셋 선택 가능', '제조사별 권한 메뉴 상이'],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'rtmp',
      path: 'android',
      ndiName: 'ANDROID-IN',
      recommendedBitrateKbps: 1500,
      width: 1280,
      height: 720,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary: '목록에 없는 안드로이드 폰용. Direct QR · 기본 1.5Mbps.',
      steps: [
        SetupGuideStep(
          title: '1. 브리지 Android → Android 폰',
          detail: 'path android · NDI ANDROID-IN.',
        ),
        SetupGuideStep(
          title: '2. QR 스캔·송출',
          detail: '권한 허용 후 스캔. 끊기면 저화질.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'QR Direct',
          bridgeValue: 'path android',
        ),
        SetupFieldMap(
          deviceField: 'NDI',
          bridgeValue: 'ANDROID-IN',
        ),
      ],
      tips: ['아이폰/갤럭시면 해당 회사 제품을 쓰세요.'],
    ),
  ),
  DeviceProduct(
    id: 'custom',
    companyId: 'custom',
    label: 'Custom',
    blurbKo: '미등록 장비 · 프로토콜·path·NDI 직접',
    editable: true,
    characteristics: DeviceCharacteristics(
      supportedProtocols: ['srt', 'rtmp', 'rtmps'],
      maxVideoBitrateKbps: 12000,
      typicalResolutions: ['1920x1080', '1280x720', '854x480'],
      typicalFps: [30, 60],
      bondingNoteKo: '제조사 문서 따름.',
      lanVsBondedKo: 'Direct: SRT 8890 / RTMP 1935. Relay: 테넌트 인증.',
      authFieldsKo: ['RTMP URL+Key', 'SRT URL+streamid'],
      caveatsKo: ['path·NDI가 다른 연결과 겹치지 않게.'],
    ),
    bridgeDefaults: BridgeDefaults(
      protocol: 'srt',
      path: 'custom',
      ndiName: 'CUSTOM-IN',
      recommendedBitrateKbps: 2500,
      width: 1280,
      height: 720,
      fps: 30,
    ),
    userFacingSetupGuide: UserFacingSetupGuide(
      summary: 'Custom으로 프로토콜·path를 정한 뒤 장비 커스텀 목적지에 브리지 URL을 넣습니다.',
      steps: [
        SetupGuideStep(
          title: '1. Custom 값 입력',
          detail: '프로토콜·호스트·path·NDI를 맞춥니다.',
        ),
        SetupGuideStep(
          title: '2. 장비에 동일 값',
          detail: '제조사 매뉴얼의 RTMP/SRT 칸에 복사.',
        ),
      ],
      fieldMap: [
        SetupFieldMap(
          deviceField: 'URL / Key',
          bridgeValue: '게시 URL · streamid/path',
        ),
      ],
      tips: ['가능하면 정식 모델 프리셋을 쓰세요.'],
    ),
  ),
];

/// 구 이름 호환
const kDevicePresets = kDeviceProducts;

DeviceCompany companyById(String? id) {
  for (final c in kDeviceCompanies) {
    if (c.id == id) return c;
  }
  return kDeviceCompanies.last;
}

DeviceProduct productById(String? id) {
  for (final p in kDeviceProducts) {
    if (p.id == id) return p;
  }
  return kDeviceProducts.last;
}

/// 구 API
DeviceProduct presetById(String? id) => productById(id);

List<DeviceProduct> productsForCompany(String? companyId) {
  final co = companyById(companyId);
  return co.productIds.map(productById).toList();
}

String companyIdForDevice(String? deviceType) => productById(deviceType).companyId;
