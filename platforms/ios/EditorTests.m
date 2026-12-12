#if BASIS_ROOT == 3
#import <XCTest/XCTest.h>
#import "TestWindow.h"
#import <objc/runtime.h>
#include "editor_journey.h"
#include "editor_replay.h"

@interface FaultEditors : CounterController
@property(nonatomic) BOOL reject;
@property(nonatomic, copy) void (^duringApply)(void);
@property(nonatomic) int calls, boxes, values;
@end

@implementation FaultEditors
- (BOOL)applyEditors:(const EditorBatch *)batch {
    self.calls++;
    if (self.duringApply) self.duringApply();
    self.boxes += batch->column.changed;
    for (int i = 0; i < batch->order.count; i++) {
        self.boxes += batch->changes[i].box.changed;
        self.values += batch->changes[i].has_value;
    }
    return !self.reject && [super applyEditors:batch];
}
@end

#define ROWS(a) ((int)(sizeof(a)/sizeof((a)[0])))

@interface EditorTests : XCTestCase
@property(nonatomic) UIWindow *window;
@property(nonatomic) NSMutableDictionary *identities;
@end

@implementation EditorTests
- (void)setUp {
    [super setUp];
    self.continueAfterFailure = NO;
    self.window = awaitWindow(self);
    XCTAssertNotNil(self.window);
}

- (FaultEditors *)mount:(FaultEditors *)old {
    FaultEditors *h = [FaultEditors new];
    if (old) {
        XCTAssertTrue([h inheritSession:old]);
        XCTAssertNil(old.column);
        XCTAssertFalse(old.scheduled);
        [old.view removeFromSuperview];
    } else {
        self.identities = [NSMutableDictionary dictionary];
    }
    h.view.frame = CGRectMake(0, 0, 320, 120);
    [h beginAppearanceTransition:YES animated:NO];
    [self.window addSubview:h.view];
    [h endAppearanceTransition];
    return h;
}

- (void)checkDetached:(BasisEditorField *)field {
    XCTAssertNil(field.column);
    XCTAssertNil(field.superview);
    XCTAssertNil(field.delegate);
    XCTAssertFalse(field.isFirstResponder);
    XCTAssertFalse(field.allControlEvents & UIControlEventAllEditingEvents);
}

- (void)checkReleased:(EditorColumn *)column fields:(NSArray *)fields {
    for (BasisEditorField *field in fields) [self checkDetached:field];
    XCTAssertEqual(column.subviews.count, 0);
    XCTAssertEqual(column.mounts, column.removals);
    XCTAssertNil(column.schedule);
    XCTAssertNil(column.superview);
}

- (void)close:(FaultEditors *)h {
    EditorColumn *column = h.editors;
    NSArray *fields = column.subviews;
    int instance = h.instance;
    XCTAssertTrue([h close]);
    XCTAssertEqual(basis_stat(instance, BASIS_SCOPES), -1);
    XCTAssertFalse(h.scheduled);
    XCTAssertFalse(h.generation);
    XCTAssertNil(h.column);
    XCTAssertNil(h.editors);
    XCTAssertEqual(h.paragraphs.count, 0);
    [self checkReleased:column fields:fields];
    [h beginAppearanceTransition:NO animated:NO];
    [h.view removeFromSuperview];
    [h endAppearanceTransition];
}

// Native actions go through UITextInput. Only already captured (stale)
// callbacks are replayed as snapshots, with their original host and tag.
- (BOOL)action:(int)action host:(FaultEditors *)h original:(BasisEditorField *)b {
    const EditorValue *v = action < ROWS(e3_samples) ? &e3_samples[action] : NULL;
    switch (action) {
        case 0: return YES;
        case 1: return [b becomeFirstResponder];
        case 2:
            [b setMarkedText:[NSString stringWithCharacters:v->text length:v->units]
               selectedRange:NSMakeRange(v->start, v->end - v->start)];
            return YES;
        case 3: return [h move:b to:0];
        case 4: case 60:
            [b insertText:[NSString stringWithCharacters:v->text length:v->units]];
            return YES;
        case 61: {
            UITextPosition *a = [b positionFromPosition:b.beginningOfDocument offset:v->start];
            UITextPosition *z = [b positionFromPosition:b.beginningOfDocument offset:v->end];
            b.selectedTextRange = [b textRangeFromPosition:a toPosition:z];
            return YES;
        }
        case 62: [b setMarkedText:@"" selectedRange:NSMakeRange(0, 0)]; [b unmarkText]; return YES;
        case 63: [b unmarkText]; return YES;
        case 18: case 64: case 65: case 66:
            return [h sendSnapshot:action == 18 ? &e3_samples[66] : v
                        generation:b.generation tag:(int32_t)b.tag];
        default: return basis_editor_fixture(h.instance, action);
    }
}

