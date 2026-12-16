#import "BasisUIHost.h"

#include <inttypes.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

void BasisUIEnsureMoonBitInit(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        moonbit_init();
    });
}

static NSString *stringFromUTF16LE(const uint8_t *bytes, int32_t units) {
    if (bytes == NULL || units <= 0) {
        return @"";
    }
    uint16_t stackBuf[128];
    uint16_t *buf = (units <= 128) ? stackBuf : (uint16_t *)malloc((size_t)units * sizeof(uint16_t));
    if (buf == NULL) {
        return @"";
    }
    for (int32_t i = 0; i < units; i++) {
        buf[i] = basis_ui_wire_read_u16_le(bytes + (size_t)i * 2U);
    }
    NSString *str = [[NSString alloc] initWithCharacters:buf length:(NSUInteger)units];
    if (buf != stackBuf) {
        free(buf);
    }
    return str ?: @"";
}

static BOOL pushI32(int32_t **arr, size_t *len, size_t *cap, int32_t val) {
    if (*len == *cap) {
        size_t nextCap = (*cap == 0U) ? 8U : (*cap * 2U);
        int32_t *next = (int32_t *)malloc(nextCap * sizeof(int32_t));
        if (next == NULL) {
            return NO;
        }
        if (*len > 0U && *arr != NULL) {
            memcpy(next, *arr, (*len) * sizeof(int32_t));
        }
        free(*arr);
        *arr = next;
        *cap = nextCap;
    }
    (*arr)[(*len)++] = val;
    return YES;
}

static void appendFixed2(NSMutableString *out, double value) {
    double safe = isfinite(value) ? value : 0.0;
    long long scaled = llround(safe * 100.0);
    BOOL neg = scaled < 0;
    unsigned long long absVal =
        neg ? (unsigned long long)(-scaled) : (unsigned long long)scaled;
    unsigned long long whole = absVal / 100ULL;
    unsigned int frac = (unsigned int)(absVal % 100ULL);
    if (neg) {
        [out appendString:@"-"];
    }
    [out appendFormat:@"%llu.%02u", whole, frac];
}

static void appendRGBAHex(NSMutableString *out, uint32_t rgba) {
    [out appendFormat:@"\"#%08" PRIx32 "\"", rgba];
}

static void appendJSONString(NSMutableString *out, NSString *str) {
    [out appendString:@"\""];
    NSString *s = str ?: @"";
    NSUInteger len = s.length;
    for (NSUInteger i = 0; i < len; i++) {
        unichar c = [s characterAtIndex:i];
        switch (c) {
            case '"':
                [out appendString:@"\\\""];
                break;
            case '\\':
                [out appendString:@"\\\\"];
                break;
            case '\n':
                [out appendString:@"\\n"];
                break;
            case '\r':
                [out appendString:@"\\r"];
                break;
            case '\t':
                [out appendString:@"\\t"];
                break;
            default:
                if (c < 0x20) {
                    [out appendFormat:@"\\u%04x", (unsigned int)c];
                } else {
                    [out appendFormat:@"%C", c];
                }
                break;
        }
    }
    [out appendString:@"\""];
}

@interface BasisUIHost () {
    basis_text_pool_t _pool;
    BOOL _poolInitialized;
    BOOL _inDraw;
    int32_t _nextEventSeq;
    NSMutableDictionary<NSNumber *, BasisUINodeView *> *_viewsById;
}

@property (nonatomic, assign, readwrite) int32_t lastSeq;
@property (nonatomic, assign, readwrite) int32_t cfAllocCount;
@property (nonatomic, assign, readwrite) int32_t cfReleaseCount;
@property (nonatomic, assign, readwrite) int32_t coreTextMeasureCount;
@property (nonatomic, assign, readwrite) int32_t coreTextDrawCount;
@property (nonatomic, assign, readwrite) int32_t reShapeDuringDrawCount;
@property (nonatomic, assign, readwrite) int32_t acceptedFrames;
@property (nonatomic, assign, readwrite) int32_t rejectedFrames;
@property (nonatomic, assign, readwrite) int32_t lastFrameOps;

- (BasisUiMeasureResult)handleMeasureUTF16:(const uint16_t *)utf16
                                    length:(int32_t)utf16Len
                                  fontSize:(double)fontSize
                               hasMaxWidth:(int32_t)hasMaxWidth
                                  maxWidth:(double)maxWidth;
- (void)handleReleaseLayoutId:(int32_t)shapedTextId;
- (void)handlePhysicalDestroyId:(int32_t)shapedTextId nativeObj:(void *)nativeObj;

@end

static void basisUIPoolDestroyFn(void *destroyCtx, int32_t shapedTextId, void *nativeObj) {
    BasisUIHost *host = (__bridge BasisUIHost *)destroyCtx;
    [host handlePhysicalDestroyId:shapedTextId nativeObj:nativeObj];
}

