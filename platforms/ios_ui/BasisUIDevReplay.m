#import "BasisUIDevReplay.h"

#if TARGET_OS_SIMULATOR

#import "BasisUIHost.h"

#include <string.h>

const NSUInteger BasisUIDevReplayMaxEvents = 512U;

static NSString *basisUIStringFromReplayEventText(const basis_ui_uplink_event_t *ev) {
    if (ev == NULL || ev->text_utf16_units <= 0) {
        return @"";
    }
    if (ev->text_utf16 != NULL) {
        return [[NSString alloc] initWithCharacters:ev->text_utf16
                                             length:(NSUInteger)ev->text_utf16_units] ?: @"";
    }
    if (ev->text_utf16le_bytes != NULL) {
        NSUInteger units = (NSUInteger)ev->text_utf16_units;
        uint16_t stackBuf[128];
        uint16_t *buf = (units <= 128U) ? stackBuf : (uint16_t *)malloc(units * sizeof(uint16_t));
        if (buf == NULL) {
            return @"";
        }
        for (NSUInteger i = 0U; i < units; i++) {
            buf[i] = basis_ui_wire_read_u16_le(ev->text_utf16le_bytes + i * 2U);
        }
        NSString *s = [[NSString alloc] initWithCharacters:buf length:units] ?: @"";
        if (buf != stackBuf) {
            free(buf);
        }
        return s;
    }
    return @"";
}

static BOOL basisUINodeMatchesExact(
    BasisUINodeView * _Nullable node,
    BasisUIDevReplayEntry *entry) {
    if (node == nil) {
        return NO;
    }
    if (node.viewId != entry.viewId) {
        return NO;
    }
    if (entry.viewKind != (basis_ui_view_kind_t)0 && node.viewKind != entry.viewKind) {
        return NO;
    }
    if (entry.a11yLabel.length > 0U) {
        NSString *actualLabel = node.accessibilityLabel ?: @"";
        if (![actualLabel isEqualToString:entry.a11yLabel]) {
            return NO;
        }
    }
    return YES;
}

static BasisUINodeView * _Nullable basisUIFindFallbackNode(
    BasisUIHost *host,
    BasisUIDevReplayEntry *entry) {
    if (host == nil || entry.a11yLabel.length == 0U) {
        return nil;
    }
    BasisUINodeView *found = [host viewWithAccessibilityLabel:entry.a11yLabel];
    if (found == nil) {
        return nil;
    }
    if (entry.viewKind != (basis_ui_view_kind_t)0 && found.viewKind != entry.viewKind) {
        return nil;
    }
    return found;
}

@interface BasisUIDevReplayEntry ()

@property (nonatomic, assign, readwrite) BOOL isCanvasPointer;
@property (nonatomic, assign, readwrite) int32_t viewId;
@property (nonatomic, assign, readwrite) basis_ui_view_kind_t viewKind;
@property (nonatomic, copy, readwrite) NSString *a11yLabel;
@property (nonatomic, assign, readwrite) basis_ui_uplink_kind_t eventKind;
@property (nonatomic, assign, readwrite) basis_ui_uplink_event_t event;
@property (nonatomic, copy, readwrite, nullable) NSString *textValue;
@property (nonatomic, assign, readwrite) int32_t canvasPointerId;
@property (nonatomic, assign, readwrite) int32_t canvasPointerKind;
@property (nonatomic, assign, readwrite) double canvasX;
@property (nonatomic, assign, readwrite) double canvasY;

@end

@implementation BasisUIDevReplayEntry

- (instancetype)initWithEvent:(const basis_ui_uplink_event_t *)ev
                     viewKind:(basis_ui_view_kind_t)viewKind
                    a11yLabel:(NSString * _Nullable)a11yLabel
                    textValue:(NSString * _Nullable)textValue {
    self = [super init];
    if (self != nil) {
        _isCanvasPointer = NO;
        _viewId = ev->view_id;
        _viewKind = viewKind;
        _a11yLabel = [a11yLabel ?: @"" copy];
        _eventKind = ev->kind;
        _event = *ev;
        /* Never retain borrowed pointers from caller stack or wire buffers. */
        _event.text_utf16 = NULL;
        _event.text_utf16le_bytes = NULL;
        _textValue = (textValue != nil) ? [textValue copy] : nil;
    }
    return self;
}

