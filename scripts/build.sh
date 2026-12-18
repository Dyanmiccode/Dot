#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $(uname -s) != Darwin ]]; then
    echo "Building Dot.app requires macOS with Xcode." >&2
    exit 1
fi
bash scripts/test.sh
mkdir -p dist
xcodebuild -project Dot.xcodeproj -scheme Dot -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$PWD/.build" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY="-" build

app="$PWD/.build/Build/Products/Release/Dot.app"
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw -o - "$plist")
[[ $(plutil -extract LSUIElement raw -o - "$plist") == true ]]
[[ $(plutil -extract LSMinimumSystemVersion raw -o - "$plist") == 13.0 ]]
test -s "$app/Contents/Resources/AppIcon.icns"
lipo "$app/Contents/MacOS/Dot" -verify_arch arm64 x86_64
codesign --verify --strict --verbose=2 "$app"
cd dist
archive="Dot-$version-macOS.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
unzip -tq "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
echo "Created dist/$archive"
