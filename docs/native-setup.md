# 네이티브 송출 연결 안내 (RootEncoder / HaishinKit)

Flutter UI·QR·채널과 Android/iOS 네이티브 인코더가 연결되어 있습니다.

## Android — RootEncoder

- 의존성: `com.github.pedroSG94.RootEncoder:library:2.8.2` (JitPack)
- 구현: `android/.../StreamPlugin.kt` — `SrtCamera2` / `RtmpCamera2`
- SRT: `srt://host:8890?streamid=publish:…`
- RTMP: `rtmp://host:1935/path?user=&pass=`
- 실패 코드: `auth_failed` · `stream_timeout` · `port_blocked` · `host_unreachable`
- JDK 17: `docs/jdk-install.md` 참고 (`openjdk@17` / `JAVA_HOME`)
- 디버그 APK: `flutter build apk --debug` → `build/app/outputs/flutter-apk/app-debug.apk`

맥미니 SDK: `ANDROID_HOME=/opt/homebrew/share/android-commandlinetools`  
NDK는 설치된 `26.1.10909125`를 쓰도록 `android/app/build.gradle.kts`에 고정했습니다.

## iOS — HaishinKit

- CocoaPods (git 태그 `2.0.8`): `HaishinKit` + `SRTHaishinKit`
- 맥미니: `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (CLT만 잡히면 `objective_c` 훅·SDK 실패). `scripts/bin/xcrun` 래퍼 또는 `ios/.xcode.env.local` 참고
- 구현: `ios/Runner/StreamPlugin.swift` — `MediaMixer` + SRT/RTMP publish
- 카메라·마이크 권한: `Info.plist` `NSCameraUsageDescription` / `NSMicrophoneUsageDescription`
- 빌드: `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 후 `flutter build ios --debug --no-codesign`

## Direct 점검 순서

1. 맥에서 LTE-NDI-Bridge **Direct 시작**
2. QR(SRT) 표시 → 폰 스캔
3. GO LIVE → 브리지 LiveU LED 송출 · NDI `LIVEU-IN` 확인