static BasisUiMeasureResult basisUIMeasureCB(
    void *ctx,
    const uint16_t *utf16,
    int32_t utf16Len,
    double fontSize,
    int32_t hasMaxWidth,
    double maxWidth) {
    BasisUIHost *host = (__bridge BasisUIHost *)ctx;
    return [host handleMeasureUTF16:utf16
                             length:utf16Len
                           fontSize:fontSize
                        hasMaxWidth:hasMaxWidth
                           maxWidth:maxWidth];
}

static void basisUIReleaseCB(void *ctx, int32_t shapedTextId) {
    BasisUIHost *host = (__bridge BasisUIHost *)ctx;
    [host handleReleaseLayoutId:shapedTextId];
}

static int32_t basisUISubmitCB(void *ctx, const uint8_t *frame, int32_t frameLen) {
    BasisUIHost *host = (__bridge BasisUIHost *)ctx;
    return [host submitFrameBytes:frame length:frameLen];
}

@implementation BasisUIHost

- (instancetype)initWithHostGen:(int32_t)hostGen
                    poolStartId:(int32_t)poolStartId
              rootContainerView:(UIView *)rootContainerView {
    self = [super init];
    if (self != nil) {
        BasisUIEnsureMoonBitInit();
        _hostGen = hostGen;
        _lastSeq = 0;
        _nextEventSeq = 1;
        _rootContainerView = rootContainerView;
        _viewsById = [NSMutableDictionary dictionary];
        int32_t rc = basis_text_pool_init(
            &_pool, poolStartId, basisUIPoolDestroyFn, (__bridge void *)self);
        _poolInitialized = (rc == BASIS_TEXT_POOL_OK);
    }
    return self;
}

- (void)dealloc {
    [self deinitPool];
}

- (basis_text_pool_t *)textPool {
    return &_pool;
}

- (BasisUiCallbacks)callbacks {
    BasisUiCallbacks cb;
    cb.context = (__bridge void *)self;
    cb.measure = basisUIMeasureCB;
    cb.release = basisUIReleaseCB;
    cb.submit = basisUISubmitCB;
    return cb;
}

- (BOOL)isPoolClean {
    return _poolInitialized && basis_text_pool_is_clean(&_pool) == 1;
}

- (BOOL)isShapedTextIdLive:(int32_t)shapedTextId {
    return _poolInitialized && basis_text_pool_is_live(&_pool, shapedTextId) == 1;
}

- (BOOL)getHolderCounts:(basis_text_holder_counts_t *)outCounts forShapedTextId:(int32_t)shapedTextId {
    return _poolInitialized && basis_text_pool_get_holders(&_pool, shapedTextId, outCounts) == 1;
}

- (int32_t)acquireDrawTicket:(basis_draw_flight_ticket_t *)outTicket
                      forIds:(const int32_t *)ids
                       count:(size_t)count {
    if (!_poolInitialized) {
        return BASIS_TEXT_POOL_ERR_INVALID_ARG;
    }
    return basis_text_pool_acquire_draw_ticket(&_pool, ids, count, outTicket);
}

- (int32_t)finishDrawTicket:(basis_draw_flight_ticket_t *)ticket {
    if (!_poolInitialized) {
        return BASIS_TEXT_POOL_ERR_INVALID_ARG;
    }
    return basis_text_pool_finish_draw_ticket(&_pool, ticket);
}

- (int32_t)statForInstance:(int32_t)instance field:(int32_t)field {
    return basis_ui_stat(instance, field);
}

- (NSUInteger)activeViewCount {
    return _viewsById.count;
}

- (void)handlePhysicalDestroyId:(int32_t)shapedTextId nativeObj:(void *)nativeObj {
    (void)shapedTextId;
    BasisUICoreTextParagraph *para = (BasisUICoreTextParagraph *)nativeObj;
    if (para != NULL) {
        BasisUICoreTextParagraphDestroy(para);
    }
    self.cfReleaseCount += 1;
}

