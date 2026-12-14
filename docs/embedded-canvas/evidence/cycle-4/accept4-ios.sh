#!/usr/bin/env bash
# Run from a pristine clone after CI. Only the board journey test is extended.
set -euo pipefail
mkdir -p _build/tmp
root=$PWD
fixture=$(mktemp -d "$root/_build/tmp/accept4.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R src platforms scripts "$fixture/"
cd "$fixture"
python3 - <<'PY'
from pathlib import Path
p = Path('platforms/ios/ChartTests.m')
s = p.read_text()
at = '    [h.overlap detach];'
i = s.rindex(at)
s = s[:i] + r'''
    NSSet *press = [NSSet setWithObject:token];
    for (int phase=0; phase<3; phase++) {
        for (int end=CANVAS_UP;end<=CANVAS_CANCEL;end++) for (int x=56; x<=140; x+=84) {
            token.point = [board convertPoint:CGPointMake(x,64) toView:h.view];
            XCTAssertEqual([h.view hitTest:token.point withEvent:nil], board);
            [board touchesBegan:press withEvent:nil];
            XCTAssertEqual(h.response,x==56 ? 7 : 0);
            XCTAssertEqual(board.contacts,1u);
            XCTAssertEqual([h stat:CANVAS_CAPTURES],x==56 ? 1 : 0);
            XCTAssertEqual(page.scrollEnabled,x!=56);
            if (phase) {
                XCTAssertTrue([h loseBoard]);
                XCTAssertFalse(board.hasBacking);
                if (phase==2) XCTAssertTrue([h flush]);
            }
            if (end==CANVAS_UP) [board touchesEnded:press withEvent:nil];
            else [board touchesCancelled:press withEvent:nil];
            XCTAssertEqual(h.kind,end);
            XCTAssertEqual(h.response,x==56 ? 1 : 0);
            XCTAssertEqual(board.contacts,0u);
            XCTAssertEqual([h stat:CANVAS_POINTERS],0);
            XCTAssertEqual([h stat:CANVAS_CAPTURES],0);
            XCTAssertTrue(page.scrollEnabled);
            XCTAssertTrue([h flush]);
            XCTAssertTrue(board.hasBacking);
            [self checkBoard:board step:12 scale:s];
            [self checkImage:chart value:80 scale:s];
        }
    }
    NSLog(@"ChartE2 accept4 phase=3 terminal=2 pairs=12 clean=12 pixels=%d",256*160*s*s*24);
''' + s[i:]
p.write_text(s)
PY
code=0
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > run.txt 2>&1 || code=$?
if [[ "$code" != 0 ]]; then
    tail -30 run.txt
    bundle=$(awk '/tests.xcresult$/ {print $1}' run.txt | tail -1)
    if [[ -n "$bundle" ]]; then xcrun xcresulttool get test-results summary --path "$bundle"; fi
    exit "$code"
fi
grep -E '^XCTest discovered|^ChartE2 accept4|^ChartE1 geometry' run.txt
test "$(grep -c '^ChartE2 accept4 ' run.txt)" == 1