- (void)checkField:(BasisEditorField *)field host:(FaultEditors *)h offset:(int)offset {
    XCTAssertEqual(field.class, BasisEditorField.class);
    XCTAssertEqual(field.column, h.editors);
    XCTAssertEqual(field.window, self.window);
    XCTAssertEqual(field.delegate, field);
    XCTAssertFalse(field.hidden);
    XCTAssertEqual(field.generation, h.generation);
    XCTAssertEqual(field.key, [h stat:offset+EDITOR_KEY]);
    XCTAssertEqual(field.tag, [h stat:offset+EDITOR_TAG]);
    NSMutableArray *identity = [NSMutableArray array];
    for (int j = EDITOR_KEY; j <= EDITOR_NODE_GEN; ++j) {
        int item = [h stat:offset+j];
        XCTAssertGreaterThanOrEqual(item, 0);
        [identity addObject:@(item)];
    }
    if (!self.identities[@(field.tag)]) self.identities[@(field.tag)] = identity;
    XCTAssertEqualObjects(self.identities[@(field.tag)], identity);
    EditorValue v = field.snapshot;
    XCTAssertEqual(v.focused, field.isFirstResponder);
    XCTAssertEqual(v.units, field.text.length);
    XCTAssertEqual(v.marked_start >= 0, field.markedTextRange != nil);
    if (v.focused) {
        XCTAssertNotNil(field.selectedTextRange);
        XCTAssertEqual(v.start, [field offsetFromPosition:field.beginningOfDocument toPosition:field.selectedTextRange.start]);
        XCTAssertEqual(v.end, [field offsetFromPosition:field.beginningOfDocument toPosition:field.selectedTextRange.end]);
    }
    int values[] = {v.version,v.start,v.end,v.marked_start,v.marked_end,v.focused,v.units};
    for (int j = 0; j < ROWS(values); ++j)
        XCTAssertEqual([h stat:offset+EDITOR_VERSION+j], values[j], @"key=%d field=%d", field.key, j);
    for (int j = 0; j < v.units; ++j)
        XCTAssertEqual([h stat:offset+EDITOR_TEXT+j], [field.text characterAtIndex:j]);
}

- (NSString *)units:(EditorValue)v {
    NSMutableArray *text = [NSMutableArray array];
    for (int i = 0; i < v.units; ++i) [text addObject:@(v.text[i])];
    return [text componentsJoinedByString:@","];
}

