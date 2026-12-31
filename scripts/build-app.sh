#!/bin/zsh
# Builds and signs "Air Pointer.app" and puts it in ~/Applications. An older version
# already there is kept beside it as a zip.
set -e
cd "${0:h}/.."
swift build -c release
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/Air Pointer.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/AppIcon.iconset"
cp .build/release/AirPointer "$app/Contents/MacOS/"
cp scripts/Info.plist "$app/Contents/"
xcrun coremlcompiler compile Models/HandLandmarks.mlpackage "$app/Contents/Resources" >/dev/null
cp Models/NOTICE.txt "$app/Contents/Resources/"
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
old=~/Applications/"Air Pointer.app"
if [ -d "$old" ]; then
  was=$(plutil -extract CFBundleShortVersionString raw "$old/Contents/Info.plist")
  zip=~/Applications/"Air Pointer $was backup.zip"
  # The first build of a version is the one worth going back to.
  if [ "$was" != "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" ] && [ ! -e "$zip" ]; then
    ditto -c -k --keepParent "$old" "$zip"
    echo "Kept version $was as $zip"
  fi
  rm -rf "$old"
fi
mv "$app" ~/Applications/
echo "Installed in ~/Applications"
