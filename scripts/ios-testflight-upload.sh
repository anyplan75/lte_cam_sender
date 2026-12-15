#!/usr/bin/env bash
# LTE-Cam-Sender Flutter iOS → Archive → IPA → TestFlight (altool)
# 비밀 열쇠 값은 화면에 찍지 않는다. 맥미니(Xcode.app)에서만 실행한다.
set -euo pipefail

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# xcrun/xcodebuild wrapper (CLT 우회)
export PATH="$ROOT/scripts/bin:/opt/homebrew/bin:${FLUTTER_ROOT:-$HOME/Dev/.tools/flutter}/bin:$PATH"
cd "$ROOT"

TEAM_ID="ZJYZ656BL8"
BUNDLE_ID="com.anyplan.lteCamSender"
SCHEME="Runner"
WORKSPACE="ios/Runner.xcworkspace"
BUILD_DIR="$ROOT/build/ios-tf"
ARCHIVE_PATH="$BUILD_DIR/LTECamSender.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
EXE_DIR="$ROOT/EXE/아이폰"

KEY_DIR="${HOME}/.appstoreconnect/private_keys"
META_FILE="$(find "$KEY_DIR" -maxdepth 1 -name '*.txt' -print -quit)"
if [[ -z "$META_FILE" ]]; then
  echo "App Store Connect 열쇠 폴더에 이름 파일이 없습니다." >&2
  exit 1
fi

eval "$(python3 - "$META_FILE" <<'PY'
import shlex, sys
from pathlib import Path
vals = {}
for line in Path(sys.argv[1]).read_text().splitlines():
    if "=" not in line or line.strip().startswith("#"):
        continue
    key, value = line.split("=", 1)
    vals[key.strip()] = value.strip().strip('"').strip("'")
need = ("ASC_KEY_ID", "ASC_ISSUER_ID")
missing = [name for name in need if not vals.get(name)]
if missing:
    sys.stderr.write("열쇠 이름 파일에 필요한 항목이 없습니다.\n")
    sys.exit(1)
print(f"ASC_KEY_ID={shlex.quote(vals['ASC_KEY_ID'])}")
print(f"ASC_ISSUER_ID={shlex.quote(vals['ASC_ISSUER_ID'])}")
PY
)"

KEY_PATH="$KEY_DIR/AuthKey_${ASC_KEY_ID}.p8"
if [[ ! -f "$KEY_PATH" ]]; then
  echo "App Store Connect 비공개 열쇠 파일이 없습니다." >&2
  exit 1
fi

# pubspec: version: x.y.z+build
MARKETING_VERSION="${MARKETING_VERSION:-$(python3 - <<'PY'
from pathlib import Path
for line in Path('pubspec.yaml').read_text().splitlines():
    if line.startswith('version:'):
        v=line.split(':',1)[1].strip().split('+')[0]
        print(v); break
PY
)}"
CURRENT_PROJECT_VERSION="${CURRENT_PROJECT_VERSION:-$(python3 - <<'PY'
from pathlib import Path
for line in Path('pubspec.yaml').read_text().splitlines():
    if line.startswith('version:'):
        parts=line.split(':',1)[1].strip().split('+')
        print(parts[1] if len(parts)>1 else '1'); break
PY
)}"

redact_log() {
  python3 -c 'import sys,re
text=sys.stdin.read()
text=re.sub(r"AuthKey_[A-Za-z0-9]+\.p8","AuthKey_[redacted].p8",text)
text=re.sub(r"identifier:\s*[A-Za-z0-9]+","identifier: [redacted]",text)
text=re.sub(r"issuer:\s*[0-9a-fA-F-]{8,}","issuer: [redacted]",text)
text=re.sub(r"(authenticationKeyID\s+)\S+",r"\1[redacted]",text)
text=re.sub(r"(authenticationKeyIssuerID\s+)\S+",r"\1[redacted]",text)
text=re.sub(r"(apiKey\s+)\S+",r"\1[redacted]",text)
text=re.sub(r"(apiIssuer\s+)\S+",r"\1[redacted]",text)
text=re.sub(r"(ASC_KEY_ID=)\S+",r"\1[redacted]",text)
text=re.sub(r"(ASC_ISSUER_ID=)\S+",r"\1[redacted]",text)
sys.stdout.write(text)'
}

mkdir -p "$BUILD_DIR" "$EXE_DIR"
cat > "$BUILD_DIR/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>export</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>uploadSymbols</key>
	<true/>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
PLIST

echo "== Flutter release ios (${MARKETING_VERSION}+${CURRENT_PROJECT_VERSION}) =="
flutter pub get 2>&1 | redact_log
SYMBOLS_DIR="$BUILD_DIR/symbols"
mkdir -p "$SYMBOLS_DIR"
flutter build ios --release --no-codesign \
  --obfuscate \
  --split-debug-info="$SYMBOLS_DIR" \
  --build-name="$MARKETING_VERSION" \
  --build-number="$CURRENT_PROJECT_VERSION" \
  2>&1 | redact_log
echo "Dart 심볼(사내 보관): $SYMBOLS_DIR"

echo "== Archive ${BUNDLE_ID} ${MARKETING_VERSION} (${CURRENT_PROJECT_VERSION}) =="
rm -rf "$ARCHIVE_PATH"
xcodebuild archive \
  -workspace "$WORKSPACE" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_STYLE=Automatic \
  MARKETING_VERSION="$MARKETING_VERSION" \
  CURRENT_PROJECT_VERSION="$CURRENT_PROJECT_VERSION" \
  FLUTTER_BUILD_NAME="$MARKETING_VERSION" \
  FLUTTER_BUILD_NUMBER="$CURRENT_PROJECT_VERSION" \
  2>&1 | redact_log
  # 주의: PRODUCT_BUNDLE_IDENTIFIER 를 xcodebuild 전역으로 넘기면
  # Pod 프레임워크 Info.plist 까지 앱 ID로 덮어써 App Store 90685 충돌이 난다.

echo "== Export IPA =="
rm -rf "$EXPORT_DIR"
mkdir -p "$EXPORT_DIR"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportOptionsPlist "$BUILD_DIR/ExportOptions.plist" \
  -exportPath "$EXPORT_DIR" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  2>&1 | redact_log

IPA="$(find "$EXPORT_DIR" -maxdepth 1 -name '*.ipa' -print -quit)"
if [[ -z "$IPA" ]]; then
  echo "아이폰 설치 파일이 없습니다." >&2
  exit 1
fi

EXE_NAME="lte-cam-sender-iphone-${MARKETING_VERSION}-빌드${CURRENT_PROJECT_VERSION}.ipa"
cp "$IPA" "$EXE_DIR/$EXE_NAME"
echo "EXE 저장: EXE/아이폰/${EXE_NAME}"

echo "== TestFlight 업로드 =="
xcrun altool --upload-app \
  --type ios \
  --file "$IPA" \
  --apiKey "$ASC_KEY_ID" \
  --apiIssuer "$ASC_ISSUER_ID" \
  2>&1 | redact_log

echo "업로드 요청을 보냈습니다. 앱: LTE Cam Sender / 번들: ${BUNDLE_ID} / ${MARKETING_VERSION} (${CURRENT_PROJECT_VERSION})"
