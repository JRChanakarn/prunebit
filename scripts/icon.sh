#!/bin/zsh
# Render Resources/AppIcon.svg → Resources/AppIcon.icns (all macOS sizes). Needs Google Chrome.
set -euo pipefail
cd "${0:A:h}/.."

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A page that shows the SVG at exactly 1024×1024 on a transparent background.
printf '<body style="margin:0;background:transparent"><img src="file://%s" width="1024" height="1024" style="display:block">' \
  "$PWD/Resources/AppIcon.svg" > "$work/icon.html"

# A throwaway profile, never the user's own Chrome. Headless Chrome doesn't always exit by itself.
"$CHROME" --headless=new --user-data-dir="$work/profile" --no-first-run --hide-scrollbars \
  --default-background-color=00000000 --window-size=1024,1024 --allow-file-access-from-files \
  --screenshot="$work/icon_1024.png" "file://$work/icon.html" >/dev/null 2>&1 &
pid=$!
for _ in $(seq 1 40); do [[ -s "$work/icon_1024.png" ]] && break; sleep 0.25; done
sleep 0.5; kill $pid 2>/dev/null || true
[[ -s "$work/icon_1024.png" ]] || { echo "❌ Chrome produced no PNG"; exit 1; }

set=$work/AppIcon.iconset
mkdir -p "$set"
for s in 16 32 128 256 512; do
  sips -z $s $s "$work/icon_1024.png" --out "$set/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d "$work/icon_1024.png" --out "$set/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$set" -o Resources/AppIcon.icns
echo "✅ Resources/AppIcon.icns"