- (instancetype)initWithCanvasPointerViewId:(int32_t)viewId
                                    viewKind:(basis_ui_view_kind_t)viewKind
                                   a11yLabel:(NSString * _Nullable)a11yLabel
                                   pointerId:(int32_t)pointerId
                                        kind:(int32_t)kind
                                           x:(double)x
                                           y:(double)y {
    self = [super init];
    if (self != nil) {
        _isCanvasPointer = YES;
        _viewId = viewId;
        _viewKind = viewKind;
        _a11yLabel = [a11yLabel ?: @"" copy];
        _eventKind = (basis_ui_uplink_kind_t)0;
        memset(&_event, 0, sizeof(_event));
        _canvasPointerId = pointerId;
        _canvasPointerKind = kind;
        _canvasX = x;
        _canvasY = y;
    }
    return self;
}

- (BOOL)targetsSameViewAsViewId:(int32_t)viewId
                       viewKind:(basis_ui_view_kind_t)viewKind
                      a11yLabel:(NSString *)a11yLabel {
    return _viewId == viewId &&
           _viewKind == viewKind &&
           [_a11yLabel isEqualToString:(a11yLabel ?: @"")];
}

@end

@interface BasisUIDevReplay () {
    NSMutableArray<BasisUIDevReplayEntry *> *_entries;
    NSUInteger _maxEvents;
    NSUInteger _droppedCount;
    NSUInteger _lastReplayedCount;
    NSUInteger _lastSkippedCount;
    NSUInteger _lastFallbackMatchCount;
}
@end

@implementation BasisUIDevReplay

- (instancetype)init {
    return [self initWithMaxEvents:BasisUIDevReplayMaxEvents];
}

- (instancetype)initWithMaxEvents:(NSUInteger)maxEvents {
    self = [super init];
    if (self != nil) {
        _maxEvents = (maxEvents > 0U) ? maxEvents : BasisUIDevReplayMaxEvents;
        _entries = [NSMutableArray array];
        _droppedCount = 0U;
        _lastReplayedCount = 0U;
        _lastSkippedCount = 0U;
        _lastFallbackMatchCount = 0U;
    }
    return self;
}

- (NSUInteger)maxEvents {
    return _maxEvents;
}

- (NSUInteger)recordedCount {
    return _entries.count;
}

- (NSUInteger)droppedCount {
    return _droppedCount;
}

- (NSUInteger)lastReplayedCount {
    return _lastReplayedCount;
}

- (NSUInteger)lastSkippedCount {
    return _lastSkippedCount;
}

- (NSUInteger)lastFallbackMatchCount {
    return _lastFallbackMatchCount;
}

- (NSArray<BasisUIDevReplayEntry *> *)entries {
    return [_entries copy];
}

+ (BOOL)isRecordableUplinkKind:(basis_ui_uplink_kind_t)kind {
    switch (kind) {
        case BASIS_UI_UPLINK_PRESS:
        case BASIS_UI_UPLINK_POINTER_DOWN:
        case BASIS_UI_UPLINK_POINTER_UP:
        case BASIS_UI_UPLINK_POINTER_CANCEL:
        case BASIS_UI_UPLINK_SCROLL_CHANGED:
        case BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT:
        case BASIS_UI_UPLINK_TEXT_INPUT_FOCUS:
        case BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT:
        case BASIS_UI_UPLINK_NAV_TRANSACTION:
        case BASIS_UI_UPLINK_CANVAS_A11Y_ACTION:
            return YES;
        case BASIS_UI_UPLINK_IMAGE_LOADED:
        case BASIS_UI_UPLINK_IMAGE_FAILED:
        case BASIS_UI_UPLINK_ENVIRONMENT_CHANGED:
        case BASIS_UI_UPLINK_CANVAS_BACKING_LOST:
            return NO;
    }
    return NO;
}

- (void)appendEntryBounded:(BasisUIDevReplayEntry *)entry {
    while (_entries.count >= _maxEvents) {
        [_entries removeObjectAtIndex:0U];
        _droppedCount += 1U;
    }
    [_entries addObject:entry];
}

