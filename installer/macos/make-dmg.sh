#!/usr/bin/env bash
# Wraps a release binary in Ruxt.app and packs it into a drag-to-Applications DMG.
# Runs on macOS only (sips, iconutil, codesign, hdiutil ship with the OS).
#
#   installer/macos/make-dmg.sh <ruxt binary> <version> <output .dmg>
#
# The app is ad-hoc signed (no Apple Developer certificate), so it is not notarized:
# on first launch users allow it in System Settings > Privacy & Security > "Open Anyway".
set -euo pipefail

if [ $# -ne 3 ]; then
  echo "usage: $0 <ruxt binary> <version> <output .dmg>" >&2
  exit 2
fi
bin=$1
ver=$2
out=$3

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

stage="$work/dmg"
app="$stage/Ruxt.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

# Executable and Info.plist.
cp "$bin" "$app/Contents/MacOS/ruxt"
chmod 755 "$app/Contents/MacOS/ruxt"
sed "s/@VERSION@/$ver/g" "$here/Info.plist" > "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"

# Icon: assets/icon-256.png is the largest source, so the iconset stops at 256 px.
iconset="$work/ruxt.iconset"
mkdir -p "$iconset"
src="$root/assets/icon-256.png"
for spec in 16:icon_16x16 32:icon_16x16@2x 32:icon_32x32 64:icon_32x32@2x \
            128:icon_128x128 256:icon_128x128@2x 256:icon_256x256; do
  px=${spec%%:*}
  name=${spec#*:}
  sips -z "$px" "$px" "$src" --out "$iconset/$name.png" > /dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/ruxt.icns"

# Ad-hoc signature seals the bundle; without it Apple Silicon reports the app as "damaged".
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --verbose=2 "$app"

# DMG with an /Applications shortcut to drag onto.
ln -s /Applications "$stage/Applications"
mkdir -p "$(dirname "$out")"
hdiutil create -volname "Ruxt $ver" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$out"
echo "created $out"
