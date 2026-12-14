#import "Editor.h"

@interface EditorColumn ()
@property(nonatomic) BasisHost *host;
@property(nonatomic) NSUInteger texts, selections, selectionWrites, layouts, snapshots, nativeMeasures, decisions;
@property(nonatomic) NSMutableOrderedSet<BasisEditorField *> *dirty;
@end

@interface BasisEditorField ()
- (void)updateOneTimeCodeKey:(int32_t)key;
- (void)bind:(EditorIdentity)identity column:(EditorColumn *)column;
- (void)install:(const EditorValue *)value fresh:(BOOL)fresh;
- (BOOL)synchronize;
- (void)detach;
@end

@implementation BasisEditorField {
    EditorValue _last;
    BOOL _installing;
}

- (void)updateOneTimeCodeKey:(int32_t)key {
    if (_key == key) self.textContentType = UITextContentTypeOneTimeCode;
    else if ([self.textContentType isEqualToString:UITextContentTypeOneTimeCode]) self.textContentType = nil;
}

- (void)bind:(EditorIdentity)identity column:(EditorColumn *)column {
    _last = (EditorValue){0};
    _column = column;
    _generation = column.host->generation;
    _key = identity.key;
    self.tag = identity.tag;
    self.borderStyle = UITextBorderStyleRoundedRect;
    self.delegate = self;
    [self addTarget:self action:@selector(changed) forControlEvents:UIControlEventAllEditingEvents];
}

// Read the current native value at query time, including during composition
// and on the first accessibility query after an in-place rebind.
- (NSString *)accessibilityLabel {
    if (self.column.visibilityChanged) return self.text.length ? self.text : @"正文";
    return [super accessibilityLabel];
}

- (CGSize)intrinsicContentSize {
    self.column.nativeMeasures++;
    return [super intrinsicContentSize];
}

- (CGSize)sizeThatFits:(CGSize)size {
    self.column.nativeMeasures++;
    return [super sizeThatFits:size];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.column.layouts++;
}

// UIKit can notify about text, selection and marked ranges separately for
// one edit. Sample the resulting snapshot before the tick, and again just
// before any proposed write to catch input during submission.
- (void)changed {
    EditorColumn *column = self.column;
    if (!_installing && column.schedule) {
        [column.dirty addObject:self];
        column.schedule();
    }
}

- (void)textFieldDidChangeSelection:(UITextField *)field { [self changed]; }

- (void)setSelectedTextRange:(UITextRange *)range {
    [super setSelectedTextRange:range];
    [self changed];
}

// Direct UITextInput calls can bypass the delegate. Check the replacement
// before UIKit mutates anything, including an existing marked range.
- (BOOL)acceptLength:(NSUInteger)length replacing:(NSUInteger)removed {
    self.column.decisions++;
    NSUInteger total = self.text.length;
    return removed <= total && length <= EDITOR_UNITS && total - removed <= EDITOR_UNITS - length;
}

- (BOOL)acceptText:(NSString *)text range:(UITextRange *)range {
    NSInteger removed = range ? [self offsetFromPosition:range.start toPosition:range.end] : 0;
    return removed >= 0 && [self acceptLength:text.length replacing:(NSUInteger)removed];
}

- (void)insertText:(NSString *)text {
    if (![self acceptText:text range:self.markedTextRange ?: self.selectedTextRange]) return;
    [super insertText:text];
    [self changed];
}

- (void)replaceRange:(UITextRange *)range withText:(NSString *)text {
    if (![self acceptText:text range:range]) return;
    [super replaceRange:range withText:text];
    [self changed];
}

- (void)setMarkedText:(NSString *)text selectedRange:(NSRange)range {
    if (![self acceptText:text range:self.markedTextRange ?: self.selectedTextRange]) return;
    [super setMarkedText:text selectedRange:range];
    [self changed];
}

- (void)unmarkText {
    [super unmarkText];
    [self changed];
}

