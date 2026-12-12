- (void)testRecoveryInput {
    for (NSString *value in @[@"A", @"\u200B", @"\u200D", @"\n"]) {
        FaultController *h = [self mount];
        h.reject = YES;
        [self event:BASIS_PRESS host:h];
        [h tint];
        XCTAssertFalse([h flush]);
        XCTAssertEqual(h.commits, 1u);
        h.reject = NO;
        XCTAssertTrue([h send:BASIS_CAPTION caption:value]);
        BOOL retried = [h flush], repeated = [h flush];
        Paragraph *p = h.paragraphs.allValues.firstObject;
        NSLog(@"EXTRA U+%04x retried=%d repeated=%d inputs=%d commits=%lu scheduled=%d shown=%@ width=%.1f",
            [value characterAtIndex:0], retried, repeated, [h stat:BASIS_INPUTS], (unsigned long)h.commits,
            h.scheduled, h.label.paragraph.text, p ? CTLineGetTypographicBounds(p.line, NULL, NULL, NULL) : -1);
        XCTAssertTrue(retried && repeated, @"retry rejected U+%04x", [value characterAtIndex:0]);
        XCTAssertEqualObjects(h.label.paragraph.text, value);
        XCTAssertEqual(h.commits, 2u);
        XCTAssertFalse(h.scheduled);
        [self finish:h];
    }
}
- (void)testRepeatedReattachment {
    FaultController *h = [self mount];
    NSUInteger presses = 0;
    for(int i = 0; i < 4; ++i) {
        uint32_t generation = h.generation;
        UIButton *button = h.button;
        [self event:BASIS_PRESS host:h];
        [self event:BASIS_REBIND host:h];
        [self event:BASIS_SHARE host:h];
        presses++;
        h.reject = YES;
        XCTAssertFalse([h flush]);
        [self event:BASIS_PRESS host:h];
        presses++;
        FaultController *r = [FaultController new];
        XCTAssertTrue([r inheritSession:h]);
        XCTAssertFalse([h flush]);
        XCTAssertEqual(button.allTargets.count, 0u);
        XCTAssertFalse([r sendButton:BASIS_PRESS generation:generation tag:3+4*i sequence:0]);
        r.view.frame = h.view.frame;
        [r beginAppearanceTransition:YES animated:NO];
        [h.view.window addSubview:r.view];
        [h.view removeFromSuperview];
        [r endAppearanceTransition];
        XCTAssertEqual(r.commits, 1u);
        XCTAssertEqual(r.button.tag, 7+4*i);
        XCTAssertEqualObjects(r.label.paragraph.text, @(10+2*presses).stringValue);
        XCTAssertEqual(r.sharedTitle, r.label.paragraph);
        XCTAssertEqual([r stat:BASIS_BUILDS], 1);
        XCTAssertEqual(h.measured, h.retired);
        XCTAssertEqual(h.freed, h.measured);
        h = r;
    }
    [self finish:h];
}
