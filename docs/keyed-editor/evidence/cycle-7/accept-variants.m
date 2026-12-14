- (void)testHandoverVariants {
    self.continueAfterFailure = YES;
    for (int path=0; path<6; path++) {
        FaultEditors *h = [self mount:nil];
        BasisEditorField *b = h.editors.subviews[1];
        XCTAssertTrue([b becomeFirstResponder]);
        XCTAssertTrue([h flush]);
        [b setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
        if (path != 2) {
            XCTAssertTrue([h flush]);
            XCTAssertTrue(basis_editor_fixture(h.instance, 74));
            XCTAssertTrue([h flush]);
            XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 1);
        }
        if (path == 1) {
            XCTAssertTrue([h move:b to:0]);
            h.reject = YES;
            XCTAssertFalse([h flush]);
        } else if (path == 3) {
            [b unmarkText];
        } else if (path == 4) {
            [b setMarkedText:@"" selectedRange:NSMakeRange(0, 0)];
            [b unmarkText];
        } else if (path == 5) {
            [b insertText:@"你"];
        }
        h = [self mount:h];
        int i = path == 1 ? 0 : 1;
        b = h.editors.subviews[i];
        XCTAssertEqual(b.key, 66);
        for (int j=0; j<3; j++) XCTAssertTrue([h flush]);
        int off = EDITOR_ROW + i*EDITOR_STRIDE;
        EditorValue live = b.snapshot;
        int s=[h stat:off+EDITOR_MARKED_START], e=[h stat:off+EDITOR_MARKED_END];
        XCTAssertEqualObjects(b.text, path==4 ? @"" : path==5 ? @"你" : @"ni");
        XCTAssertTrue(b.isFirstResponder);
        XCTAssertEqual(live.version, [h stat:off+EDITOR_VERSION]);
        XCTAssertEqual(live.start, [h stat:off+EDITOR_START]);
        XCTAssertEqual(live.end, [h stat:off+EDITOR_END]);
        XCTAssertTrue(live.marked_start==s && live.marked_end==e,
            @"path=%d actual=(%d,%d) business=(%d,%d)",path,live.marked_start,live.marked_end,s,e);
        [self close:h];
    }
}
