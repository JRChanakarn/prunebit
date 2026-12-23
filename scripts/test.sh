#!/bin/zsh
# Run the test suite. With only Command Line Tools (no Xcode), SwiftPM can't find
# swift-testing on its own, so point it at the CLT copy.
set -euo pipefail
cd "${0:A:h}/.."

CLT=/Library/Developer/CommandLineTools/Library/Developer
if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools* && -d $CLT/Frameworks/Testing.framework ]]; then
  exec swift test \
    -Xswiftc -F -Xswiftc $CLT/Frameworks \
    -Xlinker -F -Xlinker $CLT/Frameworks \
    -Xlinker -rpath -Xlinker $CLT/Frameworks \
    -Xlinker -rpath -Xlinker $CLT/usr/lib "$@"
fi
exec swift test "$@"
