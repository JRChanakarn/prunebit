#!/bin/zsh
# Resources/AppIcon.png (1024×1024) → Resources/AppIcon.icns, all macOS sizes.
set -euo pipefail
cd "${0:A:h}/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
set=$work/AppIcon.iconset
mkdir -p "$set"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$set/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d Resources/AppIcon.png --out "$set/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$set" -o Resources/AppIcon.icns
echo "✅ Resources/AppIcon.icns"