- (BOOL)textField:(UITextField *)field shouldChangeCharactersInRange:(NSRange)range
 replacementString:(NSString *)string {
    return NSMaxRange(range) <= field.text.length && [self acceptLength:string.length replacing:range.length];
}

- (EditorValue)snapshot {
    NSString *text = self.text;
    EditorValue v = {.version = _last.version, .focused = self.isFirstResponder,
                     .marked_start = -1, .marked_end = -1};
    if (text.length > EDITOR_UNITS) {
        v.units = -1;
        return v;
    }
    v.units = (int32_t)text.length;
    [text getCharacters:v.text range:NSMakeRange(0, text.length)];
    UITextRange *selected = self.selectedTextRange, *marked = self.markedTextRange;
    UITextPosition *origin = self.beginningOfDocument;
    if (selected) {
        v.start = (int32_t)[self offsetFromPosition:origin toPosition:selected.start];
        v.end = (int32_t)[self offsetFromPosition:origin toPosition:selected.end];
    }
    if (marked) {
        v.marked_start = (int32_t)[self offsetFromPosition:origin toPosition:marked.start];
        v.marked_end = (int32_t)[self offsetFromPosition:origin toPosition:marked.end];
    }
    return v;
}

static BOOL matches(const EditorValue *v, const EditorValue *other) {
    return editor_valid(v) && v->focused == other->focused && v->marked_start == other->marked_start &&
        v->marked_end == other->marked_end && !editor_text_differs(v, other) &&
        !editor_selection_differs(v, other);
}

- (BOOL)synchronize {
    EditorValue v = self.snapshot;
    if (!editor_valid(&v)) return NO;
    if (matches(&v, &_last)) return YES;
    if (v.version == INT32_MAX || !_column.host) return NO;
    ++v.version;
    if (!editor_send(_column.host, _generation, (int32_t)self.tag, EDITOR_SNAPSHOT, &v, 0)) return NO;
    _last = v;
    self.column.snapshots++;
    return YES;
}

- (void)selectFrom:(int32_t)start to:(int32_t)end {
    UITextPosition *origin = self.beginningOfDocument;
    UITextPosition *a = [self positionFromPosition:origin offset:start];
    UITextPosition *b = [self positionFromPosition:origin offset:end];
    self.selectedTextRange = [self textRangeFromPosition:a toPosition:b];
}

- (void)install:(const EditorValue *)value fresh:(BOOL)fresh {
    _installing = YES;
    if (!fresh && editor_selection_differs(&_last, value)) self.column.selections++;
    if (fresh && value->focused) [self becomeFirstResponder];
    if (fresh && value->marked_start >= 0) {
        // A replacement host has no IME state. Install the committed prefix
        // and suffix, then insert the preedit using UIKit's relative selection.
        NSString *text = [NSString stringWithCharacters:value->text length:value->units];
        NSRange mark = NSMakeRange(value->marked_start, value->marked_end - value->marked_start);
        self.text = [text stringByReplacingCharactersInRange:mark withString:@""];
        [self selectFrom:value->marked_start to:value->marked_start];
        if (value->start >= value->marked_start && value->end <= value->marked_end) {
            NSRange selection = NSMakeRange(value->start - value->marked_start, value->end - value->start);
            [self setMarkedText:[text substringWithRange:mark] selectedRange:selection];
        }
    } else if (fresh || editor_text_differs(&_last, value)) {
        self.text = [NSString stringWithCharacters:value->text length:value->units];
        if (!fresh) self.column.texts++;
    }
    // A text setter can move the caret. Only write a selection if UIKit
    // did not already put it where the application requested.
    EditorValue current = self.snapshot;
    if (editor_selection_differs(&current, value)) {
        [self selectFrom:value->start to:value->end];
        if (!fresh) self.column.selectionWrites++;
    }
    _last = *value;
    _installing = NO;
}

