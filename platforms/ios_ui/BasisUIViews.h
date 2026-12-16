#import <CoreGraphics/CoreGraphics.h>
#import <UIKit/UIKit.h>

#include "basis_ui_wire.h"

NS_ASSUME_NONNULL_BEGIN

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

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink> _Nullable)hostSink NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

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

BasisUINodeView *BasisUICreateViewForKind(
    int32_t viewId,
    basis_ui_view_kind_t kind,
    id<BasisUIHostSink> _Nullable hostSink);

NS_ASSUME_NONNULL_END