- (BasisUIDevReplayRecordOutcome)recordUplinkEvent:(const basis_ui_uplink_event_t *)event
                                          viewKind:(basis_ui_view_kind_t)viewKind
                                         a11yLabel:(NSString * _Nullable)a11yLabel {
    if (event == NULL || ![[self class] isRecordableUplinkKind:event->kind]) {
        return BasisUIDevReplayRecordIgnored;
    }
    NSString *safeLabel = a11yLabel ?: @"";

    if (event->kind == BASIS_UI_UPLINK_NAV_TRANSACTION &&
        event->nav_tx_phase == BASIS_UI_NAV_TX_CANCEL) {
        NSInteger startIdx = NSNotFound;
        for (NSInteger i = (NSInteger)_entries.count - 1; i >= 0; i--) {
            BasisUIDevReplayEntry *cur = _entries[(NSUInteger)i];
            if (!cur.isCanvasPointer &&
                cur.eventKind == BASIS_UI_UPLINK_NAV_TRANSACTION &&
                cur.event.nav_tx_id == event->nav_tx_id &&
                [cur targetsSameViewAsViewId:event->view_id viewKind:viewKind a11yLabel:safeLabel]) {
                if (cur.event.nav_tx_phase == BASIS_UI_NAV_TX_START) {
                    startIdx = i;
                    break;
                }
            }
        }
        if (startIdx != NSNotFound) {
            NSMutableIndexSet *toRemove = [NSMutableIndexSet indexSet];
            for (NSUInteger i = (NSUInteger)startIdx; i < _entries.count; i++) {
                BasisUIDevReplayEntry *cur = _entries[i];
                if (!cur.isCanvasPointer &&
                    cur.eventKind == BASIS_UI_UPLINK_NAV_TRANSACTION &&
                    cur.event.nav_tx_id == event->nav_tx_id &&
                    [cur targetsSameViewAsViewId:event->view_id viewKind:viewKind a11yLabel:safeLabel] &&
                    (cur.event.nav_tx_phase == BASIS_UI_NAV_TX_START ||
                     cur.event.nav_tx_phase == BASIS_UI_NAV_TX_PROGRESS)) {
                    [toRemove addIndex:i];
                }
            }
            [_entries removeObjectsAtIndexes:toRemove];
            return BasisUIDevReplayRecordCancelled;
        }
        /* Orphan CANCEL with no matching START is ignored so replay stays clean. */
        return BasisUIDevReplayRecordCancelled;
    }

    NSString *textVal = nil;
    if (event->kind == BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT) {
        textVal = basisUIStringFromReplayEventText(event);
    }

    BasisUIDevReplayEntry *entry = [[BasisUIDevReplayEntry alloc] initWithEvent:event
                                                                       viewKind:viewKind
                                                                      a11yLabel:safeLabel
                                                                      textValue:textVal];

    BasisUIDevReplayEntry *last = _entries.lastObject;
    if (last != nil && !last.isCanvasPointer &&
        [last targetsSameViewAsViewId:event->view_id viewKind:viewKind a11yLabel:safeLabel]) {
        BOOL canCoalesce = NO;
        switch (event->kind) {
            case BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT:
            case BASIS_UI_UPLINK_SCROLL_CHANGED:
            case BASIS_UI_UPLINK_TEXT_INPUT_FOCUS:
                canCoalesce = (last.eventKind == event->kind);
                break;
            case BASIS_UI_UPLINK_NAV_TRANSACTION:
                canCoalesce = (last.eventKind == BASIS_UI_UPLINK_NAV_TRANSACTION &&
                               last.event.nav_tx_id == event->nav_tx_id &&
                               last.event.nav_tx_phase == BASIS_UI_NAV_TX_PROGRESS &&
                               event->nav_tx_phase == BASIS_UI_NAV_TX_PROGRESS);
                break;
            case BASIS_UI_UPLINK_PRESS:
            case BASIS_UI_UPLINK_POINTER_DOWN:
            case BASIS_UI_UPLINK_POINTER_UP:
            case BASIS_UI_UPLINK_POINTER_CANCEL:
            case BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT:
            case BASIS_UI_UPLINK_CANVAS_A11Y_ACTION:
            case BASIS_UI_UPLINK_IMAGE_LOADED:
            case BASIS_UI_UPLINK_IMAGE_FAILED:
            case BASIS_UI_UPLINK_ENVIRONMENT_CHANGED:
            case BASIS_UI_UPLINK_CANVAS_BACKING_LOST:
                canCoalesce = NO;
                break;
        }
        if (canCoalesce) {
            _entries[_entries.count - 1U] = entry;
            return BasisUIDevReplayRecordCoalesced;
        }
    }

    [self appendEntryBounded:entry];
    return BasisUIDevReplayRecordAppended;
}

