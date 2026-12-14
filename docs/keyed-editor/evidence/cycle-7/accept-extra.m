- (void)testMarkedHandover {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *old = h.editors.subviews[1];
    XCTAssertTrue([old becomeFirstResponder]);
    XCTAssertTrue([h flush]);
    [old setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    XCTAssertTrue([h flush]);
    [self checkField:old host:h offset:EDITOR_ROW+EDITOR_STRIDE];
    h = [self mount:h];
    BasisEditorField *fresh = h.editors.subviews[1];
    int offset = EDITOR_ROW+EDITOR_STRIDE;
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(fresh.text, @"ni");
    XCTAssertTrue(fresh.isFirstResponder);
    int actual = fresh.snapshot.marked_start, business = [h stat:offset+EDITOR_MARKED_START];
    XCTAssertTrue(basis_editor_fixture(h.instance, 74));
    XCTAssertTrue([h flush]);
    int pending = [h stat:EDITOR_PENDING_WRITES];
    [self close:h];
    XCTAssertEqual(actual, business, @"after handover system=%d business=%d write pending=%d",actual,business,pending);
}

- (void)testMarkedRejectedHandover {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *old = h.editors.subviews[1];
    XCTAssertTrue([old becomeFirstResponder]);
    XCTAssertTrue([h flush]);
    [old setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    XCTAssertTrue([h move:old to:0]);
    h.reject = YES;
    XCTAssertFalse([h flush]);
    [old insertText:@"你"];
    h = [self mount:h];
    BasisEditorField *fresh = h.editors.subviews[0];
    XCTAssertEqualObjects(fresh.text, @"你");
    [self checkField:fresh host:h offset:EDITOR_ROW];
    [self close:h];
}

- (void)testFocusMoves {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *b = h.editors.subviews[1], *a = h.editors.subviews[0];
    XCTAssertTrue([b becomeFirstResponder]);
    XCTAssertTrue([h flush]);
    [b setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    XCTAssertTrue([h flush]);
    XCTAssertTrue([a becomeFirstResponder]);
    XCTAssertTrue([h flush]);
    [self checkField:b host:h offset:EDITOR_ROW+EDITOR_STRIDE];
    [self checkField:a host:h offset:EDITOR_ROW];
    [self close:h];
}
