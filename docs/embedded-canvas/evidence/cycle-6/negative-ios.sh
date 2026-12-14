#!/bin/bash
# Run only after the previous simulator invocation has finished.
set -euo pipefail
root=$PWD
tmp=$(mktemp -d "$PWD/_build/ios-interaction.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
cp -R src platforms scripts "$tmp/"
cd "$tmp"
cp platforms/ios/Chart.m original
cp scripts/test-ios.sh normal
sed -i '' '/if \[\[ "\$root" == canvas \]\]; then/,/elif \[\[ "\$root" == windowed/ { /tests+=(-only-testing:BasisUITests)/d; }' scripts/test-ios.sh
reject() {
    local code=0
    bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas >run.txt 2>&1 || code=$?
    echo "$1 exit=$code"
    test "$code" == 65 || { tail -15 run.txt; exit 1; }
    bundle=$(awk '/tests.xcresult$/ {print $1}' run.txt | tail -1)
    xcrun xcresulttool get test-results summary --path "$bundle" >result
    grep 'failureText' result
    grep -q "$2" result
}
sed 's/\[elements addObject:element\]/[elements insertObject:element atIndex:0]/' original >platforms/ios/Chart.m
reject wrong-order '标记\|item.accessibilityValue\|accessibilityElements'
sed 's/if (removed) \[self focusOperations\];/if (removed) return;/' original >platforms/ios/Chart.m
reject no-focus 'h.focus'
sed 's/element.accessibilityCustomActions = shapeActions(element);/element.accessibilityCustomActions = [shapeActions(element) subarrayWithRange:NSMakeRange(0,4)];/' original >platforms/ios/Chart.m
reject missing-delete 'accessibilityCustomActions'
cp original platforms/ios/Chart.m
cp normal scripts/test-ios.sh
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas >restored.txt 2>&1
grep -E '^XCTest discovered|^ChartE3 exit ' restored.txt