- (BasisUiMeasureResult)handleMeasureUTF16:(const uint16_t *)utf16
                                    length:(int32_t)utf16Len
                                  fontSize:(double)fontSize
                               hasMaxWidth:(int32_t)hasMaxWidth
                                  maxWidth:(double)maxWidth {
    BasisUiMeasureResult res = {0};
    if (!_poolInitialized || utf16Len < 0 || !isfinite(fontSize) || fontSize <= 0.0) {
        return res;
    }
    if (_inDraw) {
        self.reShapeDuringDrawCount += 1;
    }

    BasisUICoreTextParagraph *para = BasisUICoreTextParagraphCreate(
        utf16, utf16Len, fontSize, hasMaxWidth != 0, maxWidth);
    if (para == NULL) {
        return res;
    }

    int32_t shapedId = basis_text_pool_alloc(&_pool, para);
    if (shapedId <= 0) {
        BasisUICoreTextParagraphDestroy(para);
        return res;
    }

    self.cfAllocCount += 1;
    self.coreTextMeasureCount += 1;

    res.id = shapedId;
    if (self.deterministicMeasure) {
        // Still allocates and renders the real CoreText paragraph above, while
        // supplying deterministic metrics for exact cross-host golden reconciliation.
        double rawW = (double)utf16Len * fontSize * 0.5;
        double lineH = fontSize * 1.25;
        double w = rawW;
        int32_t lines = 1;
        if (hasMaxWidth != 0 && maxWidth > 0.0 && rawW > maxWidth) {
            int32_t n = (int32_t)ceil(rawW / maxWidth);
            if (n < 1) {
                n = 1;
            }
            w = maxWidth;
            lines = n;
        }
        res.width = w;
        res.height = lineH * (double)lines;
        res.first_baseline = fontSize;
        res.last_baseline = fontSize + lineH * (double)(lines - 1);
        res.line_count = lines;
    } else {
        res.width = para->width;
        res.height = para->height;
        res.first_baseline = para->firstBaseline;
        res.last_baseline = para->lastBaseline;
        res.line_count = para->lineCount;
    }
    return res;
}

- (void)handleReleaseLayoutId:(int32_t)shapedTextId {
    if (!_poolInitialized) {
        return;
    }
    (void)basis_text_pool_release_layout(&_pool, shapedTextId);
}

