#!/bin/bash
set -euo pipefail
set -o pipefail
xcodebuild \
  -project Vice.xcodeproj \
  -scheme Vice \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  MARKETING_VERSION="${MARKETING_VERSION:-1.25.0}" \
  CURRENT_PROJECT_VERSION="${CURRENT_PROJECT_VERSION:-37}" \
  build 2>&1 | tee /tmp/xcodebuild.log
APP_PATH=$(find build/Build/Products/Release-iphoneos -maxdepth 1 -name 'Vice.app' -print -quit)
echo "$APP_PATH" > /tmp/vice_app_path
echo "App bundle: $APP_PATH"
test -n "$APP_PATH"
test -d "$APP_PATH"
test -f "$APP_PATH/Info.plist"
test -f "$APP_PATH/default.metallib"
test -f "$APP_PATH/Assets.car"
test -d "$APP_PATH/M21Assets"
test -f "$APP_PATH/M21Assets/manifest.json"
test -f "$APP_PATH/M21Assets/source/M21WorldAtlasHigh.png"
test -f "$APP_PATH/M21Assets/cooked/cook_report.json"
test -d "$APP_PATH/M22Assets"
test -f "$APP_PATH/M22Assets/manifest.json"
test -f "$APP_PATH/M22Assets/source/M22PropsAtlasHigh.png"
test -f "$APP_PATH/M22Assets/source/M22PropsAtlasLow.png"
test -f "$APP_PATH/M22Assets/cooked/cook_report.json"
test -d "$APP_PATH/M23Assets"
test -f "$APP_PATH/M23Assets/manifest.json"
test -f "$APP_PATH/M23Assets/source/M23WorldAlbedoHigh.png"
test -f "$APP_PATH/M23Assets/source/M23WorldNormal.png"
test -f "$APP_PATH/M23Assets/source/M23WorldORM.png"
test -f "$APP_PATH/M23Assets/source/M23CharacterAlbedo.png"
test -f "$APP_PATH/M23Assets/cooked/cook_report.json"
for d in M25Assets M26Assets M27Assets M28Assets M29Assets; do
  test -d "$APP_PATH/$d"
  test -f "$APP_PATH/$d/manifest.json"
done
test -f "$APP_PATH/M29Assets/source/M29IconPause.png"
test -f "$APP_PATH/M29Assets/source/M29IconZoneRoof.png"
test -f "$APP_PATH/M29Assets/source/M29ButtonRound.png"
strings "$APP_PATH/default.metallib" > /tmp/metallib.strings
for fn in cityVertex cityShadowVertex skinnedVertex skinnedShadowVertex sprayFragment meshFragment m35GIKernel m35GIBlurKernel reflectionRTKernel reflectionSSRKernel reflectionCubemapKernel reflectionDenoiseKernel rainVertex rainFragment envCaptureVertex envCaptureFragment; do
  if ! grep -q "$fn" /tmp/metallib.strings; then echo "Missing shader function: $fn"; exit 1; fi
done
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PATH/Info.plist")
SHORT_VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Info.plist")
BUILD_NUMBER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Info.plist")
echo "Bundle: $BUNDLE_ID version $SHORT_VERSION build $BUILD_NUMBER"
test "$BUNDLE_ID" = "com.tyty97299.vice"
test "$SHORT_VERSION" = "1.25.0"
test "$BUILD_NUMBER" = "37"
rm -rf Payload Vice_v1.25.0.ipa
mkdir -p Payload
cp -R "$APP_PATH" Payload/
ditto -c -k --sequesterRsrc --keepParent Payload Vice_v1.25.0.ipa
SIZE=$(stat -f%z Vice_v1.25.0.ipa)
echo "IPA size in bytes: $SIZE"
test "$SIZE" -gt 100000
test "$SIZE" -le 157286400
if [ "$SIZE" -gt 83886080 ]; then echo "::warning title=IPA size::IPA is above the 80 MB target but below the 150 MB cap"; fi
echo "ipa_bytes=$SIZE" >> "$GITHUB_OUTPUT"
