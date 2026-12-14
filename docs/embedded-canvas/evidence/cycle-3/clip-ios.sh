#!/usr/bin/env bash
# Read Core Graphics' effective clip on the deterministic chart, without
# publishing instrumentation in the app. Run on macOS after the canvas build.
set -euo pipefail
mkdir -p _build/tmp
root="$PWD"
fixture=$(mktemp -d "$root/_build/tmp/chart-clip.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R src platforms scripts "$fixture/"
cd "$fixture"
python3 - <<'PY'
from pathlib import Path
def insert(file, key, code):
    p = Path('platforms/ios') / file
    s = p.read_text()
    assert s.count(key) == 1
    p.write_text(s.replace(key, code))

insert('Chart.h', '@interface Chart : UIView', '@interface Chart : UIView\n@property(nonatomic) CGRect clip;')
insert('Chart.m', '    CGContextClip(_pixels);',
       '    CGContextClip(_pixels);\n    self.clip = CGContextGetClipBoundingBox(_pixels);')
insert('ChartTests.m', '        [self checkImage:chart value:shown scale:s];', '''
        if (h.calls && !h.refuse) {
            CGRect clip = chart.clip;
            NSLog(@"ChartE1 clip %d %.0f %.0f %.0f %.0f", step, clip.origin.x, clip.origin.y, clip.size.width, clip.size.height);
            CGRect expected = step == 3 ? CGRectMake(52*s, 52*s, 24*s, 40*s) : CGRectMake(0, 0, 256*s, 160*s);
            XCTAssertTrue(CGRectEqualToRect(clip, expected), @"effective clip at %d", step);
        }
        [self checkImage:chart value:shown scale:s];''')
PY
cp platforms/ios/Chart.m observer.m
sed '/^    CGContextClip(_pixels);/d' observer.m > platforms/ios/Chart.m
code=0
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > fault.txt 2>&1 || code=$?
echo "missing clip exit=$code"
test "$code" == 65
bundle=$(awk '/tests.xcresult$/ {print $1}' fault.txt | tail -1)
xcrun xcresulttool get test-results summary --path "$bundle" | grep 'effective clip at 3'
cp observer.m platforms/ios/Chart.m
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > restored.txt 2>&1
grep -E '^XCTest discovered|^ChartE1 clip|^ChartE1 geometry' restored.txt
test "$(grep -c '^ChartE1 clip ' restored.txt)" == 3
