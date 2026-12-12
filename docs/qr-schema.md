# 공유 QR 스키마 v1

브리지 `src/shared/qrSchema.ts` 와 센더 `lib/qr/connect_payload.dart` 가 동일합니다.

```json
{
  "v": 1,
  "app": "lte-cam-sender",
  "mode": "direct",
  "protocol": "srt",
  "host": "192.168.10.20",
  "port": 8890,
  "streamid": "publish:liveu",
  "path": "liveu",
  "srtUrl": "srt://192.168.10.20:8890?streamid=publish:liveu&latency=500",
  "latencyMs": 500,
  "recommendedBitrateKbps": 4000,
  "hosts": { "lan": "192.168.10.20", "tailscale": "100.x.x.x" },
  "note": "같은 망 또는 Tailscale…"
}
```
