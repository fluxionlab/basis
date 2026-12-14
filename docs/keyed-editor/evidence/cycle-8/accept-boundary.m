- (void)testTwoTransfersAtCapacity {
    // All three selections are valid within preedit at the UTF-16 limit.
    NSRange selections[] = { NSMakeRange(0,0), NSMakeRange(1,2), NSMakeRange(4,0) };
    for (int k = 0; k < 3; ++k) @autoreleasepool {
        FaultEditors *h = [self mount:nil];
        BasisEditorField *b = h.editors.subviews[1];
        XCTAssertTrue([b becomeFirstResponder] && [h flush]);
        NSString *prefix = [@"" stringByPaddingToLength:EDITOR_UNITS-4 withString:@"字" startingAtIndex:0];
        [b insertText:prefix];
        [b setMarkedText:@"n😀i" selectedRange:selections[k]];
        XCTAssertTrue([h flush]);
        NSString *expected = [prefix stringByAppendingString:@"n😀i"];
        for (int j = 0; j < 3; ++j) {
            XCTAssertEqualObjects(b.text, expected);
            XCTAssertTrue(b.isFirstResponder);
            XCTAssertEqual(b.snapshot.version, 2);
            XCTAssertEqual(b.snapshot.marked_start, EDITOR_UNITS-4);
            XCTAssertEqual(b.snapshot.marked_end, EDITOR_UNITS);
            XCTAssertEqual(b.snapshot.start, EDITOR_UNITS-4 + selections[k].location);
            XCTAssertEqual(b.snapshot.end, EDITOR_UNITS-4 + NSMaxRange(selections[k]));
            [self checkField:b host:h offset:EDITOR_ROW+EDITOR_STRIDE];
            XCTAssertTrue(basis_editor_fixture(h.instance, 74) && [h flush]);
            XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 1);
            if (j == 2) break;
            BasisEditorField *previous = b;
            h = [self mount:h];
            XCTAssertNotNil(h.editors);
            b = h.editors.subviews[1];
            XCTAssertFalse([self action:66 host:h original:previous]);
            XCTAssertTrue([h flush]);
            XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 0);
            XCTAssertEqual(h.editors.snapshots, 0);
            [self checkDetached:previous];
        }
        [b insertText:@"你"];
        XCTAssertTrue([h flush]);
        XCTAssertEqualObjects(b.text, [prefix stringByAppendingString:@"你"]);
        XCTAssertNil(b.markedTextRange);
        XCTAssertEqual(b.snapshot.version, 3);
        XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 0);
        XCTAssertTrue(basis_editor_fixture(h.instance, 76) && [h flush]);
        XCTAssertEqualObjects(b.text, @"好");
        [self checkField:b host:h offset:EDITOR_ROW+EDITOR_STRIDE];
        [self close:h];
    }
}
