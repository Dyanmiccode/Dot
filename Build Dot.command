#!/bin/bash
# Build one native copy on this Mac with Apple's free Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
if [[ $(uname -s) != Darwin ]]; then
    echo "Dot requires macOS 13 or later." >&2
    exit 1
fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Install the Apple Command Line Tools with xcode-select --install and run this file again."
    exit 1
fi
bash scripts/test.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/Dot.app"
icons="$work/AppIcon.iconset"
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources" dist

for size in 16 32 128 256 512; do
    src="Dot/Assets.xcassets/AppIcon.appiconset/dot-$size"
    cp "$src@1x.png" "$icons/icon_${size}x${size}.png"
    cp "$src@2x.png" "$icons/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
# Use the same identifiers and version as the Xcode target.
setting() {
    awk -v key="$1" '$1 == key && $2 == "=" {gsub(/[";]/,"",$3); print $3; exit}' \
        Dot.xcodeproj/project.pbxproj
}
plist="$app/Contents/Info.plist"
cp Dot/Info.plist "$plist"
plutil -replace CFBundleExecutable -string Dot "$plist"
plutil -replace CFBundleName -string Dot "$plist"
plutil -replace CFBundleIdentifier -string "$(setting PRODUCT_BUNDLE_IDENTIFIER)" "$plist"
plutil -replace CFBundleShortVersionString -string "$(setting MARKETING_VERSION)" "$plist"
plutil -replace CFBundleVersion -string "$(setting CURRENT_PROJECT_VERSION)" "$plist"
plutil -replace LSMinimumSystemVersion -string "$(setting MACOSX_DEPLOYMENT_TARGET)" "$plist"
plutil -lint "$plist"
echo "Building Dot for $(uname -m)…"
xcrun --sdk macosx swiftc -O -parse-as-library -swift-version 5 \
    -target "$(uname -m)-apple-macosx$(setting MACOSX_DEPLOYMENT_TARGET)" \
    Dot/AppDelegate.swift Dot/DotState.swift -o "$app/Contents/MacOS/Dot"
codesign --force --sign - --options runtime --entitlements Dot/Dot.entitlements "$app"
codesign --verify --strict "$app"
out=$(mktemp -d "$PWD/dist/local-XXXXXX")
mv "$app" "$out/"
echo "Built $out/Dot.app — drag it to Applications."
open -R "$out/Dot.app"
