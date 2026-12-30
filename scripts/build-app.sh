#!/bin/zsh
# Builds and signs "Air Pointer.app" and puts it in ~/Applications.
set -e
cd "${0:h}/.."
swift build -c release
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/Air Pointer.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/AppIcon.iconset"
cp .build/release/AirPointer "$app/Contents/MacOS/"
cp scripts/Info.plist "$app/Contents/"
.build/release/AirPointer --snapshots "$work"
for size in 16 32 128 256 512; do
  sips -z $size $size "$work/icon.png" --out "$work/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$work/icon.png" --out "$work/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$work/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
# A real certificate lets macOS remember the permissions after a rebuild.
identity=$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID/ { print $2; exit }')
codesign --force --options runtime --entitlements scripts/entitlements.plist --sign "${identity:--}" "$app"
mkdir -p ~/Applications
rm -rf ~/Applications/"Air Pointer.app"
mv "$app" ~/Applications/
echo "Installed in ~/Applications"
