#!/usr/bin/env bash
# Run with sole access to the simulator. Historical probes operate only
# on scratch copies and now insert their extra inputs into E1 alone.
set -euo pipefail
mkdir -p _build/tmp
root=$PWD
fixture=$(mktemp -d "$root/_build/tmp/board-ios.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
prior=docs/embedded-canvas/evidence/cycle-3
cp "$prior/accept3-ios.sh" "$fixture/accept3.sh"
python3 - "$fixture/accept3.sh" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
p.write_text(p.read_text().replace("s.count(at) == 1", "s.count(at) == 2").replace("*s*13);''')","*s*13);''', 1)"))
PY
mode=${1:-all}
case $mode in all|prior|board|scroll|chart|clip) ;; *) exit 2 ;; esac
if [[ $mode == all || $mode == prior || $mode == scroll ]]; then
    bash "$fixture/accept3.sh"
    bash "$fixture/accept3.sh" --double-offset
fi
if [[ $mode == all || $mode == prior || $mode == chart ]]; then
    bash "$prior/qualify-ios.sh"
fi
if [[ $mode == all || $mode == prior || $mode == clip ]]; then
    bash "$prior/clip-ios.sh"
fi
if [[ $mode != all && $mode != board ]]; then exit 0; fi
cp -R src platforms scripts "$fixture/"
cd "$fixture"
# In the intersection the red square would repaint the exact same color.
# Seed an invalid pixel in the damaged intersection (never outside it)
# so skipping the overlap cannot succeed by retaining the old image.
python3 - <<'PY2'
from pathlib import Path
p = Path('platforms/ios/Chart.m')
s = p.read_text()
key = '    CGContextSaveGState(_pixels);'
assert s.count(key)==1
p.write_text(s.replace(key,key+"""
    if (b->damage_count == 2 && b->damage[0].x == 40) {
        CGContextSetRGBFillColor(_pixels, 0, 1, 0, 1);
        CGContextFillRect(_pixels, physical((CanvasRect){56,56,4,4},sx,sy));
    }"""))
PY2
cp platforms/ios/Chart.m original.m
cp scripts/test-ios.sh full.sh
sed -i '' '/if \[\[ "\$root" == canvas \]\]; then/,/elif \[\[ "\$root" == windowed/ { /tests+=(-only-testing:BasisUITests)/d; }' scripts/test-ios.sh
reject() {
    local code=0
    bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > run.txt 2>&1 || code=$?
    echo "$1 exit=$code"
    test "$code" == 65
    bundle=$(awk '/tests.xcresult$/ {print $1}' run.txt | tail -1)
    xcrun xcresulttool get test-results summary --path "$bundle" > summary.txt
    grep "board full pixel comparison at $2" summary.txt || { tail -30 run.txt; cat summary.txt; exit 1; }
}
sed 's/^    CGContextClearRect(_pixels,/    if (b->fill_count) CGContextClearRect(_pixels,/' original.m > platforms/ios/Chart.m
reject no-clear 10
sed 's/CGContextClip(_pixels);/CGContextEOClip(_pixels);/' original.m > platforms/ios/Chart.m
reject ignored-intersection 4
cp original.m platforms/ios/Chart.m
cp full.sh scripts/test-ios.sh
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > restored.txt 2>&1
grep -E '^XCTest discovered|^ChartE2 frame (4|5|10|11) |^ChartE2 exit ' restored.txt
