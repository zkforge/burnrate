#!/bin/sh
# Builds a Release BurnRate.app and wraps it in build/BurnRate-<version>.dmg.
set -eu
cd "$(dirname "$0")/.."

xcodegen generate
xcodebuild -project BurnRate.xcodeproj -scheme BurnRate -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/DerivedData build

app=build/DerivedData/Build/Products/Release/BurnRate.app
version=$(defaults read "$PWD/$app/Contents/Info.plist" CFBundleShortVersionString)
staging=build/dmg
rm -rf "$staging" "build/BurnRate-$version.dmg"
mkdir -p "$staging"
cp -R "$app" "$staging/"
ln -s /Applications "$staging/Applications"
hdiutil create -volname BurnRate -srcfolder "$staging" -format UDZO "build/BurnRate-$version.dmg"
rm -rf "$staging"
echo "build/BurnRate-$version.dmg"