- (int32_t)submitFrameBytes:(const uint8_t *)frame length:(int32_t)frameLen {
    if (!_poolInitialized || frame == NULL || frameLen < 0) {
        return 0;
    }
    basis_ui_frame_header_t hdr;
    if (basis_ui_wire_validate_frame(frame, (size_t)frameLen, &hdr) != BASIS_UI_WIRE_OK) {
        return 0;
    }
    if (hdr.host_gen != self.hostGen || hdr.frame_seq <= self.lastSeq) {
        return 0;
    }
    BOOL isFullSync = (hdr.flags & BASIS_UI_FLAG_FULL_SYNC) != 0;
    if (!isFullSync && hdr.base_seq != self.lastSeq) {
        return 0;
    }

    // Phase A: Stage all candidate ShapedTextIds before rejection or view mutation.
    int32_t *staged = NULL;
    size_t stagedCount = 0U;
    size_t stagedCap = 0U;
    basis_ui_wire_cursor_t cur;
    if (basis_ui_wire_cursor_init(&cur, frame, (size_t)frameLen) != BASIS_UI_WIRE_OK) {
        return 0;
    }
    basis_ui_downlink_op_t op;
    int32_t step = 0;
    while ((step = basis_ui_wire_next_op(&cur, &op)) == 1) {
        if (op.opcode == BASIS_UI_OP_SET_SHAPED_TEXT && op.shaped_text_id > 0) {
            if (basis_text_pool_stage_candidate(&_pool, op.shaped_text_id) != BASIS_TEXT_POOL_OK) {
                for (size_t i = 0; i < stagedCount; i++) {
                    (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
                }
                free(staged);
                return 0;
            }
            if (!pushI32(&staged, &stagedCount, &stagedCap, op.shaped_text_id)) {
                (void)basis_text_pool_cancel_candidate(&_pool, op.shaped_text_id);
                for (size_t i = 0; i < stagedCount; i++) {
                    (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
                }
                free(staged);
                return 0;
            }
        }
    }
    if (step != 0) {
        for (size_t i = 0; i < stagedCount; i++) {
            (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
        }
        free(staged);
        return 0;
    }

    // Phase B: Host rejection point — cancels candidate_held, preserves live UIViews & view_or_scene_held.
    if (self.rejectNextFrame) {
        self.rejectNextFrame = NO;
        self.rejectedFrames += 1;
        for (size_t i = 0; i < stagedCount; i++) {
            (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
        }
        free(staged);
        return 0;
    }

    // Phase C: Apply mutations in strict acquire-before-retire order.
    int32_t *retired = NULL;
    size_t retiredCount = 0U;
    size_t retiredCap = 0U;

    if (isFullSync) {
        for (NSNumber *key in _viewsById) {
            BasisUINodeView *existing = _viewsById[key];
            if ([existing isKindOfClass:[BasisUITextView class]]) {
                BasisUITextView *tv = (BasisUITextView *)existing;
                if (tv.hasShapedText && tv.shapedTextId > 0) {
                    (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                }
            }
            [existing removeFromSuperview];
        }
        [_viewsById removeAllObjects];
        while (self.rootContainerView.subviews.count > 0U) {
            [self.rootContainerView.subviews.lastObject removeFromSuperview];
        }
    }

    (void)basis_ui_wire_cursor_init(&cur, frame, (size_t)frameLen);
    while (basis_ui_wire_next_op(&cur, &op) == 1) {
        switch (op.opcode) {
            case BASIS_UI_OP_CREATE_VIEW: {
                NSNumber *key = @(op.view_id);
                BasisUINodeView *existing = _viewsById[key];
                if (existing != nil) {
                    if ([existing isKindOfClass:[BasisUITextView class]]) {
                        BasisUITextView *tv = (BasisUITextView *)existing;
                        if (tv.hasShapedText && tv.shapedTextId > 0) {
                            (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                        }
                    }
                    [existing removeFromSuperview];
                }
                BasisUINodeView *created = BasisUICreateViewForKind(op.view_id, op.view_kind, self);
                _viewsById[key] = created;
                break;
            }
            case BASIS_UI_OP_INSERT_CHILD: {
                UIView *parent =
                    (op.parent_id == 0) ? self.rootContainerView : _viewsById[@(op.parent_id)];
                BasisUINodeView *child = _viewsById[@(op.child_id)];
                if (parent != nil && child != nil) {
                    if (child.superview == parent) {
                        [child removeFromSuperview];
                    }
                    NSInteger idx = (NSInteger)op.index;
                    NSInteger maxIdx = (NSInteger)parent.subviews.count;
                    if (idx < 0) {
                        idx = 0;
                    } else if (idx > maxIdx) {
                        idx = maxIdx;
                    }
                    [parent insertSubview:child atIndex:idx];
                    child.parentViewId = op.parent_id;
                }
                break;
            }
            case BASIS_UI_OP_REMOVE_CHILD: {
                UIView *parent =
                    (op.parent_id == 0) ? self.rootContainerView : _viewsById[@(op.parent_id)];
                BasisUINodeView *child = _viewsById[@(op.child_id)];
                if (child != nil) {
                    if (parent == nil || child.superview == parent) {
                        [child removeFromSuperview];
                    }
                    if (child.parentViewId == op.parent_id) {
                        child.parentViewId = -1;
                    }
                }
                break;
            }
            case BASIS_UI_OP_REORDER_CHILDREN: {
                UIView *parent =
                    (op.parent_id == 0) ? self.rootContainerView : _viewsById[@(op.parent_id)];
                if (parent != nil) {
                    NSMutableSet<NSNumber *> *orderedIds =
                        [NSMutableSet setWithCapacity:(NSUInteger)op.child_count];
                    for (int32_t i = 0; i < op.child_count; i++) {
                        int32_t cid = basis_ui_wire_read_i32_le(op.child_ids_le + (size_t)i * 4U);
                        [orderedIds addObject:@(cid)];
                    }
                    for (UIView *sub in [parent.subviews copy]) {
                        if ([sub isKindOfClass:[BasisUINodeView class]]) {
                            BasisUINodeView *node = (BasisUINodeView *)sub;
                            if (![orderedIds containsObject:@(node.viewId)]) {
                                [node removeFromSuperview];
                                if (node.parentViewId == op.parent_id) {
                                    node.parentViewId = -1;
                                }
                            }
                        }
                    }
                    for (int32_t i = 0; i < op.child_count; i++) {
                        int32_t cid = basis_ui_wire_read_i32_le(op.child_ids_le + (size_t)i * 4U);
                        BasisUINodeView *child = _viewsById[@(cid)];
                        if (child != nil) {
                            NSInteger targetIdx = (NSInteger)i;
                            if (child.superview == parent) {
                                NSInteger maxIdx = (NSInteger)parent.subviews.count - 1;
                                if (targetIdx > maxIdx) {
                                    targetIdx = maxIdx;
                                }
                            } else if (targetIdx > (NSInteger)parent.subviews.count) {
                                targetIdx = (NSInteger)parent.subviews.count;
                            }
                            [parent insertSubview:child atIndex:targetIdx];
                            child.parentViewId = op.parent_id;
                        }
                    }
                }
                break;
            }
            case BASIS_UI_OP_SET_LAYOUT_FRAME: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if (view != nil) {
                    view.frame = CGRectMake(
                        (CGFloat)op.x, (CGFloat)op.y, (CGFloat)op.width, (CGFloat)op.height);
                }
                break;
            }
            case BASIS_UI_OP_SET_BOX_STYLE: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if (view != nil) {
                    NSString *label = stringFromUTF16LE(op.utf16le_bytes, op.utf16_units);
                    [view applyBoxStyleWithBgRGBA:op.bg_rgba
                                       borderRGBA:op.border_rgba
                                      borderWidth:op.border_width
                                     cornerRadius:op.corner_radius
                                          opacity:op.opacity
                                         a11yRole:op.a11y_role
                                        a11yLabel:label];
                }
                break;
            }
            case BASIS_UI_OP_SET_SHAPED_TEXT: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUITextView class]]) {
                    BasisUITextView *tv = (BasisUITextView *)view;
                    // Acquire new ID BEFORE queuing old ID for retirement (A -> B -> A safety).
                    if (op.shaped_text_id > 0) {
                        (void)basis_text_pool_view_acquire(&_pool, op.shaped_text_id);
                    }
                    if (tv.hasShapedText && tv.shapedTextId > 0) {
                        (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                    }
                    NSString *text = stringFromUTF16LE(op.utf16le_bytes, op.utf16_units);
                    [tv applyShapedTextId:op.shaped_text_id
                                 textRGBA:op.text_rgba
                                 fontSize:op.font_size
                                     text:text];
                }
                break;
            }
            case BASIS_UI_OP_SET_IMAGE: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUIImageView class]]) {
                    BasisUIImageView *iv = (BasisUIImageView *)view;
                    NSString *source = stringFromUTF16LE(op.utf16le_bytes, op.utf16_units);
                    [iv applyImageRequestId:op.request_id tintRGBA:op.tint_rgba source:source];
                }
                break;
            }
            case BASIS_UI_OP_SET_SCROLL_PROPS:
            case BASIS_UI_OP_SET_TEXT_INPUT_PROPS:
                break;
            case BASIS_UI_OP_DESTROY_VIEW: {
                NSNumber *key = @(op.view_id);
                BasisUINodeView *view = _viewsById[key];
                if (view != nil) {
                    if ([view isKindOfClass:[BasisUITextView class]]) {
                        BasisUITextView *tv = (BasisUITextView *)view;
                        if (tv.hasShapedText && tv.shapedTextId > 0) {
                            (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                        }
                    }
                    [view removeFromSuperview];
                    [_viewsById removeObjectForKey:key];
                }
                break;
            }
        }
    }

    // Phase D: Retire old view handles, then release candidate_held.
    for (size_t i = 0; i < retiredCount; i++) {
        (void)basis_text_pool_view_retire(&_pool, retired[i]);
    }
    free(retired);

    for (size_t i = 0; i < stagedCount; i++) {
        (void)basis_text_pool_end_candidate(&_pool, staged[i]);
    }
    free(staged);

    self.lastSeq = hdr.frame_seq;
    self.acceptedFrames += 1;
    self.lastFrameOps = hdr.op_count;
    return 1;
}

