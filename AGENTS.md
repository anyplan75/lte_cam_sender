# LTE-Cam-Sender — 에이전트 안내

현장 폰에서 SRT/RTMP로 LTE-NDI-Bridge(MediaMTX)에 송출하는 Flutter 앱입니다.

## 먼저 읽을 것

1. `전체구조안내서.md`
2. `작업인계.md`
3. `docs/native-setup.md` — RootEncoder / HaishinKit
4. 브리지 저장소의 `src/shared/qrSchema.ts` (QR JSON 스키마 원본)

## 실행

```bash
export PATH="$HOME/Dev/.tools/flutter/bin:$PATH"   # 맥미니 로컬 Flutter
cd ~/Dev/LTE-Cam-Sender
flutter pub get
flutter test
flutter run
```

## 전역 앱 보호 및 아키텍처 절대 규칙

1. **릴레이 자격 증명:** QR의 `ticketId`가 있으면 GO LIVE 직전 `redeemBaseUrl`로 교환. 장기 토큰을 SharedPreferences 평문에 두지 않음(`flutter_secure_storage`).
2. **Direct는 오프라인:** 티켓/API 없이 LAN·Tailscale QR만으로 송출 가능해야 함.
3. **릴리즈 빌드:** `--obfuscate --split-debug-info=…` 사용. 심볼은 사내만 보관.
4. **Android 서명:** release는 debug 키 금지. `android/key.properties`(git 제외) 사용.
5. **OSS:** `NOTICE` · HaishinKit(BSD) · RootEncoder(Apache-2.0) 고지 유지.
6. **카탈로그:** 번들 `device_presets.dart` 폴백 + 선택적 원격 캐시.

## 꼭 지킬 것

- 기본 UX는 **QR 스캔 → 송출**. IP 수동 입력은 고급만.
- 토큰·비밀은 git에 넣지 않음. n8n/Firebase 이름은 `[LTE_Cam_Sender]_` 말머리.
- TestFlight/서명 배포는 사용자가 요청할 때만.
