#import <CoreGraphics/CoreGraphics.h>
#import <UIKit/UIKit.h>

#include "basis_ui_canvas.h"
#include "basis_ui_wire.h"

NS_ASSUME_NONNULL_BEGIN

@class BasisUITextInputNodeView;

@protocol BasisUIHostSink <NSObject>
- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  bounds:(CGRect)bounds
                   color:(UIColor *)color
                centered:(BOOL)centered;
- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  origin:(CGPoint)origin
                clipRect:(CGRect)clipRect
                   color:(UIColor *)color;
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
- (BOOL)dispatchTextInputSubmitForViewId:(int32_t)viewId;
- (nullable UIImage *)registeredImageForId:(int32_t)imageId;
- (BOOL)dispatchNavTransactionForViewId:(int32_t)viewId
                                  phase:(basis_ui_nav_tx_phase_t)phase
                          transactionId:(int32_t)transactionId
                               progress:(double)progress;
- (int32_t)nextNavTransactionIdForViewId:(int32_t)viewId;
- (void)noteObservedNavTransactionId:(int32_t)transactionId forViewId:(int32_t)viewId;
- (int32_t)dispatchCanvasPointerForViewId:(int32_t)viewId
                                pointerId:(int32_t)pointerId
                                     kind:(int32_t)kind
                                    point:(CGPoint)point;
- (BOOL)dispatchCanvasA11yActionForViewId:(int32_t)viewId
                                   action:(basis_ui_canvas_a11y_action_t)action
                                   itemId:(int32_t)itemId;
- (BOOL)dispatchCanvasBackingLostForViewId:(int32_t)viewId;
- (void)noteCanvasBackingAllocated;
- (void)noteCanvasBackingReleased;
- (BOOL)isApplyingDownlinkFrame;
@end

UIColor *BasisUIColorFromRGBA(uint32_t rgba);
uint32_t BasisUIRGBAFromUIColor(UIColor * _Nullable color);
uint32_t BasisUIRGBAFromCGColor(CGColorRef _Nullable cgColor);

@interface BasisUINodeView : UIView

@property (nonatomic, readonly) int32_t viewId;
@property (nonatomic, readonly) basis_ui_view_kind_t viewKind;
@property (nonatomic, assign) int32_t parentViewId;
@property (nonatomic, assign) basis_ui_a11y_role_t a11yRole;
@property (nonatomic, assign) BOOL a11yIsolated;
@property (nonatomic, assign) BOOL pointerEventsEnabled;
@property (nonatomic, assign) BOOL blocksPointerEvents;
@property (nonatomic, assign, getter=isDisabled) BOOL disabled;
@property (nonatomic, assign) BOOL styleHidden;
@property (nonatomic, assign) BOOL overlayHidden;
@property (nonatomic, assign) UIEdgeInsets hitSlop;
@property (nonatomic, assign) CGFloat baseOpacity;
@property (nonatomic, assign) double pressedOpacity;
@property (nonatomic, copy) NSString *testId;
@property (nonatomic, weak, nullable) id<BasisUIHostSink> hostSink;
@property (nonatomic, readonly) UIView *contentContainerView;

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink> _Nullable)hostSink NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

- (void)applyLayoutFrame:(CGRect)frame;
- (void)detachFromHost;
- (BOOL)wantsDirectTouchHits;
- (BOOL)defaultUserInteractionEnabledWhenUnisolated;
- (CGRect)effectiveHitBounds;
- (CGSize)effectiveTouchTargetSize;
- (void)syncEffectiveOpacity;

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel
                  boxStyleFlags:(int32_t)boxStyleFlags;

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel
                  boxStyleFlags:(int32_t)boxStyleFlags
                        hitSlop:(UIEdgeInsets)hitSlop
                 pressedOpacity:(double)pressedOpacity
                         testId:(NSString *)testId;

@end

@interface BasisUIColumnView : BasisUINodeView
@end

@interface BasisUIRowView : BasisUINodeView
@end