- (void)destroyAllViews {
    int32_t *toRetire = NULL;
    size_t retireCount = 0U;
    size_t retireCap = 0U;
    for (NSNumber *key in _viewsById) {
        BasisUINodeView *view = _viewsById[key];
        if ([view isKindOfClass:[BasisUITextView class]]) {
            BasisUITextView *tv = (BasisUITextView *)view;
            if (tv.hasShapedText && tv.shapedTextId > 0) {
                (void)pushI32(&toRetire, &retireCount, &retireCap, tv.shapedTextId);
            }
        }
        [view removeFromSuperview];
    }
    [_viewsById removeAllObjects];
    while (self.rootContainerView.subviews.count > 0U) {
        [self.rootContainerView.subviews.lastObject removeFromSuperview];
    }
    if (_poolInitialized) {
        for (size_t i = 0; i < retireCount; i++) {
            (void)basis_text_pool_view_retire(&_pool, toRetire[i]);
        }
    }
    free(toRetire);
}

- (size_t)deinitPool {
    [self destroyAllViews];
    if (!_poolInitialized) {
        return 0U;
    }
    _poolInitialized = NO;
    return basis_text_pool_deinit(&_pool);
}

- (int32_t)tickInstance:(int32_t)instance {
    basis_ui_install([self callbacks]);
    int32_t ok = basis_ui_flush(instance);
    BasisUiCallbacks empty = {0};
    basis_ui_install(empty);
    return ok;
}

- (int32_t)reconnectInstance:(int32_t)instance
                  newHostGen:(int32_t)newHostGen
                        size:(CGSize)size
                       scale:(double)scale
                    darkMode:(BOOL)darkMode
                    safeArea:(UIEdgeInsets)safeArea {
    [self destroyAllViews];
    basis_ui_install([self callbacks]);
    int32_t ok = basis_ui_reconnect(
        instance,
        newHostGen,
        (double)size.width,
        (double)size.height,
        scale,
        darkMode ? 1 : 0,
        (double)safeArea.top,
        (double)safeArea.left,
        (double)safeArea.bottom,
        (double)safeArea.right);
    BasisUiCallbacks empty = {0};
    basis_ui_install(empty);
    return ok;
}

- (int32_t)disposeInstance:(int32_t)instance {
    [self destroyAllViews];
    basis_ui_install([self callbacks]);
    int32_t ok = basis_ui_dispose(instance);
    BasisUiCallbacks empty = {0};
    basis_ui_install(empty);
    if (self.activeInstance == instance) {
        self.activeInstance = 0;
    }
    return ok;
}

- (nullable BasisUINodeView *)viewForId:(int32_t)viewId {
    if (viewId <= 0) {
        return nil;
    }
    return _viewsById[@(viewId)];
}

