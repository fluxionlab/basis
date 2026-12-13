#!/bin/bash
# Run only after the previous simulator invocation has finished.
set -euo pipefail
root=$PWD
tmp=$(mktemp -d "$PWD/_build/ios-interaction.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
cp -R src platforms scripts "$tmp/"
cd "$tmp"
cp platforms/ios/Chart.m original
cp platforms/ios/ChartTests.m checks
# Tag the two existing assertions to identify the exact failure in xcresult.
sed -e 's/XCTAssertGreaterThan(dark,0);/XCTAssertGreaterThan(dark,0,@"empty glyph");/' \
    -e 's/XCTAssertEqual(h.paragraphCount,step<4 ? 1u : 0u);/XCTAssertEqual(h.paragraphCount,step<4 ? 1u : 0u,@"premature release at %d",step);/' checks >platforms/ios/ChartTests.m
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
sed '/CTLineDraw(line.line, _pixels);/d' original >platforms/ios/Chart.m
reject missing-ink 'empty glyph'
cp original platforms/ios/Chart.m
cp platforms/ios/Counter.m pool
sed 's/ && !p.drawings) {/ ) {/' pool >platforms/ios/Counter.m
reject early 'premature release at 3'
cp pool platforms/ios/Counter.m
cp checks platforms/ios/ChartTests.m
cp normal scripts/test-ios.sh
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas >restored.txt 2>&1
grep -E '^XCTest discovered|^ChartE4 exit |^ChartPool ' restored.txt
cd "$root"
python3 scripts/check-canvas.py ios "$tmp/restored.txt" "$root/_build/hosts/canvas/roundtrip.txt" | grep '^CanvasE4 K1'
