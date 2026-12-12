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

## 꼭 지킬 것

- 기본 UX는 **QR 스캔 → 송출**. IP 수동 입력은 고급만.
- 토큰·비밀은 git에 넣지 않음. n8n/Firebase 이름은 `[LTE_Cam_Sender]_` 말머리.
- TestFlight/서명 배포는 사용자가 요청할 때만.
