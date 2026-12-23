#!/bin/zsh
# Build a universal (Apple Silicon + Intel) release Diskbit.app into ./build, ad-hoc signed.
#   zsh scripts/bundle.sh          → build/Diskbit.app
#   zsh scripts/bundle.sh --open   → build, then (re)launch it
# Without Xcode, SwiftPM can't build both archs in one go, so build each and lipo them together.
set -euo pipefail
cd "${0:A:h}/.."

# Separate build folders, so both can build at the same time.
bins=() pids=()
for arch in arm64 x86_64; do
  swift build -c release --product Diskbit --triple $arch-apple-macosx14.0 --scratch-path .build/$arch &
  pids+=($!)
  bins+=(".build/$arch/$arch-apple-macosx/release/Diskbit")
done
for pid in $pids; do wait $pid; done

APP=build/Diskbit.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${bins[@]}" -output "$APP/Contents/MacOS/Diskbit"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Library/LaunchAgents"
cp Resources/com.jrchanakarn.diskbit.check.plist "$APP/Contents/Library/LaunchAgents/"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null

echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/Diskbit"))"

if [[ "${1:-}" == "--open" ]]; then
  pkill -x Diskbit 2>/dev/null && sleep 0.5 || true
  open "$APP"
fi
