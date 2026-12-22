#import <UIKit/UIKit.h>

#include <TargetConditionals.h>

#if TARGET_OS_SIMULATOR

#include "basis_ui_wire.h"

NS_ASSUME_NONNULL_BEGIN

@class BasisUIHost;
@class BasisUINodeView;
@class BasisUIDevHUDView;

typedef NS_ENUM(NSInteger, BasisUIDevDarkModeOverride) {
    BasisUIDevDarkModeOverrideAuto = 0,
    BasisUIDevDarkModeOverrideLight = 1,
    BasisUIDevDarkModeOverrideDark = 2,
};

typedef NS_ENUM(NSInteger, BasisUIDevHUDMode) {
    BasisUIDevHUDModeCollapsed = 0,
    BasisUIDevHUDModeExpanded = 1,
    BasisUIDevHUDModeInspect = 2,
    BasisUIDevHUDModeAudit = 3,
};

FOUNDATION_EXPORT const CGFloat BasisUIDevMinTouchTargetPoints;

NSString *BasisUIDevViewKindName(basis_ui_view_kind_t kind);
NSString *BasisUIDevDarkModeOverrideName(BasisUIDevDarkModeOverride override);
NSString *BasisUIDevHUDModeName(BasisUIDevHUDMode mode);
BOOL BasisUIDevParseDarkModeOverride(NSString * _Nullable text,
                                     BasisUIDevDarkModeOverride *outOverride);
BOOL BasisUIDevParseHUDMode(NSString * _Nullable text, BasisUIDevHUDMode *outMode);
BOOL BasisUIDevIsAuditableInteractiveNode(BasisUINodeView *node);

@interface BasisUIDevHUDNodeInspection : NSObject

@property (nonatomic, readonly) int32_t viewId;
@property (nonatomic, readonly) basis_ui_view_kind_t viewKind;
@property (nonatomic, copy, readonly) NSString *viewKindName;
@property (nonatomic, copy, readonly) NSString *a11yLabel;
@property (nonatomic, readonly) CGRect frame;
@property (nonatomic, readonly) CGRect frameInContainer;
@property (nonatomic, readonly) UIEdgeInsets parentInsets;
@property (nonatomic, readonly) uint32_t bgRGBA;
@property (nonatomic, readonly) uint32_t borderRGBA;
@property (nonatomic, readonly) double borderWidth;
@property (nonatomic, readonly) double cornerRadius;
@property (nonatomic, readonly) double opacity;
@property (nonatomic, readonly) BOOL hasTextMetrics;
@property (nonatomic, readonly) int32_t shapedTextId;
@property (nonatomic, readonly) double fontSize;
@property (nonatomic, readonly) int32_t lineCount;
@property (nonatomic, readonly) double textWidth;
@property (nonatomic, readonly) double textHeight;
@property (nonatomic, readonly) int32_t fontWeight;
@property (nonatomic, readonly) BOOL textTruncated;
@property (nonatomic, readonly) uint32_t textRGBA;

- (void)appendJSON:(NSMutableString *)out;

@end

@interface BasisUIDevHUDAuditViolation : NSObject

@property (nonatomic, readonly) int32_t viewId;
@property (nonatomic, readonly) basis_ui_view_kind_t viewKind;
@property (nonatomic, copy, readonly) NSString *viewKindName;
@property (nonatomic, copy, readonly) NSString *a11yLabel;
@property (nonatomic, readonly) CGRect frameInContainer;
@property (nonatomic, readonly) CGSize size;

- (void)appendJSON:(NSMutableString *)out;

@end

@protocol BasisUIDevHUDDelegate <NSObject>
- (nullable BasisUIHost *)devHUDActiveHost:(BasisUIDevHUDView *)hud;
- (nullable UIView *)devHUDBusinessContainerView:(BasisUIDevHUDView *)hud;
- (void)devHUD:(BasisUIDevHUDView *)hud didChangeDarkModeOverride:(BasisUIDevDarkModeOverride)override;
- (void)devHUD:(BasisUIDevHUDView *)hud didChangeFontScaleOverride:(double)fontScale;
- (void)devHUDDidRequestReload:(BasisUIDevHUDView *)hud;
- (void)devHUDDidRequestResetState:(BasisUIDevHUDView *)hud;
- (BOOL)devHUDEffectiveDarkMode:(BasisUIDevHUDView *)hud;
- (double)devHUDEffectiveFontScale:(BasisUIDevHUDView *)hud;
@end

@interface BasisUIDevHUDView : UIView

@property (nonatomic, weak, nullable) id<BasisUIDevHUDDelegate> delegate;
@property (nonatomic, assign) BasisUIDevHUDMode mode;
@property (nonatomic, assign) BOOL wireframesEnabled;
@property (nonatomic, assign) BOOL auditEnabled;
@property (nonatomic, assign) BasisUIDevDarkModeOverride darkModeOverride;
@property (nonatomic, assign) double fontScaleOverride;
@property (nonatomic, readonly, strong) UIButton *capsuleButton;
@property (nonatomic, readonly, strong) UIView *panelView;
@property (nonatomic, readonly, strong, nullable) BasisUIDevHUDNodeInspection *selectedInspection;
@property (nonatomic, readonly, copy) NSArray<BasisUIDevHUDAuditViolation *> *auditViolations;
@property (nonatomic, readonly, copy) NSString *inspectorSummaryText;

+ (nullable BasisUIDevHUDNodeInspection *)inspectNode:(BasisUINodeView *)node
                                                 host:(BasisUIHost * _Nullable)host
                                            container:(UIView * _Nullable)container;

+ (NSArray<BasisUIDevHUDAuditViolation *> *)auditTouchTargetsInContainer:(UIView * _Nullable)container;

+ (nullable BasisUINodeView *)deepestVisibleNodeAtPoint:(CGPoint)pointInContainer
                                            inContainer:(UIView * _Nullable)container;

- (nullable BasisUIDevHUDNodeInspection *)inspectNode:(BasisUINodeView *)node;
- (nullable BasisUIDevHUDNodeInspection *)inspectNodeWithViewId:(int32_t)viewId;
- (nullable BasisUIDevHUDNodeInspection *)inspectNodeWithLabel:(NSString *)label;
- (nullable BasisUIDevHUDNodeInspection *)inspectAtPointInContainer:(CGPoint)pointInContainer;
- (void)clearSelection;

- (NSArray<BasisUIDevHUDAuditViolation *> *)runTouchTargetAudit;
- (void)refreshOverlaysAndReadout;

- (void)appendStateJSON:(NSMutableString *)out;

@end

NS_ASSUME_NONNULL_END

#endif /* TARGET_OS_SIMULATOR */