- (void)detach {
    [_column.dirty removeObject:self];
    _column = nil;
    [self updateOneTimeCodeKey:0];
    self.delegate = nil;
    [self removeTarget:self action:NULL forControlEvents:UIControlEventAllEvents];
    [self resignFirstResponder];
    [self removeFromSuperview];
}
@end

static CGRect frame(EditorBox box) {
    return CGRectMake(box.x, box.y, box.width, box.height);
}

@implementation EditorColumn {
    NSMutableDictionary<NSNumber *, BasisEditorField *> *_fields;
    BOOL _installingGeometry;
    int32_t _oneTimeCodeKey;
}

- (UIView *)containerForWindow:(BOOL)windowed {
    if (!windowed) return self;
    UIScrollView *scroll = [UIScrollView new];
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    scroll.bounces = NO;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
    // No overlay bars separate the first and last editors from the viewport.
    // Keep their text legible right up to both vertical edges.
    if (@available(iOS 26.0, *)) {
        scroll.topEdgeEffect.hidden = YES;
        scroll.bottomEdgeEffect.hidden = YES;
    }
#endif
#if BASIS_EDITOR_REPLAY
    scroll.accessibilityIdentifier = @"window";
#endif
    scroll.delegate = self;
    [scroll addSubview:self];
    _scrollView = scroll;
    return scroll;
}

