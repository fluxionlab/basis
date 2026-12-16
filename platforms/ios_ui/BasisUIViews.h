#import <CoreGraphics/CoreGraphics.h>
#import <UIKit/UIKit.h>

#include "basis_ui_wire.h"

NS_ASSUME_NONNULL_BEGIN

@class BasisUITextInputNodeView;

@protocol BasisUIHostSink <NSObject>
- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  bounds:(CGRect)bounds
                   color:(UIColor *)color
                centered:(BOOL)centered;
- (BOOL)dispatchPressForViewId:(int32_t)viewId;
- (BOOL)dispatchPointerKind:(basis_ui_uplink_kind_t)kind
                     viewId:(int32_t)viewId
                      point:(CGPoint)point;
- (BOOL)dispatchScrollForViewId:(int32_t)viewId
                        offsetX:(double)offsetX
                        offsetY:(double)offsetY
                      viewportW:(double)viewportW
                      viewportH:(double)viewportH
                       dragging:(BOOL)dragging
                   decelerating:(BOOL)decelerating;
- (void)noteTextInputDirty:(BasisUITextInputNodeView *)inputView;
- (BOOL)dispatchTextInputSnapshotForViewId:(int32_t)viewId
                                   version:(int32_t)version
                                      text:(NSString *)text
                                  selStart:(int32_t)selStart
                                    selEnd:(int32_t)selEnd
                               markedStart:(int32_t)markedStart
                                 markedEnd:(int32_t)markedEnd
                                   focused:(BOOL)focused;
- (BOOL)dispatchTextInputFocusForViewId:(int32_t)viewId focused:(BOOL)focused;
@end

UIColor *BasisUIColorFromRGBA(uint32_t rgba);
uint32_t BasisUIRGBAFromUIColor(UIColor * _Nullable color);
uint32_t BasisUIRGBAFromCGColor(CGColorRef _Nullable cgColor);

@interface BasisUINodeView : UIView

@property (nonatomic, readonly) int32_t viewId;
@property (nonatomic, readonly) basis_ui_view_kind_t viewKind;
@property (nonatomic, assign) int32_t parentViewId;
@property (nonatomic, assign) basis_ui_a11y_role_t a11yRole;
@property (nonatomic, weak, nullable) id<BasisUIHostSink> hostSink;
@property (nonatomic, readonly) UIView *contentContainerView;

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink> _Nullable)hostSink NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

- (void)applyLayoutFrame:(CGRect)frame;
- (void)detachFromHost;

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel;

@end

@interface BasisUIColumnView : BasisUINodeView
@end

@interface BasisUIRowView : BasisUINodeView
@end

@interface BasisUIStackView : BasisUINodeView
@end

@interface BasisUIBoxView : BasisUINodeView
@end

@interface BasisUITextView : BasisUINodeView

@property (nonatomic, assign) BOOL hasShapedText;
@property (nonatomic, assign) int32_t shapedTextId;
@property (nonatomic, assign) uint32_t textRGBA;
@property (nonatomic, assign) double fontSize;
@property (nonatomic, copy) NSString *renderedText;
@property (nonatomic, assign) NSUInteger drawCount;

- (void)applyShapedTextId:(int32_t)shapedTextId
                 textRGBA:(uint32_t)textRGBA
                 fontSize:(double)fontSize
                     text:(NSString *)text;

@end

@interface BasisUIButtonView : BasisUITextView

- (BOOL)triggerPress;

@end

@interface BasisUIImageView : BasisUINodeView

@property (nonatomic, assign) int32_t imageRequestId;
@property (nonatomic, assign) uint32_t imageTintRGBA;
@property (nonatomic, copy) NSString *imageSource;
@property (nonatomic, strong, nullable) UIImage *loadedImage;

- (void)applyImageRequestId:(int32_t)requestId
                   tintRGBA:(uint32_t)tintRGBA
                     source:(NSString *)source;

@end

@interface BasisUIScrollView : BasisUINodeView <UIScrollViewDelegate>

@property (nonatomic, readonly) UIScrollView *scrollView;
@property (nonatomic, readonly) UIView *contentView;
@property (nonatomic, readonly) BOOL hasScrollProps;
@property (nonatomic, readonly) int32_t scrollFlags;
@property (nonatomic, readonly) NSUInteger offsetResetCount;
@property (nonatomic, readonly) NSUInteger scrollEventCount;

- (void)applyScrollPropsWithFlags:(int32_t)scrollFlags
                     contentWidth:(double)contentWidth
                    contentHeight:(double)contentHeight
                          offsetX:(double)offsetX
                          offsetY:(double)offsetY;

- (void)setScrollOffset:(CGPoint)offset
               dragging:(BOOL)dragging
           decelerating:(BOOL)decelerating;

@end

@interface BasisUITextInputSnapshot : NSObject

@property (nonatomic, copy, readonly) NSString *text;
@property (nonatomic, readonly) int32_t selStart;
@property (nonatomic, readonly) int32_t selEnd;
@property (nonatomic, readonly) int32_t markedStart;
@property (nonatomic, readonly) int32_t markedEnd;
@property (nonatomic, readonly) BOOL focused;

- (instancetype)initWithText:(NSString *)text
                    selStart:(int32_t)selStart
                      selEnd:(int32_t)selEnd
                 markedStart:(int32_t)markedStart
                   markedEnd:(int32_t)markedEnd
                     focused:(BOOL)focused;

@end

@interface BasisUITextInputNodeView : BasisUINodeView

@property (nonatomic, readonly) BOOL hasTextInputProps;
@property (nonatomic, readonly) int32_t localVersion;
@property (nonatomic, readonly) basis_ui_autofill_kind_t autofillKind;
@property (nonatomic, readonly) BOOL isMultiline;
@property (nonatomic, readonly) BOOL editable;
@property (nonatomic, readonly) uint32_t textRGBA;
@property (nonatomic, readonly) double fontSize;
@property (nonatomic, copy, readonly) NSString *placeholderText;
@property (nonatomic, readonly) NSUInteger appliedWriteCount;
@property (nonatomic, readonly) NSUInteger ignoredStaleWriteCount;

- (BasisUITextInputSnapshot *)captureLiveSnapshot;
- (basis_ui_autofill_kind_t)liveAutofillKind;
- (BOOL)synchronizeDirtyState;
- (void)applyTextInputPropsWithBasisVersion:(int32_t)basisVersion
                                   selStart:(int32_t)selStart
                                     selEnd:(int32_t)selEnd
                                markedStart:(int32_t)markedStart
                                  markedEnd:(int32_t)markedEnd
                                 inputFlags:(int32_t)inputFlags
                               autofillKind:(basis_ui_autofill_kind_t)autofillKind
                                   textRGBA:(uint32_t)textRGBA
                                   fontSize:(double)fontSize
                                       text:(NSString *)text
                                placeholder:(NSString *)placeholder
                                 isFullSync:(BOOL)isFullSync;

@end

@interface BasisUITextFieldView : BasisUITextInputNodeView <UITextFieldDelegate>

@property (nonatomic, readonly) UITextField *textField;

@end

@interface BasisUIMultilineTextFieldView : BasisUITextInputNodeView <UITextViewDelegate>

@property (nonatomic, readonly) UITextView *textView;

@end

BasisUINodeView *BasisUICreateViewForKind(
    int32_t viewId,
    basis_ui_view_kind_t kind,
    id<BasisUIHostSink> _Nullable hostSink);

NS_ASSUME_NONNULL_END
