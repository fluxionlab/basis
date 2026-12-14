#!/usr/bin/env bash
# Use the already built ordinary archive. Each mutant must compile and reach
# the relevant XCTest assertion. Run the restored checkout through ci.sh.
set -euo pipefail
mkdir -p _build/tmp
root="$PWD"
fixture=$(mktemp -d "$root/_build/tmp/chart-ios.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R src platforms scripts "$fixture/"
cd "$fixture"
# Only the unit-test target is relevant to the two deterministic faults.
sed -i '' '/if \[\[ "\$root" == canvas \]\]; then/,/elif \[\[ "\$root" == windowed/ { /tests+=(-only-testing:BasisUITests)/d; }' scripts/test-ios.sh
cp platforms/ios/Chart.m original.m
reject() {
    local result=0
    bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > run.txt 2>&1 || result=$?
    echo "$1 exit=$result"
    bundle=$(awk '/tests.xcresult$/ {print $1}' run.txt | tail -1)
    xcrun xcresulttool get test-results summary --path "$bundle" >> run.txt
    if [[ "$result" != 65 ]] || ! grep -E "$2" run.txt; then
        tail -24 run.txt
        exit 1
    fi
}
sed 's/CGContextFillRect(_pixels, physical(fill.rect, sx, sy));/if (!_presentations || i != 2) CGContextFillRect(_pixels, physical(fill.rect, sx, sy));/' original.m > platforms/ios/Chart.m
reject missing-marker 'full pixel comparison at 64'
sed 's/dispatch:touches kind:CANVAS_CANCEL/dispatch:touches kind:CANVAS_UP/' original.m > platforms/ios/Chart.m
reject wrong-termination 'h.kind.*failed.*3.*4'
