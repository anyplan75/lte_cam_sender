# LTE-Cam-Sender

현장 폰 → LTE-NDI-Bridge MediaMTX 송출 (SRT/RTMP).

**기본 흐름:** 브리지 Direct QR 스캔 → 송출 준비 → GO LIVE. IP 수동 입력은「고급」만.

```bash
export PATH="$HOME/Dev/.tools/flutter/bin:$PATH"
cd ~/Dev/LTE-Cam-Sender
flutter pub get && flutter test && flutter run
```

자세한 내용: `전체구조안내서.md`, `docs/qr-schema.md`, `docs/native-setup.md`.
