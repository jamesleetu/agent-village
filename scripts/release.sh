#!/bin/bash
# 배포용 dmg를 만들고 공증한다.
#   VERSION=0.1.0 scripts/release.sh
# 공증 자격 증명 (둘 중 하나):
#   NOTARY_PROFILE=이름                                  xcrun notarytool store-credentials 로 저장한 프로필
#   NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER        App Store Connect API 키 (CI용)
# 공증 정보가 없으면 dmg까지만 만들고 공증은 건너뛴다.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${VERSION:?VERSION 을 지정하세요 (예: VERSION=0.1.0)}"
export VERSION

scripts/bundle.sh --universal

DMG=build/AgentVillage-$VERSION.dmg
STAGE=$(mktemp -d)
cp -R build/AgentVillage.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "에이전트 마을 $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
ID="${SIGN_ID:-$(codesign -dvv build/AgentVillage.app 2>&1 | sed -n 's/^Authority=\(Developer ID Application.*\)/\1/p' | head -1)}"
codesign --force --timestamp --sign "$ID" "$DMG"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
elif [[ -n "${NOTARY_KEY_PATH:-}" ]]; then
  xcrun notarytool submit "$DMG" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" --wait
else
  echo "⚠️  공증 정보가 없어 공증을 건너뛰었어요. 이 dmg는 다른 Mac에서 막힐 수 있어요." >&2
  shasum -a 256 "$DMG"
  exit 0
fi
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature -v "$DMG"
shasum -a 256 "$DMG"
