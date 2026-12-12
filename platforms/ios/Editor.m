#import "Editor.h"

@interface EditorColumn ()
@property(nonatomic) BasisHost *host;
@property(nonatomic) NSUInteger texts, selections, selectionWrites, layouts, snapshots, nativeMeasures, decisions;
@property(nonatomic) NSMutableOrderedSet<BasisEditorField *> *dirty;
@end

@interface BasisEditorField ()
- (instancetype)initWithIdentity:(EditorIdentity)identity column:(EditorColumn *)column;
- (void)install:(const EditorValue *)value fresh:(BOOL)fresh;
- (BOOL)synchronize;
- (void)detach;
@end

@implementation BasisEditorField {
    EditorValue _last;
    BOOL _installing;
}

- (instancetype)initWithIdentity:(EditorIdentity)identity column:(EditorColumn *)column {
    if ((self = [super initWithFrame:CGRectZero])) {
        _column = column;
        _generation = column.host->generation;
        _key = identity.key;
        self.tag = identity.tag;
        self.borderStyle = UITextBorderStyleRoundedRect;
        self.delegate = self;
        [self addTarget:self action:@selector(changed) forControlEvents:UIControlEventAllEditingEvents];
    }
    return self;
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
}

- (BOOL)synchronize {
    while (_dirty.count) {
        BasisEditorField *field = _dirty.firstObject;
        if (![field synchronize]) return NO;
        [_dirty removeObject:field];
    }
    return YES;
}

- (BOOL)apply:(const EditorBatch *)batch host:(BasisHost *)host {
    _host = host;
    if (!_fields) {
        _fields = [NSMutableDictionary dictionary];
        _dirty = [NSMutableOrderedSet orderedSet];
    }
    NSMutableSet *removed = [NSMutableSet setWithArray:_fields.allKeys];
    BOOL fresh[EDITOR_ROWS] = {0};
    for (int i = 0; i < batch->order.count; ++i) {
        EditorIdentity identity = batch->order.rows[i];
        NSNumber *tag = @(identity.tag);
        [removed removeObject:tag];
        BasisEditorField *field = _fields[tag];
        if (!field) {
            fresh[i] = YES;
            field = [[BasisEditorField alloc] initWithIdentity:identity column:self];
            _fields[tag] = field;
            [self addSubview:field];
            _mounts++;
        }
        // Exchange siblings without ever taking the first responder out
        // of its window, including when another sibling is being removed.
        if (batch->reordered && self.subviews[i] != field)
            [self exchangeSubviewAtIndex:i withSubviewAtIndex:[self.subviews indexOfObjectIdenticalTo:field]];
    }
    if (batch->column.changed) {
        self.frame = frame(batch->column);
        _contentSize = CGSizeMake(batch->column.content_width, batch->column.content_height);
        _frameWrites++;
    }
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
    for (NSNumber *tag in removed) {
        [_fields[tag] detach];
        [_fields removeObjectForKey:tag];
        _removals++;
    }
    return YES;
}

- (void)detach {
    self.schedule = nil;
    _host = NULL;
    for (BasisEditorField *field in _fields.allValues) {
        [field detach];
        _removals++;
    }
    [_fields removeAllObjects];
    [self removeFromSuperview];
}
@end
