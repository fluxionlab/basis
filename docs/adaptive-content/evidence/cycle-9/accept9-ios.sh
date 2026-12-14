#!/usr/bin/env bash
# Run when the simulator is free. Uses the editor replay archive built by G.
set -eu
sed '/^for trial in /,$d' docs/adaptive-content/evidence/cycle-7/ios-faults.sh > _build/c9-ios-prelude.sh
source _build/c9-ios-prelude.sh
test "$PWD" = "$dir"
cat > test.m <<'OBJC'
- (void)testRejectedDeleteRequest {
    int failed = 0;
    for (int early = 0; early < 2; ++early) @autoreleasepool {
        ManualPictureFrames *h = [self raceArticle:nil];
        NSInteger tag = h.editors.subviews.firstObject.tag;
        h.calls = 0;
        h.reject = YES;
        XCTAssertTrue(basis_editor_fixture(h.instance, 19));
        XCTAssertFalse([h flush]);
        XCTAssertEqual(h.calls, 1);
        XCTAssertEqual(h.editors.subviews.firstObject.tag, tag);
        h.reject = NO;
        h.ready = [[XCTestExpectation alloc] initWithDescription:@"late result"];
        NSString *encoded = [NSString stringWithUTF8String:picture_png[2]];
        NSData *data = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
        BOOL accepted = [h loadPicture:data request:6];
        if (accepted) {
            [self waitForExpectations:@[h.ready] timeout:5];
            XCTAssertTrue(h.deliveredOnMain);
            XCTAssertEqual(h.decodedHeight, 88);
        }
        h.ready = nil;
        XCTAssertTrue(basis_editor_fixture(h.instance, 130));
        if (accepted && early) h.delivery(h);
        XCTAssertTrue([h flush]);
        NSInteger next = h.editors.subviews.firstObject.tag;
        XCTAssertNotEqual(tag, next);
        if (accepted && !early) h.delivery(h);
        h.delivery = nil;
        XCTAssertTrue([h flush]);
        [h.view layoutIfNeeded];
        int pending = [h stat:EDITOR_PENDING_IMAGE], wanted = [h stat:EDITOR_WANTED_IMAGE];
        NSLog(@"C9 early=%d admitted=%d tag=%ld->%ld pending=%d wanted=%d token=%d actualPixels=%.0f display=%.0f y=%.0f",
            early, accepted, (long)tag, (long)next, pending, wanted, h.imageToken, h.illustration.image.size.height,
            h.illustration.bounds.size.height, h.editors.subviews.firstObject.frame.origin.y);
        failed += pending == 6 || wanted == 6 || h.imageToken == 6 || h.illustration.image != nil;
        [self close:h];
    }
    XCTAssertEqual(failed,0);
}
OBJC
python3 - <<'PY'
from pathlib import Path
tests=Path('platforms/ios/EditorTests.m')
token='- (void)testArticleRaces'
assert tests.read_text().count(token)==1
tests.write_text(tests.read_text().replace(token, Path('test.m').read_text()+token))
PY
rc=0
xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
    -derivedDataPath "$out/DerivedData" "BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture" \
    "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_EDITOR_REPLAY=1" \
    -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
    -only-testing:BasisTests/EditorTests/testRejectedDeleteRequest test > extra.log 2>&1 || rc=$?
echo "XCTest exit $rc"
grep -E 'Test Case .*testRejectedDeleteRequest|error:|C9 early=|warning:' extra.log
exit "$rc"
