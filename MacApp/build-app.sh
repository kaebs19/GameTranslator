#!/bin/bash
# Builds the Mac app ("مترجم الألعاب") into MacApp/build. Universal (Apple silicon + Intel), sandboxed.
#
#   MacApp/build-app.sh            local build for this Mac (Apple Development certificate)
#   MacApp/build-app.sh appstore   signed .pkg for App Store Connect (TestFlight / Mac App Store)
#   MacApp/build-app.sh direct     signed, notarized .dmg to download from the website
#
# Signing identities and the provisioning profile are the developer's: this script only uses what
# is already in the keychain and never changes them. See MacApp/RELEASE.md.
set -euo pipefail
cd "$(dirname "$0")"
MODE="${1:-local}"
VERSION="${VERSION:-1.0}"
BUILD="${BUILD_NUMBER:-1}"
# The App Store record is shared with the iPhone app (universal purchase): same bundle ID.
case "$MODE" in
  local) BUNDLE_ID="${BUNDLE_ID:-app.subgg.GameTranslatorMac}" ;;
  appstore|direct) BUNDLE_ID="${BUNDLE_ID:-com.gametranslator}" ;;
  *) echo "Usage: $0 [local|appstore|direct]" >&2; exit 2 ;;
esac

identity() { security find-identity -v -p "${2:-codesigning}" | awk -F'"' -v want="$1" '$0 ~ want { print $2; exit }'; }
fail() { echo "✗ $*" >&2; exit 1; }

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/GameTranslatorMac"

APP="build/$MODE/GameTranslatorMac.app"
rm -rf "build/$MODE"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp -L Resources/GamePhrases.json Resources/AppIcon.icns Resources/PrivacyInfo.xcprivacy "$APP/Contents/Resources/"

SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
SDK_BUILD="$(xcrun --sdk macosx --show-sdk-build-version)"
XCODE="$(xcodebuild -version | awk 'NR==1 { split($2, v, "."); printf "%d%d%d0", v[1], v[2], v[3] }')"
XCODE_BUILD="$(xcodebuild -version | awk 'NR==2 { print $3 }')"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>مترجم الألعاب</string>
  <key>CFBundleDisplayName</key><string>مترجم الألعاب</string>
  <key>CFBundleExecutable</key><string>GameTranslatorMac</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleDevelopmentRegion</key><string>ar</string>
  <key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 SubGG</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>ITSAppUsesNonExemptEncryption</key><false/>
  <key>DTPlatformName</key><string>macosx</string>
  <key>DTPlatformVersion</key><string>$SDK_VERSION</string>
  <key>DTSDKName</key><string>macosx$SDK_VERSION</string>
  <key>DTSDKBuild</key><string>$SDK_BUILD</string>
  <key>DTXcode</key><string>$XCODE</string>
  <key>DTXcodeBuild</key><string>$XCODE_BUILD</string>
</dict></plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

ENT="build/$MODE/entitlements.plist"
cp Resources/GameTranslatorMac.entitlements "$ENT"

case "$MODE" in
local)
  ID="$(identity "Apple Development")"
  if [ -n "$ID" ]; then
    codesign --force --options runtime --entitlements "$ENT" --sign "$ID" "$APP"
  else
    echo "No Apple Development certificate: signing ad hoc (Screen Recording must be allowed again after each build)." >&2
    codesign --force --entitlements "$ENT" --sign - "$APP"
  fi
  echo "Built $(pwd)/$APP"
  ;;

appstore)
  APP_ID="$(identity "Apple Distribution")"; [ -n "$APP_ID" ] || APP_ID="$(identity "3rd Party Mac Developer Application")"
  PKG_ID="$(identity "Mac Installer Distribution" basic)"; [ -n "$PKG_ID" ] || PKG_ID="$(identity "3rd Party Mac Developer Installer" basic)"
  [ -n "$APP_ID" ] || fail "Missing the \"Apple Distribution\" certificate. See MacApp/RELEASE.md, step 1."
  [ -n "$PKG_ID" ] || fail "Missing the \"Mac Installer Distribution\" certificate. See MacApp/RELEASE.md, step 1."
  PROFILE="${MAC_PROFILE:-}"
  [ -f "$PROFILE" ] || fail "Set MAC_PROFILE to the Mac App Store provisioning profile for $BUNDLE_ID. See MacApp/RELEASE.md, step 2."
  cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
  # The App Store needs the app and team identifiers from the profile in the signature.
  security cms -D -i "$PROFILE" > "build/$MODE/profile.plist"
  APPLICATION_ID="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "build/$MODE/profile.plist")"
  TEAM="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.team-identifier' "build/$MODE/profile.plist")"
  [ "$APPLICATION_ID" = "$TEAM.$BUNDLE_ID" ] || fail "The profile is for $APPLICATION_ID, not $TEAM.$BUNDLE_ID."
  /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $APPLICATION_ID" -c "Add :com.apple.developer.team-identifier string $TEAM" "$ENT"
  codesign --force --options runtime --entitlements "$ENT" --sign "$APP_ID" "$APP"
  PKG="build/$MODE/GameTranslatorMac-$VERSION-$BUILD.pkg"
  productbuild --component "$APP" /Applications --sign "$PKG_ID" "$PKG"
  echo "Built $(pwd)/$PKG — upload it with Transporter (MacApp/RELEASE.md, step 4)."
  ;;

direct)
  ID="$(identity "Developer ID Application")"
  [ -n "$ID" ] || fail "Missing the \"Developer ID Application\" certificate. See MacApp/RELEASE.md, direct download."
  codesign --force --options runtime --timestamp --entitlements "$ENT" --sign "$ID" "$APP"
  DMG="build/$MODE/GameTranslatorMac-$VERSION.dmg"
  hdiutil create -quiet -volname "مترجم الألعاب" -srcfolder "$APP" -ov -format UDZO "$DMG"
  codesign --force --timestamp --sign "$ID" "$DMG"
  PROFILE_NAME="${NOTARY_PROFILE:-subgg-notary}"
  xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE_NAME" --wait || fail "Notarization failed. See MacApp/RELEASE.md (notarytool store-credentials)."
  xcrun stapler staple "$DMG"
  echo "Built $(pwd)/$DMG — notarized, ready for the website."
  ;;
esac
