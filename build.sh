#!/bin/sh
# Builds Bumpling.app. Needs only the command line tools, not Xcode.
set -e
cd "$(dirname "$0")"
swift build -c release

# Built to one side, so a problem never leaves you with a half-finished app.
app=build/unfinished/Bumpling.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/AppIcon.iconset
cp .build/release/Bumpling "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"

"$app/Contents/MacOS/Bumpling" --icon build/icon.png
for size in 16 32 128 256 512; do
    sips -z $size $size build/icon.png --out "build/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) build/icon.png --out "build/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"

# Without the certificate from make-certificate.sh, macOS forgets Bumpling's permissions after every build.
certificate=-
# The second name is from before Bumpling was renamed.
for name in "Bumpling Local Signing" "Nudge Local Signing"; do
    if security find-certificate -c "$name" >/dev/null 2>&1; then
        certificate=$name
        break
    fi
done
codesign --force --sign "$certificate" "$app"
codesign --verify "$app"

rm -rf build/Bumpling.app
mv "$app" build/Bumpling.app
echo "Built build/Bumpling.app"
