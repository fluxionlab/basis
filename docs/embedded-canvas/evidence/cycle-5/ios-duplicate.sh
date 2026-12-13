#!/usr/bin/env bash
# Run the permanent duplicate-Down test with a selected Chart.m revision.
set -euo pipefail
root=$PWD
scratch=$(mktemp -d "$root/_build/ios-duplicate.XXXXXX")
device=${IOS_ISOLATED_DEVICE:-}
finish() {
    if [[ -n $device ]]; then xcrun simctl shutdown "$device"; fi
    rm -rf "$scratch"
}
trap finish EXIT
cp -R src platforms scripts "$scratch/"
git show "$1:platforms/ios/Chart.m" > "$scratch/platforms/ios/Chart.m"
cd "$scratch"
if [[ -n $device ]]; then
    sed -i '' "/^if \[\[ .*windowed.*then$/i\\
device=$device
" scripts/test-ios.sh
fi
code=0
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > run.txt 2>&1 || code=$?
grep -E '^XCTest on|^Passed XCTest|^XCTest discovered' run.txt || :
echo "exit=$code"
if [[ $code != 0 ]]; then
    bundle=$(awk '/tests.xcresult$/ {print $1}' run.txt | tail -1)
    xcrun xcresulttool get test-results summary --path "$bundle" | grep 'failureText'
    exit "$code"
fi
