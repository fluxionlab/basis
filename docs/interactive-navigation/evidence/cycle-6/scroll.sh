#!/usr/bin/env bash
# Compare identical vertical drags before any navigation on the Q-06 baseline
# and the current checkout. A normal swipe and a held drag are separate.
set -euo pipefail
src="$PWD"
run=$(mktemp -d "$src/_build/n2-scroll.XXXXXX")
git archive "${1:-29b21f5}" scripts platforms/ios platforms/shared src moon.mod moon.work README.mbt.md | tar -xf - -C "$run"
ln -s "$src/.deps" "$run/.deps"
cd "$run"
export TMPDIR="$run/_build/tmp"
mkdir -p "$TMPDIR"
python3 - <<'PY'
from pathlib import Path
p = Path("scripts/test-ios.sh")
s = p.read_text().replace("tests=(-only-testing:BasisTests)","tests=(-only-testing:BasisUITests)")
s = s.replace('tests+=(-only-testing:BasisUITests)',':')
p.write_text(s[:s.index("        bundle=")]+'    fi\ndone\n')
p = Path('platforms/ios/WindowGestureTests.m')
s = p.read_text().split('@implementation WindowGestureTests')[0]+'@implementation WindowGestureTests\n'
for n,(x,hold) in enumerate([(0.03,0.1),(0.03,0.01),(0.5,0.1),(0.5,0.01)]):
    s += '''
- (void)testScroll%d {
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *picture = app.images[@"插图"];
    XCTAssertTrue([picture waitForExistenceWithTimeout:5]);
    XCUICoordinate *bottom = [app coordinateWithNormalizedOffset:CGVectorMake(%f, 0.78)];
    [bottom pressForDuration:%f thenDragToCoordinate:
        [app coordinateWithNormalizedOffset:CGVectorMake(%f, 0.32)]];
    [self expectationForPredicate:[NSPredicate predicateWithFormat:@"exists == NO"] evaluatedWithObject:picture handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    [app terminate];
}
''' % (n,x,hold,x)
p.write_text(s+'@end\n')
PY
bash scripts/build-button-root.sh article
rc=0
bash scripts/test-ios.sh "$run/_build/hosts/article/button_native.c" article >out.txt 2>&1 || rc=$?
echo "rev=${1:-29b21f5} exit=$rc"
xcrun xcresulttool get test-results summary --path _build/hosts/run.*/tests.xcresult
exit "$rc"
