#!/bin/bash
# 릴리스 빌드 후 build/AgentVillage.app 을 만든다.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP=build/AgentVillage.app
mkdir -p "$APP/Contents/MacOS"
# 서명된 실행 파일을 제자리에서 덮어쓰면 커널이 죽이므로, 파일 하나만 지우고 새로 복사한다.
rm -f "$APP/Contents/MacOS/AgentVillage"
cp .build/release/AgentVillage "$APP/Contents/MacOS/AgentVillage"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.jamesleetu.agentvillage</string>
  <key>CFBundleName</key><string>AgentVillage</string>
  <key>CFBundleDisplayName</key><string>에이전트 마을</string>
  <key>CFBundleExecutable</key><string>AgentVillage</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSDownloadsFolderUsageDescription</key><string>새로 받은 파일의 이름과 종류를 보고 항구에 배를 띄웁니다. 파일 내용은 열지 않습니다.</string>
</dict></plist>
PLIST
# 개인 팀 인증서가 있으면 그걸로, 없으면 ad-hoc 서명 (회사 팀 인증서는 쓰지 않는다)
ID=$(security find-identity -v -p codesigning | grep "5UZ38DSV47" | head -1 | awk '{print $2}' || true)
codesign --force --sign "${ID:--}" "$APP"
echo "만들었어요: $APP (서명: ${ID:-ad-hoc})"