@interface BasisUIStackView : BasisUINodeView
@end

@interface BasisUIBoxView : BasisUINodeView
@end

@interface BasisUIPressableView : BasisUINodeView

@property (nonatomic, readonly, getter=isPressed) BOOL pressed;

- (BOOL)triggerPress;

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

@property (nonatomic, readonly, getter=isPressed) BOOL pressed;

- (BOOL)triggerPress;

@end

@interface BasisUIImageView : BasisUINodeView

@property (nonatomic, assign) int32_t imageRequestId;
@property (nonatomic, assign) uint32_t imageTintRGBA;
@property (nonatomic, copy) NSString *imageSource;
@property (nonatomic, strong, nullable) UIImage *loadedImage;

- (BOOL)applyImageRequestId:(int32_t)requestId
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

#if TARGET_OS_SIMULATOR
- (void)applyReplayScrollOffset:(CGPoint)offset;
#endif

- (void)setCanvasPreemptingScroll:(BOOL)preempting;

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
@property (nonatomic, readonly) basis_ui_keyboard_type_t keyboardType;
@property (nonatomic, readonly) basis_ui_return_key_type_t returnKeyType;
@property (nonatomic, readonly) BOOL isMultiline;
@property (nonatomic, readonly) BOOL editable;
@property (nonatomic, readonly) BOOL secure;
@property (nonatomic, readonly) BOOL autocorrect;
@property (nonatomic, readonly) uint32_t textRGBA;
@property (nonatomic, readonly) double fontSize;
@property (nonatomic, copy, readonly) NSString *placeholderText;
@property (nonatomic, readonly) NSUInteger appliedWriteCount;
@property (nonatomic, readonly) NSUInteger ignoredStaleWriteCount;
@property (nonatomic, readonly) BOOL needsFocusCorrection;
@property (nonatomic, readonly) NSUInteger focusCorrectionCount;

- (BasisUITextInputSnapshot *)captureLiveSnapshot;
- (basis_ui_autofill_kind_t)liveAutofillKind;
- (BOOL)synchronizeDirtyState;
- (BOOL)emitFocusCorrectionIfNeeded;
- (void)releaseNativeFocusForIsolation;
#if TARGET_OS_SIMULATOR
- (void)applyReplayTextSnapshotWithVersion:(int32_t)version
                                      text:(NSString *)text
                                  selStart:(int32_t)selStart
                                    selEnd:(int32_t)selEnd
                               markedStart:(int32_t)markedStart
                                 markedEnd:(int32_t)markedEnd
                                   focused:(BOOL)focused;
#endif
- (void)applyTextInputPropsWithBasisVersion:(int32_t)basisVersion
                                   selStart:(int32_t)selStart
                                     selEnd:(int32_t)selEnd
                                markedStart:(int32_t)markedStart
                                  markedEnd:(int32_t)markedEnd
                                 inputFlags:(int32_t)inputFlags
                               autofillKind:(basis_ui_autofill_kind_t)autofillKind
                               keyboardType:(basis_ui_keyboard_type_t)keyboardType
                              returnKeyType:(basis_ui_return_key_type_t)returnKeyType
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
@property (nonatomic, readonly) UILabel *placeholderLabel;

@end

@interface BasisUINavOverlayNodeView : BasisUINodeView

@property (nonatomic, readonly) BOOL hasNavOverlayProps;
@property (nonatomic, readonly) int32_t navActivePageViewId;
@property (nonatomic, readonly) int32_t navTransactionId;
@property (nonatomic, readonly) int32_t navFlags;
@property (nonatomic, readonly) double navProgress;
@property (nonatomic, readonly) int32_t focusRestoreCount;
@property (nonatomic, readonly) int32_t activeGestureTransactionId;

- (void)applyNavOverlayPropsWithActivePageViewId:(int32_t)activePageViewId
                                   transactionId:(int32_t)transactionId
                                           flags:(int32_t)flags
                                        progress:(double)progress;

