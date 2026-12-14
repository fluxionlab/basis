#!/usr/bin/env bash
# macOS only, after the ordinary canvas build. Disturb one corner pixel
# outside every marker, sampled center and board fill. Run alone.
set -euo pipefail
base=$PWD
scratch=$(mktemp -d "$PWD/_build/chart-pixel.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
cp -R src platforms scripts "$scratch/"
cd "$scratch"
cp platforms/ios/Chart.m original
probe() {
    local tag=$1 reason=$2 code=0 result
    sed "/CGContextRestoreGState(_pixels);/a\\
    if (_tag == $tag) {\\
        CGContextSetRGBFillColor(_pixels, 0, 0, 0, 1);\\
        CGContextFillRect(_pixels, CGRectMake(0, 0, 1, 1));\\
    }
" original > platforms/ios/Chart.m
    bash scripts/test-ios.sh "$base/_build/hosts/canvas/button_native.c" canvas > broken.log 2>&1 || code=$?
    test "$code" = 65
    result=$(awk '/tests.xcresult$/ {print $1}' broken.log | tail -1)
    xcrun xcresulttool get test-results summary --path "$result" > summary
    grep -m1 "failureText.*$reason" summary
    echo "$tag one-pixel mutation exit=$code"
}
probe CANVAS_BOARD 'board full pixel comparison'
probe CANVAS_CHART '- full pixel comparison'
mv original platforms/ios/Chart.m
bash scripts/test-ios.sh "$base/_build/hosts/canvas/button_native.c" canvas > restored.log 2>&1
grep '^Passed XCTest' restored.log
cd "$base"
python3 scripts/check-canvas.py ios "$scratch/restored.log" _build/hosts/canvas/roundtrip.txt | grep -E '^CanvasE[1-4] K1 ios'
