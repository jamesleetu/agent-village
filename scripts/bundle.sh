#!/bin/bash
# 앱 번들을 만든다.
#   scripts/bundle.sh                 개발용 (이 Mac 아키텍처, 개발 인증서 또는 ad-hoc 서명)
#   scripts/bundle.sh --universal     배포용 (arm64+x86_64, Developer ID + hardened runtime 서명)
# 환경 변수: VERSION (기본 0.1.0), SIGN_ID (서명 인증서 지정), SU_FEED_URL (업데이트 피드, 시험용)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
UNIVERSAL=0
[[ "${1:-}" == "--universal" ]] && UNIVERSAL=1

if [[ $UNIVERSAL == 1 ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/AgentVillage"
else
  swift build -c release
  BIN=.build/release/AgentVillage
fi

APP=build/AgentVillage.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# 서명된 실행 파일을 제자리에서 덮어쓰면 커널이 죽이므로, 파일 하나만 지우고 새로 복사한다.
rm -f "$APP/Contents/MacOS/AgentVillage" "$APP/Contents/MacOS/village-hook"
cp "$BIN" "$APP/Contents/MacOS/AgentVillage"
cp "$(dirname "$BIN")/village-hook" "$APP/Contents/MacOS/village-hook"

# Sparkle (자동 업데이트). 실행 파일이 @executable_path/../Frameworks 에서 찾는다.
mkdir -p "$APP/Contents/Frameworks"
ditto "$(dirname "$BIN")/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"

# 아이콘
ICONSET=$(mktemp -d)/AppIcon.iconset
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  "$APP/Contents/MacOS/AgentVillage" --export-icon "$ICONSET/icon_${s}x${s}.png" $s
  "$APP/Contents/MacOS/AgentVillage" --export-icon "$ICONSET/icon_${s}x${s}@2x.png" $((s * 2))
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.jamesleetu.agentvillage</string>
  <key>CFBundleName</key><string>AgentVillage</string>
  <key>CFBundleDisplayName</key><string>에이전트 마을</string>
  <key>CFBundleExecutable</key><string>AgentVillage</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>SUFeedURL</key><string>${SU_FEED_URL:-https://github.com/jamesleetu/agent-village/releases/latest/download/appcast.xml}</string>
  <key>SUPublicEDKey</key><string>GU+30IGBjp+QUb4UxQLywqWu2Imo1GSccEaxftX5T/I=</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>주민을 누르면 그 세션이 있는 터미널 탭을 찾아 앞으로 가져옵니다.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>새로 받은 파일의 이름과 종류를 보고 항구에 배를 띄웁니다. 파일 내용은 열지 않습니다.</string>
</dict></plist>
PLIST

# 서명: 배포용은 Developer ID만, 개발용은 개인 개발 인증서 → ad-hoc 순. 회사 팀 인증서는 쓰지 않는다.
IDS=$(security find-identity -v -p codesigning)
if [[ -n "${SIGN_ID:-}" ]]; then
  ID="$SIGN_ID"
elif [[ $UNIVERSAL == 1 ]]; then
  ID=$(echo "$IDS" | grep "Developer ID Application" | head -1 | awk '{print $2}' || true)
  if [[ -z "$ID" ]]; then echo "Developer ID Application 인증서가 없어요. SIGN_ID 로 지정하거나 인증서를 먼저 발급하세요." >&2; exit 1; fi
else
  ID=$(echo "$IDS" | grep "5UZ38DSV47" | head -1 | awk '{print $2}' || true)
fi
# 안쪽부터 서명한다: Sparkle 구성 요소 → 도우미 → 앱 (Sparkle 문서의 순서)
if [[ $UNIVERSAL == 1 ]]; then
  SIGN=(codesign --force --options runtime --timestamp --sign "$ID")
else
  SIGN=(codesign --force --sign "${ID:--}")
fi
SPK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
"${SIGN[@]}" "$SPK/XPCServices/Installer.xpc"
"${SIGN[@]}" --preserve-metadata=entitlements "$SPK/XPCServices/Downloader.xpc"
"${SIGN[@]}" "$SPK/Autoupdate"
"${SIGN[@]}" "$SPK/Updater.app"
"${SIGN[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
"${SIGN[@]}" "$APP/Contents/MacOS/village-hook"
# 터미널 탭을 고르는 Apple 이벤트는 hardened runtime에서 이 권한이 있어야 한다
"${SIGN[@]}" --entitlements packaging/AgentVillage.entitlements "$APP"
codesign --verify --deep --strict "$APP"
echo "만들었어요: $APP (버전 $VERSION, 서명: ${ID:-ad-hoc})"