- (nullable BasisUINodeView *)viewWithAccessibilityLabel:(NSString *)label {
    BasisUINodeView *best = nil;
    for (NSNumber *key in _viewsById) {
        BasisUINodeView *v = _viewsById[key];
        if ([v.accessibilityLabel isEqualToString:label]) {
            if (best == nil || v.viewId < best.viewId) {
                best = v;
            }
        }
    }
    return best;
}

- (int32_t)enqueueEvent:(const basis_ui_uplink_event_t *)event forInstance:(int32_t)instance {
    if (event == NULL || instance <= 0) {
        return 0;
    }
    uint8_t wire[96];
    size_t wireLen = 0U;
    if (basis_ui_wire_encode_event(event, wire, sizeof(wire), &wireLen) != BASIS_UI_WIRE_OK) {
        return 0;
    }
    moonbit_bytes_t bytes = moonbit_make_bytes_raw((int32_t)wireLen);
    memcpy(bytes, wire, wireLen);
    int32_t ok = basis_ui_enqueue_event(instance, bytes, (int32_t)wireLen);
    moonbit_decref(bytes);
    return ok;
}

- (int32_t)enqueuePressForViewId:(int32_t)viewId instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = _nextEventSeq++;
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_PRESS;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueuePointerKind:(basis_ui_uplink_kind_t)kind
                       viewId:(int32_t)viewId
                        point:(CGPoint)point
                     instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = _nextEventSeq++;
    ev.view_id = viewId;
    ev.kind = kind;
    ev.x = (double)point.x;
    ev.y = (double)point.y;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueImageLoadedForViewId:(int32_t)viewId
                             requestId:(int32_t)requestId
                                 width:(double)width
                                height:(double)height
                              instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = _nextEventSeq++;
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_IMAGE_LOADED;
    ev.request_id = requestId;
    ev.width = width;
    ev.height = height;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueImageFailedForViewId:(int32_t)viewId
                             requestId:(int32_t)requestId
                              instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = _nextEventSeq++;
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_IMAGE_FAILED;
    ev.request_id = requestId;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueEnvironmentDarkMode:(BOOL)darkMode
                                 size:(CGSize)size
                                scale:(double)scale
                             safeArea:(UIEdgeInsets)safeArea
                             instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = _nextEventSeq++;
    ev.view_id = 0;
    ev.kind = BASIS_UI_UPLINK_ENVIRONMENT_CHANGED;
    ev.dark_mode = darkMode ? 1 : 0;
    ev.width = (double)size.width;
    ev.height = (double)size.height;
    ev.scale = scale;
    ev.safe_top = (double)safeArea.top;
    ev.safe_left = (double)safeArea.left;
    ev.safe_bottom = (double)safeArea.bottom;
    ev.safe_right = (double)safeArea.right;
    return [self enqueueEvent:&ev forInstance:instance];
}

#pragma mark - BasisUIHostSink

- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  bounds:(CGRect)bounds
                   color:(UIColor *)color
                centered:(BOOL)centered {
    if (!_poolInitialized || shapedTextId <= 0 || context == NULL) {
        return NO;
    }
    if (basis_text_pool_begin_draw_flight(&_pool, shapedTextId) != BASIS_TEXT_POOL_OK) {
        return NO;
    }
    BOOL drew = NO;
    BasisUICoreTextParagraph *para =
        (BasisUICoreTextParagraph *)basis_text_pool_get(&_pool, shapedTextId);
    if (para != NULL) {
        CGPoint origin = CGPointZero;
        if (centered) {
            CGFloat dx = floor((bounds.size.width - (CGFloat)para->width) / 2.0);
            CGFloat dy = floor((bounds.size.height - (CGFloat)para->height) / 2.0);
            origin.x = dx > 0.0 ? dx : 0.0;
            origin.y = dy > 0.0 ? dy : 0.0;
        }
        _inDraw = YES;
        BasisUICoreTextParagraphDraw(para, context, origin, color);
        _inDraw = NO;
        self.coreTextDrawCount += 1;
        drew = YES;
    }
    (void)basis_text_pool_end_draw_flight(&_pool, shapedTextId);
    return drew;
}

- (BOOL)dispatchPressForViewId:(int32_t)viewId {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueuePressForViewId:viewId instance:self.activeInstance];
    if (ok == 1 && self.autoFlushInteractiveEvents) {
        return [self tickInstance:self.activeInstance] == 1;
    }
    return ok == 1;
}

- (BOOL)dispatchPointerKind:(basis_ui_uplink_kind_t)kind
                     viewId:(int32_t)viewId
                      point:(CGPoint)point {
    if (self.activeInstance <= 0) {
        return NO;
    }
    return [self enqueuePointerKind:kind viewId:viewId point:point instance:self.activeInstance] == 1;
}

#pragma mark - Rendering & Golden Readback

