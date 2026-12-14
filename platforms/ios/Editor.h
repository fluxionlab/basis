#import <UIKit/UIKit.h>
#include "basis.h"

@class EditorColumn;

__attribute__((visibility("default")))
@interface BasisEditorField : UITextField <UITextFieldDelegate>
@property(nonatomic, readonly) int32_t key;
@property(nonatomic, readonly) uint32_t generation;
@property(nonatomic, weak, readonly) EditorColumn *column;
@property(nonatomic, readonly) EditorValue snapshot;
@end

__attribute__((visibility("default")))
@interface EditorColumn : UIView <UIScrollViewDelegate>
@property(nonatomic, weak, readonly) UIScrollView *scrollView;
@property(nonatomic, readonly) NSArray<BasisEditorField *> *orderedFields;
- (BasisEditorField *)fieldForTag:(int32_t)tag;
@property(nonatomic, readonly) CGSize contentSize;
@property(nonatomic, readonly) NSUInteger allocations, reuses, peak, scrolls, corrections;
@property(nonatomic, readonly) NSUInteger drags, coastSamples, coastBatches, coastEnds;
@property(nonatomic, readonly) NSUInteger frameWrites, updates, texts, selections, selectionWrites;
@property(nonatomic, readonly) NSUInteger mounts, removals, layouts, snapshots, nativeMeasures, decisions;
@property(nonatomic, copy) void (^schedule)(void);
@property(nonatomic, copy) void (^visibilityChanged)(void);
- (UIView *)containerForWindow:(BOOL)windowed;
- (void)updateOneTimeCodeKey:(int32_t)key;
- (BOOL)apply:(const EditorBatch *)batch host:(BasisHost *)host;
- (BOOL)synchronize;
- (void)detach;
@end