- (void)scrollViewDidScroll:(UIScrollView *)scroll {
    if (_installingGeometry || scroll != _scrollView || !_host) return;
    if (_visibilityChanged) _visibilityChanged();
    if (editor_scroll(_host, _host->generation, scroll.contentOffset.y)) {
        _scrolls++;
        if (scroll.decelerating) _coastSamples++;
        if (self.schedule) self.schedule();
    }
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scroll {
    _drags++;
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scroll {
    _coastEnds++;
#if BASIS_EDITOR_REPLAY
    scroll.accessibilityLabel = [NSString stringWithFormat:@"coast %lu %lu %lu %lu %lu %lu %d %.6f",
        (unsigned long)_drags, (unsigned long)_coastSamples, (unsigned long)_coastBatches,
        (unsigned long)_coastEnds, (unsigned long)_reuses, (unsigned long)_corrections,
        basis_stat(_host->instance, EDITOR_FIRST), scroll.contentOffset.y];
#endif
}

- (BOOL)synchronize {
    while (_dirty.count) {
        BasisEditorField *field = _dirty.firstObject;
        if (![field synchronize]) return NO;
        [_dirty removeObject:field];
    }
    return YES;
}

- (BasisEditorField *)unbind:(NSNumber *)tag {
    BasisEditorField *field = _fields[tag];
    [field detach];
    [_fields removeObjectForKey:tag];
    _removals++;
    return field;
}

- (BasisEditorField *)fieldForTag:(int32_t)tag { return _fields[@(tag)]; }

- (void)updateOneTimeCodeKey:(int32_t)key {
    _oneTimeCodeKey = key;
    for (BasisEditorField *field in _orderedFields) [field updateOneTimeCodeKey:key];
}

- (BOOL)apply:(const EditorBatch *)batch host:(BasisHost *)host {
    _host = host;
    if (!_fields) {
        _fields = [NSMutableDictionary dictionary];
        _dirty = [NSMutableOrderedSet orderedSet];
    }
    NSMutableSet *removed = [NSMutableSet setWithArray:_fields.allKeys];
    for (int i = 0; i < batch->order.count; ++i)
        [removed removeObject:@(batch->order.rows[i].tag)];
    // A field can become dirty during submission. Sample it while its
    // original tag is still bound, before any removal or immediate reuse.
    if (_scrollView && removed.count && ![self synchronize]) return NO;
    BOOL fresh[EDITOR_ROWS] = {0};
    NSMutableArray<BasisEditorField *> *order = batch->reordered
        ? [NSMutableArray arrayWithCapacity:batch->order.count] : nil;
    for (int i = 0; i < batch->order.count; ++i) {
        EditorIdentity identity = batch->order.rows[i];
        NSNumber *tag = @(identity.tag);
        BasisEditorField *field = _fields[tag];
        if (!field) {
            fresh[i] = YES;
            // Rebind departures directly, never park a pool between frames.
            if (_scrollView && removed.count) {
                NSNumber *outgoing = removed.anyObject;
                field = [self unbind:outgoing];
                [removed removeObject:outgoing];
                _reuses++;
            } else {
                field = [[BasisEditorField alloc] initWithFrame:CGRectZero];
                _allocations++;
            }
            [field bind:identity column:self];
            [field updateOneTimeCodeKey:_oneTimeCodeKey];
            _fields[tag] = field;
            [self addSubview:field];
            _mounts++;
            _peak = MAX(_peak, _fields.count);
        }
        [order addObject:field];
    }
    if (order) {
        NSUInteger slot = 0;
        for (BasisEditorField *field in order) {
            // UIKit may insert selection views among editors. Exchange only
            // bound siblings, without detaching the current first responder.
            NSArray<UIView *> *siblings = self.subviews;
            while (_fields[@(siblings[slot].tag)] != siblings[slot]) ++slot;
            if (siblings[slot] != field)
                [self exchangeSubviewAtIndex:slot withSubviewAtIndex:[siblings indexOfObjectIdenticalTo:field]];
            ++slot;
        }
        _orderedFields = order;
    }
    UIScrollView *scroll = _scrollView;
    if (scroll.decelerating) _coastBatches++;
    _installingGeometry = YES;
    if (batch->column.changed) {
        _contentSize = CGSizeMake(batch->column.content_width, batch->column.content_height);
        if (scroll) {
            scroll.frame = frame(batch->column);
            scroll.contentSize = _contentSize;
            self.frame = (CGRect){CGPointZero, _contentSize};
        } else {
            self.frame = frame(batch->column);
        }
        _frameWrites++;
    }
    // Ordinary window changes must not stop a UIKit pan or deceleration.
    if (scroll && editor_offset_applies(host, batch) &&
        scroll.contentOffset.y != batch->offset) {
        scroll.contentOffset = CGPointMake(0, batch->offset);
        _corrections++;
    }
    _installingGeometry = NO;
    for (int i = 0; i < batch->order.count; ++i) {
        const EditorChange *change = &batch->changes[i];
        BasisEditorField *field = _fields[@(batch->order.rows[i].tag)];
        if (change->box.changed) {
            field.frame = frame(change->box);
            _frameWrites++;
        }
        if (!change->has_value || (!fresh[i] && ![field synchronize])) continue;
        EditorValue live = field.snapshot;
        if (editor_value_applies(change, fresh[i] ? NULL : &live)) {
            [field install:&change->value fresh:fresh[i]];
            _updates++;
        }
    }
    // Only a first frame can restore an active editor. If UIKit could not
    // realize the snapshot, discard the unpublished column and retry later.
    if (!host->base) {
        for (int i = 0; i < batch->order.count; ++i) {
            EditorValue live = _fields[@(batch->order.rows[i].tag)].snapshot;
            if (!matches(&live, &batch->changes[i].value)) return NO;
        }
    }
    // A real removal can synchronously end editing. Publish the incoming
    // controls' final values and frames before resigning the old responder.
    for (NSNumber *tag in removed) [self unbind:tag];
    return YES;
}

- (void)detach {
    self.schedule = nil;
    self.visibilityChanged = nil;
    _scrollView.delegate = nil;
    _scrollView = nil;
    _host = NULL;
    for (BasisEditorField *field in _fields.allValues) {
        [field detach];
        _removals++;
    }
    [_fields removeAllObjects];
    _orderedFields = nil;
    [self removeFromSuperview];
}
@end