- (void)replay:(int)track path:(int)path {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *original = h.editors.subviews[1];
    NSArray *previous = @[];
    int count = track == 3 ? ROWS(e3) : track == 2 ? ROWS(e2) : ROWS(e1);
    int step = 0;
    for (int k = 0; k < count; ++k) {
        if (track == 3 && e3[k][0] != path) continue;
        int action = track == 3 ? e3[k][1] : track == 2 ? e2[k] : e1[k][path == 1];
        BOOL accepted = YES;
        if (action == 80) {
            EditorColumn *retired = h.editors;
            h = [self mount:h];
            [self checkReleased:retired fields:previous];
            previous = @[];
        } else if (step) {
            h.calls = h.boxes = h.values = 0;
            h.reject = action == 3;
            accepted = [self action:action host:h original:original];
            if (track != 3) XCTAssertEqual(accepted, action != 18);
            if (action == 1 || action == 2 || action == 4 || (60 <= action && action <= 63))
                XCTAssertTrue(h.scheduled, @"missing notification for %d", action);
            XCTAssertEqual([h flush], action != 3 && action != 14);
        }
        EditorColumn *column = h.editors;
        [column layoutIfNeeded];
        int n = [h stat:EDITOR_COUNT];
        XCTAssertLessThanOrEqual(h.calls, 1);
        XCTAssertEqual(column.subviews.count, n);
        XCTAssertEqual(column.mounts, [h stat:EDITOR_MOUNTS]);
        XCTAssertEqual(column.removals, [h stat:EDITOR_DISPOSALS]);
        XCTAssertTrue(CGRectEqualToRect(column.frame, h.view.bounds));
        XCTAssertTrue(CGSizeEqualToSize(column.contentSize, CGSizeMake(n ? 320 : 0, n*48)));
        XCTAssertGreaterThanOrEqual(column.layouts, column.mounts);
        NSMutableArray *keys = [NSMutableArray array], *shown = [NSMutableArray array];
        for (BasisEditorField *old in previous) {
            if (![column.subviews containsObject:old]) [self checkDetached:old];
        }
        for (int i = 0; i < n; ++i) {
            int offset = EDITOR_ROW + i*EDITOR_STRIDE;
            int key = [h stat:offset+EDITOR_KEY];
            [keys addObject:@(key)];
            BasisEditorField *logical = nil;
            for (BasisEditorField *f in column.subviews) if (f.key == key) logical = f;
            XCTAssertNotNil(logical);
            [self checkField:logical host:h offset:offset];
            BasisEditorField *field = column.subviews[i];
            for (BasisEditorField *old in previous) if (old.key == field.key) XCTAssertEqual(old, field);
            XCTAssertTrue(CGRectEqualToRect(field.frame, CGRectMake(0, i*48, 320, 48)));
            EditorValue v = field.snapshot;
            if (track == 2) {
                [shown addObject:[NSString stringWithFormat:@"%d:%ld:%@:%d,%d,%d,%d,%d,%d",
                    field.key,(long)field.tag,[self units:v],v.version,v.start,v.end,v.marked_start,v.marked_end,v.focused]];
            } else {
                [shown addObject:@(field.key)];
                XCTAssertEqual(field.tag, field.key-'A'+1);
                if (field.key != 'B') XCTAssertEqualObjects(field.text, ([NSString stringWithFormat:@"%c",field.key]));
                if (track == 3) XCTAssertEqual(field.key, 'A'+i);
            }
        }
        previous = column.subviews;
        NSMutableString *line = [NSMutableString stringWithFormat:@"E%d path=%d step=%d action=%d",track,path,step,action];
        if (track == 3) [line appendFormat:@" accepted=%d",accepted];
        else [line appendFormat:@" keys=%@ shown=%@",[keys componentsJoinedByString:@","],
                  [shown componentsJoinedByString:track == 1 ? @"," : @"/"]];
        if (track == 1) [line appendFormat:@" base=%lu",(unsigned long)h.commits];
        if (track == 2) [line appendFormat:@" content=%.0f,%.0f",column.contentSize.width,column.contentSize.height];
        else {
            BasisEditorField *b = track == 1 ? original : column.subviews[1];
            EditorValue v = b.snapshot;
            [line appendFormat:@" edit=%d,%d,%d,%d,%d,%d,%@",v.version,v.start,v.end,v.marked_start,v.marked_end,v.focused,[self units:v]];
        }
        [line appendFormat:@" work=%d,",h.calls];
        if (track == 1) [line appendFormat:@"%d,%d,",h.boxes,h.values];
        [line appendFormat:@"%ld,%lu,%lu",(long)h.measured,(unsigned long)column.frameWrites,(unsigned long)column.updates];
        if (track == 3) [line appendFormat:@",%lu,%lu",(unsigned long)column.texts,(unsigned long)column.selections];
        [line appendString:@" stats="];
        int limit = track == 1 ? EDITOR_RETRY+1 : track == 2 ? EDITOR_PENDING_WRITES : EDITOR_STATS;
        for (int j = 0; j < limit; ++j) [line appendFormat:@"%@%d",j ? @"," : @"",[h stat:j]];
        NSLog(@"BasisEditor %@ layouts=%lu snapshots=%lu setters=%lu measures=%lu decisions=%lu",line,(unsigned long)column.layouts,
              (unsigned long)column.snapshots,(unsigned long)column.selectionWrites,
              (unsigned long)column.nativeMeasures,(unsigned long)column.decisions);
        ++step;
        if (track == 1 && path == 2 && h.reject) break;
    }
    [self close:h];
    NSLog(@"BasisEditor E%dClose path=%d clean=1", track,path);
}

- (void)testRegistration {
    // Enumerate application-owned UITextInput controls from the loaded
    // image, then match the registered class against actual row instances.
    unsigned int count = 0;
    const char **names = objc_copyClassNamesForImage(class_getImageName(CounterController.class), &count);
    NSMutableSet *types = [NSMutableSet set];
    for (unsigned int i = 0; i < count; ++i) {
        Class cls = objc_getClass(names[i]);
        if ([cls conformsToProtocol:@protocol(UITextInput)]) [types addObject:NSStringFromClass(cls)];
    }
    free(names);
    CounterController *live = (CounterController *)self.window.rootViewController;
    XCTAssertEqual(live.editors.subviews.count, 3);
    NSMutableSet *seen = [NSMutableSet set];
    for (BasisEditorField *field in live.editors.subviews) {
        XCTAssertEqual(field.class, BasisEditorField.class);
        XCTAssertTrue([field isKindOfClass:UITextField.class]);
        XCTAssertEqual(field.delegate, field);
        XCTAssertTrue([field.allTargets containsObject:field]);
        [seen addObject:NSStringFromClass(field.class)];
    }
    XCTAssertEqualObjects(seen, types);
}