- (BasisUIDevReplayRecordOutcome)recordCanvasPointerForViewId:(int32_t)viewId
                                                     viewKind:(basis_ui_view_kind_t)viewKind
                                                    a11yLabel:(NSString * _Nullable)a11yLabel
                                                    pointerId:(int32_t)pointerId
                                                         kind:(int32_t)kind
                                                            x:(double)x
                                                            y:(double)y {
    NSString *safeLabel = a11yLabel ?: @"";
    BasisUIDevReplayEntry *entry =
        [[BasisUIDevReplayEntry alloc] initWithCanvasPointerViewId:viewId
                                                          viewKind:viewKind
                                                         a11yLabel:safeLabel
                                                         pointerId:pointerId
                                                              kind:kind
                                                                 x:x
                                                                 y:y];
    BasisUIDevReplayEntry *last = _entries.lastObject;
    if (last != nil &&
        last.isCanvasPointer &&
        kind == BASIS_UI_CANVAS_POINTER_MOVE &&
        last.canvasPointerKind == BASIS_UI_CANVAS_POINTER_MOVE &&
        last.canvasPointerId == pointerId &&
        [last targetsSameViewAsViewId:viewId viewKind:viewKind a11yLabel:safeLabel]) {
        _entries[_entries.count - 1U] = entry;
        return BasisUIDevReplayRecordCoalesced;
    }
    [self appendEntryBounded:entry];
    return BasisUIDevReplayRecordAppended;
}

- (void)clear {
    [_entries removeAllObjects];
    _droppedCount = 0U;
    [self resetLastReplayStats];
}

- (void)resetLastReplayStats {
    _lastReplayedCount = 0U;
    _lastSkippedCount = 0U;
    _lastFallbackMatchCount = 0U;
}

