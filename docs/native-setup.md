# 네이티브 송출 연결 안내 (RootEncoder / HaishinKit)

Flutter UI·QR·채널은 준비되어 있습니다. 실제 인코더는 아래 라이브러리를 붙입니다.

## Android — RootEncoder

1. `android/app/build.gradle` 에 RootEncoder(또는 pedroSG94/RootEncoder) 의존성 추가
2. `StreamPlugin.kt` 의 `start` 에서:
   - SRT Caller: `srt://host:8890?streamid=publish:…`
   - RTMP: `rtmp://host:1935/path?user=&pass=`
3. 통계(비트레이트·재전송·드롭)를 EventChannel 로 전송
4. 카메라 렌즈 전환·AE/AF·WB 잠금은 Camera2 / CameraX API와 연동

## iOS — HaishinKit

1. Xcode / SPM 또는 CocoaPods 로 HaishinKit 추가
2. `StreamPlugin.swift` 의 `start` 에서 SRT/RTMP 퍼블리시
3. 열·배터리 경고는 ProcessInfo / UIDevice 로 EventChannel 에 실어 보냄

## Direct 점검 순서

1. 맥에서 LTE-NDI-Bridge **Direct 시작**
2. QR(SRT) 표시 → 폰 스캔
3. GO LIVE → 브리지 LiveU LED 송출 · NDI `LIVEU-IN` 확인