- (void)testPendingAndInFlight {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *b = h.editors.subviews[1];
    XCTAssertTrue([b becomeFirstResponder]);
    XCTAssertTrue([h move:b to:0]);
    XCTAssertTrue([h flush]);
    NSUInteger writes = h.editors.updates;
    XCTAssertTrue(basis_editor_fixture(h.instance, 6));
    h.duringApply = ^{ [b insertText:@"你"]; };
    XCTAssertTrue([h flush]);
    h.duringApply = nil;
    XCTAssertEqual([h stat:BASIS_QUEUED], 1);
    XCTAssertTrue(h.scheduled);
    XCTAssertTrue([h flush]);
    XCTAssertEqual([h stat:BASIS_QUEUED], 0);
    XCTAssertEqual(h.editors.updates, writes);
    XCTAssertEqualObjects(b.text, @"你");
    [self checkField:b host:h offset:EDITOR_ROW];
    XCTAssertTrue(basis_editor_fixture(h.instance, 17));
    XCTAssertEqual([h stat:BASIS_PENDING], 1);
    [self close:h];
}

- (void)testInputLimit {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *field = h.editors.subviews[1];
    XCTAssertTrue([field becomeFirstResponder]);
    XCTAssertTrue([h flush]);
    NSString *limit = [@"" stringByPaddingToLength:EDITOR_UNITS withString:@"a" startingAtIndex:0];
    [field insertText:limit];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(field.text, limit);
    NSUInteger decisions = h.editors.decisions;
    [field insertText:@"😀"];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(field.text, limit);
    [field replaceRange:field.selectedTextRange withText:@"a"];
    [field setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(field.text, limit);
    XCTAssertNil(field.markedTextRange);
    XCTAssertGreaterThanOrEqual(h.editors.decisions, decisions+3);
    XCTAssertEqual(h.editors.snapshots, 2);
    UITextPosition *a = [field positionFromPosition:field.endOfDocument offset:-2];
    field.selectedTextRange = [field textRangeFromPosition:a toPosition:field.endOfDocument];
    [field setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    XCTAssertNotNil(field.markedTextRange);
    [field setMarkedText:@"nin" selectedRange:NSMakeRange(3, 0)];
    [field insertText:@"你们好"];
    XCTAssertTrue([h flush]);
    XCTAssertNotNil(field.markedTextRange);
    XCTAssertTrue([field.text hasSuffix:@"ni"]);
    [field insertText:@"😀"];
    XCTAssertTrue([h flush]);
    XCTAssertNil(field.markedTextRange);
    XCTAssertTrue([field.text hasSuffix:@"😀"]);
    XCTAssertEqual(field.text.length, EDITOR_UNITS);
    XCTAssertEqual(h.editors.snapshots, 4);
    [self checkField:field host:h offset:EDITOR_ROW+EDITOR_STRIDE];
    [self close:h];
}

- (void)testRelease {
    NSHashTable *weak = [NSHashTable weakObjectsHashTable];
    for (int i = 0; i < 3; ++i) @autoreleasepool {
        FaultEditors *h = [self mount:nil];
        [weak addObject:h];
        [weak addObject:h.editors];
        for (BasisEditorField *field in h.editors.subviews) [weak addObject:field];
        BasisEditorField *b = h.editors.subviews[1];
        XCTAssertTrue([b becomeFirstResponder]);
        [b setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
        XCTAssertTrue(h.scheduled);
        [self close:h];
    }
    NSPredicate *released = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        @autoreleasepool { return !weak.allObjects.count; }
    }];
    // Passing the weak table itself to XCTest keeps its members alive
    // while the expectation is describing its object.
    [self expectationForPredicate:released evaluatedWithObject:self.window handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    XCTAssertEqualObjects(weak.allObjects, @[]);
}

- (void)testReplay {
    for (int path = 0; path < 3; path++) [self replay:1 path:path];
    [self replay:2 path:0];
    XCTAssertTrue(basis_editor_fixture(0, 2));
    FaultEditors *duplicate = [self mount:nil];
    XCTAssertNil(duplicate.column);
    XCTAssertEqual(duplicate.commits, 0);
    XCTAssertFalse(duplicate.generation);
    XCTAssertFalse([duplicate flush]);
    [duplicate.view removeFromSuperview];
    NSLog(@"BasisEditor E2Duplicate refused=1");
    for (int path = 0; path < 6; path++) [self replay:3 path:path];
}
@end
#endif
