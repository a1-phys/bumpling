#!/bin/sh
# Builds Nudge.app. Needs only the command line tools, not Xcode.
set -e
cd "$(dirname "$0")"
swift build -c release

# Built to one side, so a problem never leaves you with a half-finished app.
app=build/unfinished/Nudge.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/AppIcon.iconset
cp .build/release/Nudge "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"

"$app/Contents/MacOS/Nudge" --icon build/icon.png
for size in 16 32 128 256 512; do
    sips -z $size $size build/icon.png --out "build/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) build/icon.png --out "build/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"

# Without the certificate from make-certificate.sh, macOS forgets Nudge's permissions after every build.
certificate="Nudge Local Signing"
security find-certificate -c "$certificate" >/dev/null 2>&1 || certificate=-
codesign --force --sign "$certificate" "$app"
codesign --verify "$app"

rm -rf build/Nudge.app
mv "$app" build/Nudge.app
echo "Built build/Nudge.app"
