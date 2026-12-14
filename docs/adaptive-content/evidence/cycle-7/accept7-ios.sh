#!/usr/bin/env bash
# Run from the clean clone, after G has built the editor replay archive.
set -euo pipefail
D=docs/adaptive-content/evidence/cycle-7
# Reuse only the isolated build prelude, from the same commit.
sed '/^for trial in /,$d' "$D/ios-faults.sh" >_build/c7-prelude.sh
source _build/c7-prelude.sh
test "$PWD" = "$dir"
if [[ ${C7_OLD:-0} == 1 ]]; then
    git -C "$root" show d99ffc5:platforms/ios/Counter.m >platforms/ios/Counter.m
fi
python3 - <<'PY'
from pathlib import Path
path=Path('platforms/ios/EditorTests.m')
text=path.read_text()
start=text.index('- (void)testArticleCoalescedClear')
setup=text[start:text.index('    XCTAssertTrue(basis_editor_fixture(h.instance, 129));',start)]
setup=setup.replace('testArticleCoalescedClear','testAcceptedImageWithInvalidSource').replace('    h.ready =', '''    XCTAssertTrue(basis_editor_fixture(h.instance, 9)); // prepend key 68
    XCTAssertTrue([h flush]);
    h.ready =''').replace('    [self waitForExpectations:', '''    XCTAssertTrue([h flush]); // publish placeholder before delivery
    [self waitForExpectations:''').replace('XCTAssertNil(h.illustration);','XCTAssertNotNil(h.illustration);')
proof='''
    XCTAssertTrue(basis_editor_fixture(h.instance, 9)); // duplicate key 68
    XCTAssertFalse([h flush]);
    XCTAssertNotNil(h.stagedImage);
    h.calls = 0;
    BOOL idle = [h flush];
    NSLog(@"C7 idle=%d calls=%d target=%d shown=%d staged=%d height=%.0f",idle,h.calls,[h stat:EDITOR_WANTED_IMAGE],h.imageToken,h.stagedImage!=nil,h.illustration.bounds.size.height);
    XCTAssertTrue(basis_editor_fixture(h.instance, 19)); // remove the duplicate
    BOOL repair = [h flush];
    BOOL again = [h flush];
    NSLog(@"C7 repair=%d again=%d calls=%d target=%d shown=%d staged=%d height=%.0f",repair,again,h.calls,[h stat:EDITOR_WANTED_IMAGE],h.imageToken,h.stagedImage!=nil,h.illustration.bounds.size.height);
    BOOL displayed = h.imageToken==5 && h.shownImage && h.illustration.image==h.shownImage && h.illustration.bounds.size.height==64;
    [self close:h];
    XCTAssertTrue(repair && again && displayed, @"accepted image lost after source repair");
}

'''
path.write_text(text[:start]+setup+proof+text[start:])
PY
rc=0
xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
    -derivedDataPath "$out/DerivedData" "BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture" \
    "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_EDITOR_REPLAY=1" \
    -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
    -only-testing:BasisTests/EditorTests/testAcceptedImageWithInvalidSource \
    -only-testing:BasisTests/EditorTests/testArticleCoalescedClear \
    -only-testing:BasisTests/EditorTests/testArticlePictures test >test.log 2>&1 || rc=$?
echo "xcodebuild exit $rc"
grep -E 'Test Case .*testA|C7 (idle|repair)|error:|Adaptive A5 clean' test.log
exit "$rc"