- (void)renderTreeForCoreTextVerification {
    CGRect bounds = self.rootContainerView.bounds;
    if (bounds.size.width <= 0.0 || bounds.size.height <= 0.0) {
        bounds = CGRectMake(0.0, 0.0, 390.0, 844.0);
    }
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:bounds.size format:fmt];
    (void)[renderer imageWithActions:^(UIGraphicsImageRendererContext *rendererContext) {
        [self.rootContainerView.layer renderInContext:rendererContext.CGContext];
    }];
}

- (void)appendViewPreorder:(UIView *)parent
                      into:(NSMutableString *)out
                     first:(BOOL *)first {
    for (UIView *sub in parent.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *v = (BasisUINodeView *)sub;
        if (!*first) {
            [out appendString:@","];
        }
        *first = NO;

        [out appendFormat:@"{\"view_id\":%" PRId32 ",\"kind\":", v.viewId];
        appendJSONString(out, [NSString stringWithUTF8String:basis_ui_view_kind_name(v.viewKind)]);
        [out appendFormat:@",\"parent_id\":%" PRId32 ",\"children\":[", v.parentViewId];
        BOOL firstChild = YES;
        for (UIView *c in v.subviews) {
            if (![c isKindOfClass:[BasisUINodeView class]]) {
                continue;
            }
            BasisUINodeView *cv = (BasisUINodeView *)c;
            if (!firstChild) {
                [out appendString:@","];
            }
            firstChild = NO;
            [out appendFormat:@"%" PRId32, cv.viewId];
        }
        CGRect frame = v.frame;
        [out appendString:@"],\"frame\":{\"x\":"];
        appendFixed2(out, (double)frame.origin.x);
        [out appendString:@",\"y\":"];
        appendFixed2(out, (double)frame.origin.y);
        [out appendString:@",\"w\":"];
        appendFixed2(out, (double)frame.size.width);
        [out appendString:@",\"h\":"];
        appendFixed2(out, (double)frame.size.height);
        [out appendString:@"},\"bg\":"];
        appendRGBAHex(out, BasisUIRGBAFromUIColor(v.backgroundColor));
        [out appendString:@",\"border\":"];
        appendRGBAHex(out, BasisUIRGBAFromCGColor(v.layer.borderColor));
        [out appendString:@",\"border_w\":"];
        appendFixed2(out, (double)v.layer.borderWidth);
        [out appendString:@",\"radius\":"];
        appendFixed2(out, (double)v.layer.cornerRadius);
        [out appendString:@",\"opacity\":"];
        appendFixed2(out, (double)v.alpha);
        [out appendString:@",\"a11y_role\":"];
        appendJSONString(out, [NSString stringWithUTF8String:basis_ui_a11y_role_name(v.a11yRole)]);
        [out appendString:@",\"a11y_label\":"];
        appendJSONString(out, v.accessibilityLabel ?: @"");

        if ([v isKindOfClass:[BasisUITextView class]]) {
            BasisUITextView *tv = (BasisUITextView *)v;
            if (tv.hasShapedText) {
                [out appendFormat:@",\"has_shaped_text_id\":%s,\"text\":",
                                  (tv.shapedTextId > 0) ? "true" : "false"];
                appendJSONString(out, tv.renderedText ?: @"");
                [out appendString:@",\"text_rgba\":"];
                appendRGBAHex(out, tv.textRGBA);
                [out appendString:@",\"font_size\":"];
                appendFixed2(out, tv.fontSize);
            }
        }
        if ([v isKindOfClass:[BasisUIImageView class]]) {
            BasisUIImageView *iv = (BasisUIImageView *)v;
            [out appendString:@",\"image_source\":"];
            appendJSONString(out, iv.imageSource ?: @"");
            [out appendFormat:@",\"image_request_id\":%" PRId32 ",\"image_tint\":",
                              iv.imageRequestId];
            appendRGBAHex(out, iv.imageTintRGBA);
        }
        [out appendString:@"}"];

        [self appendViewPreorder:v into:out first:first];
    }
}