- (int32_t)beginInteractiveTransaction;
- (BOOL)updateInteractiveTransactionProgress:(double)progress;
- (BOOL)cancelInteractiveTransaction;
- (BOOL)commitInteractiveTransaction;

@end

@interface BasisUINavStackView : BasisUINavOverlayNodeView

@property (nonatomic, readonly) UIScreenEdgePanGestureRecognizer *backEdgePanGesture;

@end

@interface BasisUIBottomSheetView : BasisUINavOverlayNodeView

@property (nonatomic, readonly) UIPanGestureRecognizer *dismissPanGesture;

@end

@interface BasisUIModalDialogView : BasisUINavOverlayNodeView

@property (nonatomic, readonly) BOOL isModalOpen;

@end

@class BasisUICanvasView;

@interface BasisUICanvasA11yElement : UIAccessibilityElement

@property (nonatomic, readonly) int32_t itemId;
@property (nonatomic, readonly) basis_ui_a11y_role_t nodeRole;
@property (nonatomic, readonly) int32_t actionsMask;
@property (nonatomic, readonly) CGRect logicalFrame;
@property (nonatomic, copy, readonly) NSString *nodeLabel;
@property (nonatomic, copy, readonly) NSString *nodeValue;
@property (nonatomic, weak, nullable) BasisUICanvasView *ownerCanvas;

- (BOOL)performDeleteAction;

@end

@interface BasisUICanvasView : BasisUINodeView

@property (nonatomic, readonly) BOOL hasCanvasFrame;
@property (nonatomic, readonly) BOOL hasBacking;
@property (nonatomic, readonly) int32_t backingWidthPx;
@property (nonatomic, readonly) int32_t backingHeightPx;
@property (nonatomic, readonly) double backingScale;
@property (nonatomic, readonly) double canvasLogicalWidth;
@property (nonatomic, readonly) double canvasLogicalHeight;
@property (nonatomic, readonly) size_t heldTextCount;
@property (nonatomic, readonly) int32_t canvasFrameCount;
@property (nonatomic, readonly) int32_t canvasRedrawCount;
@property (nonatomic, readonly) int32_t canvasFullRedrawCount;
@property (nonatomic, readonly) BOOL preventingParentScroll;
@property (nonatomic, readonly) NSUInteger activeTouchCount;

- (const int32_t * _Nullable)heldTextIds;
- (void)replaceHeldTextIds:(const int32_t * _Nullable)ids count:(size_t)count;

- (BOOL)applyCanvasFrameWithFlags:(int32_t)canvasFlags
                     logicalWidth:(double)logicalWidth
                    logicalHeight:(double)logicalHeight
                            scale:(double)scale
                        wireBytes:(const uint8_t * _Nullable)wireBytes
                          wireLen:(size_t)wireLen;

- (void)applyCanvasA11yNodesFromBytes:(const uint8_t * _Nullable)bytes
                               length:(size_t)length
                                count:(int32_t)count;

- (void)discardBacking;
- (BOOL)notifyBackingLost;

- (int32_t)dispatchSyncPointerId:(int32_t)pointerId
                            kind:(int32_t)kind
                           point:(CGPoint)point;
- (BOOL)dispatchA11yAction:(basis_ui_canvas_a11y_action_t)action itemId:(int32_t)itemId;

- (uint32_t)samplePhysicalRGBAWithX:(int32_t)px y:(int32_t)py;
- (uint32_t)sampleLogicalRGBAWithX:(double)lx y:(double)ly;
- (int32_t)diffPixelsAgainstCanvas:(BasisUICanvasView * _Nullable)other;

@end

BasisUINodeView *BasisUICreateViewForKind(
    int32_t viewId,
    basis_ui_view_kind_t kind,
    id<BasisUIHostSink> _Nullable hostSink);

BOOL BasisUISyncParentBottomSheetIsolation(
    UIView * _Nullable parentContainer,
    UIView * _Nullable excludingView);

NS_ASSUME_NONNULL_END