- (NSUInteger)replayIntoHost:(BasisUIHost *)host instance:(int32_t)instance {
    [self resetLastReplayStats];
    if (host == nil || instance <= 0 || _entries.count == 0U) {
        return 0U;
    }
    NSArray<BasisUIDevReplayEntry *> *snapshot = [_entries copy];
    BOOL prevReplaying = host.replaying;
    host.replaying = YES;
    @try {
        for (BasisUIDevReplayEntry *entry in snapshot) {
            BasisUINodeView *target = [host viewForId:entry.viewId];
            if (!basisUINodeMatchesExact(target, entry)) {
                BasisUINodeView *fallback = basisUIFindFallbackNode(host, entry);
                if (fallback != nil) {
                    target = fallback;
                    _lastFallbackMatchCount += 1U;
                } else {
                    _lastSkippedCount += 1U;
                    continue;
                }
            }
            int32_t targetId = target.viewId;

            if (entry.isCanvasPointer) {
                int32_t flags = [host dispatchCanvasPointerForViewId:targetId
                                                           pointerId:entry.canvasPointerId
                                                                kind:entry.canvasPointerKind
                                                               point:CGPointMake(
                                                                         (CGFloat)entry.canvasX,
                                                                         (CGFloat)entry.canvasY)
                                                            instance:instance];
                if (flags >= 0) {
                    (void)[host tickInstance:instance];
                    _lastReplayedCount += 1U;
                } else {
                    _lastSkippedCount += 1U;
                }
                continue;
            }

            basis_ui_uplink_event_t ev = entry.event;
            int32_t enqOk = 0;
            BOOL isScroll = NO;
            CGPoint scrollOffset = CGPointZero;
            switch (entry.eventKind) {
                case BASIS_UI_UPLINK_PRESS:
                    enqOk = [host enqueuePressForViewId:targetId instance:instance];
                    break;
                case BASIS_UI_UPLINK_POINTER_DOWN:
                case BASIS_UI_UPLINK_POINTER_UP:
                case BASIS_UI_UPLINK_POINTER_CANCEL:
                    enqOk = [host enqueuePointerKind:entry.eventKind
                                              viewId:targetId
                                               point:CGPointMake((CGFloat)ev.x, (CGFloat)ev.y)
                                            instance:instance];
                    break;
                case BASIS_UI_UPLINK_SCROLL_CHANGED:
                    isScroll = YES;
                    scrollOffset = CGPointMake((CGFloat)ev.offset_x, (CGFloat)ev.offset_y);
                    enqOk = [host enqueueScrollForViewId:targetId
                                                 offsetX:ev.offset_x
                                                 offsetY:ev.offset_y
                                               viewportW:ev.viewport_w
                                               viewportH:ev.viewport_h
                                                dragging:(ev.scroll_flags &
                                                          BASIS_UI_SCROLL_EVENT_FLAG_DRAGGING) != 0
                                            decelerating:(ev.scroll_flags &
                                                          BASIS_UI_SCROLL_EVENT_FLAG_DECELERATING) != 0
                                                instance:instance];
                    break;
                case BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT: {
                    int32_t nextVersion = 1;
                    BasisUITextInputNodeView *inputNode =
                        [target isKindOfClass:[BasisUITextInputNodeView class]]
                            ? (BasisUITextInputNodeView *)target
                            : nil;
                    if (inputNode != nil) {
                        nextVersion = (inputNode.localVersion < INT32_MAX)
                                          ? (inputNode.localVersion + 1)
                                          : INT32_MAX;
                    }
                    NSString *txt = entry.textValue ?: @"";
                    int32_t txtLen = (int32_t)txt.length;
                    int32_t selStart = ev.sel_start;
                    int32_t selEnd = ev.sel_end;
                    if (selStart < 0) {
                        selStart = 0;
                    }
                    if (selStart > txtLen) {
                        selStart = txtLen;
                    }
                    if (selEnd < selStart) {
                        selEnd = selStart;
                    }
                    if (selEnd > txtLen) {
                        selEnd = txtLen;
                    }
                    enqOk = [host enqueueTextInputSnapshotForViewId:targetId
                                                            version:nextVersion
                                                               text:txt
                                                           selStart:selStart
                                                             selEnd:selEnd
                                                        markedStart:ev.marked_start
                                                          markedEnd:ev.marked_end
                                                            focused:(ev.focused != 0)
                                                           instance:instance];
                    if (enqOk == 1 && inputNode != nil) {
                        [inputNode applyReplayTextSnapshotWithVersion:nextVersion
                                                                 text:txt
                                                             selStart:selStart
                                                               selEnd:selEnd
                                                          markedStart:ev.marked_start
                                                            markedEnd:ev.marked_end
                                                              focused:(ev.focused != 0)];
                    }
                    break;
                }
                case BASIS_UI_UPLINK_TEXT_INPUT_FOCUS:
                    enqOk = [host enqueueTextInputFocusForViewId:targetId
                                                         focused:(ev.focused != 0)
                                                        instance:instance];
                    break;
                case BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT:
                    enqOk = [host enqueueTextInputSubmitForViewId:targetId instance:instance];
                    break;
                case BASIS_UI_UPLINK_NAV_TRANSACTION:
                    enqOk = [host enqueueNavTransactionForViewId:targetId
                                                           phase:ev.nav_tx_phase
                                                   transactionId:ev.nav_tx_id
                                                        progress:ev.nav_tx_progress
                                                        instance:instance];
                    break;
                case BASIS_UI_UPLINK_CANVAS_A11Y_ACTION:
                    enqOk = [host enqueueCanvasA11yActionForViewId:targetId
                                                            action:ev.canvas_a11y_action
                                                            itemId:ev.canvas_a11y_item_id
                                                          instance:instance];
                    break;
                case BASIS_UI_UPLINK_IMAGE_LOADED:
                case BASIS_UI_UPLINK_IMAGE_FAILED:
                case BASIS_UI_UPLINK_ENVIRONMENT_CHANGED:
                case BASIS_UI_UPLINK_CANVAS_BACKING_LOST:
                    enqOk = 0;
                    break;
            }
            if (enqOk == 1) {
                (void)[host tickInstance:instance];
                if (isScroll) {
                    BasisUINodeView *after = [host viewForId:targetId];
                    if ([after isKindOfClass:[BasisUIScrollView class]]) {
                        [(BasisUIScrollView *)after applyReplayScrollOffset:scrollOffset];
                    }
                }
                _lastReplayedCount += 1U;
            } else {
                _lastSkippedCount += 1U;
            }
        }
    } @finally {
        host.replaying = prevReplaying;
    }
    return _lastReplayedCount;
}

@end

#endif /* TARGET_OS_SIMULATOR */