- (NSString *)goldenStepJSONForStepName:(NSString *)stepName
                               accepted:(BOOL)accepted
                      layoutSolvesDelta:(int32_t)layoutSolvesDelta
                      textMeasuresDelta:(int32_t)textMeasuresDelta
                               frameOps:(int32_t)frameOps
                staleImageEventsIgnored:(int32_t)staleImageEventsIgnored {
    NSMutableString *out = [NSMutableString stringWithCapacity:4096];
    [out appendString:@"{\"step_name\":"];
    appendJSONString(out, stepName);
    [out appendFormat:@",\"host_gen\":%" PRId32
                      @",\"accepted\":%s"
                      @",\"layout_solves_delta\":%" PRId32
                      @",\"text_measures_delta\":%" PRId32
                      @",\"frame_ops\":%" PRId32
                      @",\"active_views\":%lu"
                      @",\"active_text_pool_entries\":%zu"
                      @",\"pool_violations\":%" PRId32
                      @",\"stale_image_events_ignored\":%" PRId32
                      @",\"root_children\":[",
                      self.hostGen,
                      accepted ? "true" : "false",
                      layoutSolvesDelta,
                      textMeasuresDelta,
                      frameOps,
                      (unsigned long)_viewsById.count,
                      _pool.active_count,
                      _pool.violation_count,
                      staleImageEventsIgnored];
    BOOL firstRoot = YES;
    for (UIView *sub in self.rootContainerView.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *v = (BasisUINodeView *)sub;
        if (!firstRoot) {
            [out appendString:@","];
        }
        firstRoot = NO;
        [out appendFormat:@"%" PRId32, v.viewId];
    }
    [out appendString:@"],\"views\":["];
    BOOL firstView = YES;
    [self appendViewPreorder:self.rootContainerView into:out first:&firstView];
    [out appendString:@"]}"];
    return out;
}

@end

@interface BasisUIHostViewController ()
@property (nonatomic, strong, readwrite, nullable) BasisUIHost *uiHost;
@property (nonatomic, assign, readwrite) int32_t instanceId;
@property (nonatomic, assign, readwrite) BOOL mounted;
@property (nonatomic, assign) CGSize lastEnvSize;
@property (nonatomic, assign) UIEdgeInsets lastEnvSafeArea;
@property (nonatomic, assign) BOOL lastEnvDarkMode;
@end

@implementation BasisUIHostViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    if (@available(iOS 17.0, *)) {
        __weak typeof(self) weakSelf = self;
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class]]
                          withHandler:^(__kindof id<UITraitEnvironment> traitEnvironment,
                                        UITraitCollection *previousCollection) {
                              (void)traitEnvironment;
                              (void)previousCollection;
                              [weakSelf syncEnvironmentNow];
                          }];
    }
}

- (void)mountIfNeeded {
    if (self.mounted) {
        return;
    }
    CGSize size = self.view.bounds.size;
    if (size.width <= 0.0 || size.height <= 0.0) {
        return;
    }
    BasisUIEnsureMoonBitInit();
    double scale = (double)(self.view.window.screen.scale > 0.0 ? self.view.window.screen.scale : 2.0);
    BOOL dark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIEdgeInsets sa = self.view.safeAreaInsets;

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:self.view];
    host.autoFlushInteractiveEvents = YES;
    int32_t inst = basis_ui_mount(
        1,
        (double)size.width,
        (double)size.height,
        scale,
        dark ? 1 : 0,
        (double)sa.top,
        (double)sa.left,
        (double)sa.bottom,
        (double)sa.right);
    if (inst <= 0) {
        [host deinitPool];
        return;
    }
    host.activeInstance = inst;
    self.uiHost = host;
    self.instanceId = inst;
    self.mounted = YES;
    self.lastEnvSize = size;
    self.lastEnvSafeArea = sa;
    self.lastEnvDarkMode = dark;
    (void)[host tickInstance:inst];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.mounted) {
        [self mountIfNeeded];
    } else {
        [self syncEnvironmentNow];
    }
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    if (self.mounted) {
        [self syncEnvironmentNow];
    }
}

- (void)syncEnvironmentNow {
    if (!self.mounted || self.uiHost == nil || self.instanceId <= 0) {
        return;
    }
    CGSize size = self.view.bounds.size;
    if (size.width <= 0.0 || size.height <= 0.0) {
        return;
    }
    UIEdgeInsets sa = self.view.safeAreaInsets;
    BOOL dark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    if (CGSizeEqualToSize(size, self.lastEnvSize) &&
        UIEdgeInsetsEqualToEdgeInsets(sa, self.lastEnvSafeArea) &&
        dark == self.lastEnvDarkMode) {
        return;
    }
    self.lastEnvSize = size;
    self.lastEnvSafeArea = sa;
    self.lastEnvDarkMode = dark;
    double scale = (double)(self.view.window.screen.scale > 0.0 ? self.view.window.screen.scale : 2.0);
    if ([self.uiHost enqueueEnvironmentDarkMode:dark
                                           size:size
                                          scale:scale
                                       safeArea:sa
                                       instance:self.instanceId] == 1) {
        (void)[self.uiHost tickInstance:self.instanceId];
    }
}

- (BOOL)closeHost {
    if (!self.mounted || self.uiHost == nil || self.instanceId <= 0) {
        return YES;
    }
    int32_t ok = [self.uiHost disposeInstance:self.instanceId];
    BOOL poolClean = [self.uiHost isPoolClean];
    size_t leaked = [self.uiHost deinitPool];
    self.uiHost = nil;
    self.instanceId = 0;
    self.mounted = NO;
    return ok == 1 && poolClean && leaked == 0U;
}

- (void)dealloc {
    (void)[self closeHost];
}

@end
