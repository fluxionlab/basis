#!/usr/bin/env bash
# From the clean product clone after the regular portable build; use an
# isolated test fixture and the unmodified production controller and chart.
set -euo pipefail
mkdir -p _build/tmp
root=$PWD
fixture=$(mktemp -d "$root/_build/tmp/accept3.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R src platforms scripts "$fixture/"
cd "$fixture"
python3 - <<'PY'
from pathlib import Path
p = Path('platforms/ios/ChartTests.m')
s = p.read_text()
at = '    XCTAssertTrue([h close]);'
assert s.count(at) == 1
s = s.replace(at, r'''
    // Retouch displayed geometry while scrolled. Use window coordinates
    // computed independently from the layout and the requested scroll.
    [page setContentOffset:CGPointMake(0,32) animated:NO];
    [h.view layoutIfNeeded];
    CGFloat cx = h.view.bounds.size.width / 2 - 64;
    NSSet *probe = [NSSet setWithObject:token];
    token.point = CGPointMake(cx, 48+48-32);
    XCTAssertEqual([h.view hitTest:token.point withEvent:nil], chart);
    [chart touchesBegan:probe withEvent:nil];
    XCTAssertEqual(h.response, 7);
    XCTAssertFalse(page.scrollEnabled);
    XCTAssertEqual(page.contentOffset.y, 32);
    int previous = 48;
    for (NSNumber *n in @[@12, @148, @64, @48, @80]) {
        int pos = n.intValue;
        token.point = CGPointMake(cx, 48+pos-32);
        [chart touchesMoved:probe withEvent:nil];
        XCTAssertEqual(h.response, 7);
        XCTAssertFalse(page.scrollEnabled);
        XCTAssertEqual([h stat:CANVAS_VALUE], pos);
        XCTAssertEqual(page.contentOffset.y, 32);
        XCTAssertEqual(h.calls, 0);
        [self checkImage:chart value:previous scale:s];
        XCTAssertTrue([h flush]);
        XCTAssertEqual(h.calls, 1);
        XCTAssertEqual([h stat:CANVAS_CAPTURES], 1);
        [self checkImage:chart value:pos scale:s];
        XCTAssertEqual(page.contentOffset.y, 32);
        previous = pos;
        h.calls = 0;
    }
    // Refuse two candidate presentations, then terminate and re-grab
    // the old displayed marker in the same frame before retrying.
    token.point = CGPointMake(cx, 48+32-32);
    [chart touchesMoved:probe withEvent:nil];
    XCTAssertEqual([h stat:CANVAS_VALUE], 32);
    h.refuse = YES;
    for (int j = 0; j < 2; ++j) {
        XCTAssertFalse([h flush]);
        XCTAssertEqual(h.calls, j+1);
        XCTAssertTrue(h.scheduled);
        [self checkImage:chart value:80 scale:s];
    }
    [chart touchesEnded:probe withEvent:nil];
    XCTAssertTrue(page.scrollEnabled);
    XCTAssertEqual(chart.contacts, 0u);
    XCTAssertEqual(h.response, 1);
    token.point = CGPointMake(cx, 48+80-32);
    [chart touchesBegan:probe withEvent:nil];
    XCTAssertEqual(h.response, 7);
    XCTAssertFalse(page.scrollEnabled);
    h.refuse = NO;
    XCTAssertTrue([h flush]);
    XCTAssertEqual(h.calls, 3);
    XCTAssertEqual(h.damage.width, 256);
    XCTAssertEqual(h.damage.height, 160);
    [self checkImage:chart value:32 scale:s];
    XCTAssertEqual([h stat:CANVAS_CAPTURES], 1);
    XCTAssertEqual(chart.contacts, 1u);
    XCTAssertTrue([h close]);
    XCTAssertTrue(page.scrollEnabled);
    NSLog(@"ChartE1 accept3 scroll=32 boundaries=2 moves=5 refusals=2 regrab=1 pendingClose=1 comparisons=13 pixels=%d", 256*160*s*s*13);''')
p.write_text(s)
PY
if [[ ${1:-} == --double-offset ]]; then
    # Fault only when the event arrives after scrolling. The original
    # replay alone never presses while the parent is away from zero.
    sed -i '' 's/y:point.y \* 160/y:(point.y + ((UIScrollView *)self.superview).contentOffset.y) * 160/' platforms/ios/Chart.m
    sed -i '' '/if \[\[ "\$root" == canvas \]\]; then/,/elif \[\[ "\$root" == windowed/ { /tests+=(-only-testing:BasisUITests)/d; }' scripts/test-ios.sh
fi
code=0
bash scripts/test-ios.sh "$root/_build/hosts/canvas/button_native.c" canvas > run.txt 2>&1 || code=$?
if [[ ${1:-} == --double-offset ]]; then
    echo "double offset exit=$code"
    test "$code" == 65
    bundle=$(awk '/tests.xcresult$/ {print $1}' run.txt | tail -1)
    xcrun xcresulttool get test-results summary --path "$bundle" | grep 'h.response.*failed.*0.*7'
    exit 0
fi
if [[ $code != 0 ]]; then
    tail -30 run.txt
    bundle=$(awk '/tests.xcresult$/ {print $1}' run.txt | tail -1)
    if [[ -n "$bundle" ]]; then xcrun xcresulttool get test-results summary --path "$bundle"; fi
    exit "$code"
fi
grep -E '^XCTest discovered|^ChartE1 accept3|^ChartE1 geometry' run.txt
test "$(grep -c '^ChartE1 accept3 ' run.txt)" == 1
