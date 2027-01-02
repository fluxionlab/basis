#import <UIKit/UIKit.h>

#import "BasisUIBackend.h"
#if TARGET_OS_SIMULATOR
#import "BasisUIDevHUD.h"
#import "BasisUIDevReplay.h"
#endif
#import "BasisUITextParagraph.h"
#import "BasisUIViews.h"

#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_wire.h"

NS_ASSUME_NONNULL_BEGIN

void BasisUIEnsureMoonBitInit(void);

@interface BasisUIHost : NSObject <BasisUIHostSink, UIGestureRecognizerDelegate>

@property (nonatomic, readonly) int32_t hostGen;
@property (nonatomic, readonly) int32_t lastSeq;
@property (nonatomic, assign) int32_t nextEventSeq;
@property (nonatomic, assign) int32_t activeInstance;
@property (nonatomic, assign) BOOL rejectNextFrame;
@property (nonatomic, assign) BOOL deterministicMeasure;
@property (nonatomic, assign) BOOL autoLoadImages;
@property (nonatomic, assign) BOOL autoFlushInteractiveEvents;
@property (nonatomic, assign) BOOL enableSystemHaptics;
@property (nonatomic, strong, readonly) BasisUIBackend *backend;
@property (nonatomic, strong, nullable) NSBundle *assetBundle;
@property (atomic, copy, nullable) NSString *devAssetsDir;
#if TARGET_OS_SIMULATOR
@property (nonatomic, weak, nullable) BasisUIDevReplay *devReplayRecorder;
@property (nonatomic, assign) BOOL replaying;
#endif
@property (nonatomic, readonly) NSUInteger activeRegisteredImageCount;

@property (nonatomic, readonly) int32_t cfAllocCount;
@property (nonatomic, readonly) int32_t cfReleaseCount;
@property (nonatomic, readonly) int32_t canvasBackingAllocCount;
@property (nonatomic, readonly) int32_t canvasBackingReleaseCount;
@property (nonatomic, readonly) int32_t activeCanvasBackingCount;
@property (nonatomic, readonly) int32_t coreTextMeasureCount;
@property (nonatomic, readonly) int32_t coreTextDrawCount;
@property (nonatomic, readonly) int32_t reShapeDuringDrawCount;
@property (nonatomic, readonly) int32_t acceptedFrames;
@property (nonatomic, readonly) int32_t rejectedFrames;
@property (nonatomic, readonly) int32_t lastFrameOps;
@property (nonatomic, readonly) int32_t wakeReceivedCount;
@property (nonatomic, readonly) int32_t wakeFlushCount;
@property (nonatomic, readonly) int32_t hapticCount;
@property (nonatomic, readonly) int32_t lastHapticSeq;
@property (nonatomic, readonly) basis_ui_haptic_kind_t lastHapticKind;
@property (nonatomic, readonly) UIView *rootContainerView;
@property (nonatomic, readonly, nullable) UITapGestureRecognizer *keyboardDismissTapGesture;

- (instancetype)initWithHostGen:(int32_t)hostGen
                    poolStartId:(int32_t)poolStartId
              rootContainerView:(UIView *)rootContainerView
                        backend:(BasisUIBackend * _Nullable)backend NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithHostGen:(int32_t)hostGen
                    poolStartId:(int32_t)poolStartId
              rootContainerView:(UIView *)rootContainerView;
- (instancetype)init NS_UNAVAILABLE;

- (basis_text_pool_t *)textPool;
- (BasisUiCallbacks)callbacks;
- (BOOL)isPoolClean;
- (BOOL)isShapedTextIdLive:(int32_t)shapedTextId;
- (BOOL)getHolderCounts:(basis_text_holder_counts_t *)outCounts forShapedTextId:(int32_t)shapedTextId;
- (int32_t)acquireDrawTicket:(basis_draw_flight_ticket_t *)outTicket
                      forIds:(const int32_t *)ids
                       count:(size_t)count;
- (int32_t)finishDrawTicket:(basis_draw_flight_ticket_t *)ticket;
- (int32_t)statForInstance:(int32_t)instance field:(int32_t)field;
- (NSUInteger)activeViewCount;

- (int32_t)submitFrameBytes:(const uint8_t *)frame length:(int32_t)frameLen;
- (int32_t)tickInstance:(int32_t)instance;
- (int32_t)reconnectInstance:(int32_t)instance
                  newHostGen:(int32_t)newHostGen
                        size:(CGSize)size
                       scale:(double)scale
                    darkMode:(BOOL)darkMode
                    safeArea:(UIEdgeInsets)safeArea;
- (int32_t)reconnectInstanceExt:(int32_t)instance
                     newHostGen:(int32_t)newHostGen
                           size:(CGSize)size
                          scale:(double)scale
                       darkMode:(BOOL)darkMode
                       safeArea:(UIEdgeInsets)safeArea
                  keyboardInset:(double)keyboardInset
                      fontScale:(double)fontScale;
- (int32_t)disposeInstance:(int32_t)instance;
- (void)prepareWakeDrainForInstance:(int32_t)instance;
- (NSUInteger)reloadActiveAssets;
- (nullable NSString *)resolvedAssetPathForURI:(NSString *)uri;
#if TARGET_OS_SIMULATOR
- (void)appendDevViewSummaryJSON:(NSMutableString *)out maxNodes:(NSUInteger)maxNodes;
#endif

- (void)destroyAllViews;
- (size_t)deinitPool;

- (nullable BasisUINodeView *)viewForId:(int32_t)viewId;
- (nullable BasisUINodeView *)viewWithAccessibilityLabel:(NSString *)label;
- (nullable BasisUINodeView *)viewWithTestId:(NSString *)testId;

- (int32_t)enqueueEvent:(const basis_ui_uplink_event_t *)event forInstance:(int32_t)instance;
- (int32_t)enqueuePressForViewId:(int32_t)viewId instance:(int32_t)instance;
- (int32_t)enqueuePointerKind:(basis_ui_uplink_kind_t)kind
                       viewId:(int32_t)viewId
                        point:(CGPoint)point
                     instance:(int32_t)instance;
- (int32_t)enqueueImageLoadedForViewId:(int32_t)viewId
                             requestId:(int32_t)requestId
                                 width:(double)width
                                height:(double)height
                              instance:(int32_t)instance;
- (int32_t)enqueueImageFailedForViewId:(int32_t)viewId
                             requestId:(int32_t)requestId
                              instance:(int32_t)instance;
- (int32_t)enqueueEnvironmentDarkMode:(BOOL)darkMode
                                 size:(CGSize)size
                                scale:(double)scale
                             safeArea:(UIEdgeInsets)safeArea
                             instance:(int32_t)instance;
- (int32_t)enqueueEnvironmentDarkMode:(BOOL)darkMode
                                 size:(CGSize)size
                                scale:(double)scale
                             safeArea:(UIEdgeInsets)safeArea
                        keyboardInset:(double)keyboardInset
                            fontScale:(double)fontScale
                             instance:(int32_t)instance;
- (int32_t)enqueueNavTransactionForViewId:(int32_t)viewId
                                    phase:(basis_ui_nav_tx_phase_t)phase
                            transactionId:(int32_t)transactionId
                                 progress:(double)progress
                                 instance:(int32_t)instance;
- (int32_t)enqueueCanvasA11yActionForViewId:(int32_t)viewId
                                     action:(basis_ui_canvas_a11y_action_t)action
                                     itemId:(int32_t)itemId
                                   instance:(int32_t)instance;
- (int32_t)enqueueCanvasBackingLostForViewId:(int32_t)viewId
                                    instance:(int32_t)instance;
- (int32_t)dispatchCanvasPointerForViewId:(int32_t)viewId
                                pointerId:(int32_t)pointerId
                                     kind:(int32_t)kind
                                    point:(CGPoint)point
                                 instance:(int32_t)instance;
- (void)forceFullRedrawAllCanvasesForInstance:(int32_t)instance;
- (int32_t)enqueueScrollForViewId:(int32_t)viewId
                          offsetX:(double)offsetX
                          offsetY:(double)offsetY
                        viewportW:(double)viewportW
                        viewportH:(double)viewportH
                         dragging:(BOOL)dragging
                     decelerating:(BOOL)decelerating
                         instance:(int32_t)instance;
- (int32_t)enqueueTextInputSnapshotForViewId:(int32_t)viewId
                                     version:(int32_t)version
                                        text:(NSString *)text
                                    selStart:(int32_t)selStart
                                      selEnd:(int32_t)selEnd
                                 markedStart:(int32_t)markedStart
                                   markedEnd:(int32_t)markedEnd
                                     focused:(BOOL)focused
                                    instance:(int32_t)instance;
- (int32_t)enqueueTextInputFocusForViewId:(int32_t)viewId
                                  focused:(BOOL)focused
                                 instance:(int32_t)instance;
- (int32_t)enqueueTextInputSubmitForViewId:(int32_t)viewId
                                  instance:(int32_t)instance;
- (void)synchronizeDirtyInputsForInstance:(int32_t)instance;

- (void)renderTreeForCoreTextVerification;

- (NSString *)goldenStepJSONForStepName:(NSString *)stepName
                               accepted:(BOOL)accepted
                      layoutSolvesDelta:(int32_t)layoutSolvesDelta
                      textMeasuresDelta:(int32_t)textMeasuresDelta
                               frameOps:(int32_t)frameOps
                staleImageEventsIgnored:(int32_t)staleImageEventsIgnored;

- (NSString *)navCanvasGoldenStepJSONForStepName:(NSString *)stepName
                                         refHost:(BasisUIHost * _Nullable)refHost
                                        accepted:(BOOL)accepted
                               layoutSolvesDelta:(int32_t)layoutSolvesDelta
                               textMeasuresDelta:(int32_t)textMeasuresDelta
                                        frameOps:(int32_t)frameOps
                             pointerArbitrations:(NSArray<NSNumber *> * _Nullable)pointerArbitrations;

@end

@interface BasisUIHostViewController : UIViewController

@property (nonatomic, readonly, nullable) BasisUIHost *uiHost;
@property (nonatomic, readonly) int32_t instanceId;
@property (nonatomic, readonly) BOOL mounted;

#if TARGET_OS_SIMULATOR
@property (nonatomic, readonly) BOOL devModeEnabled;
@property (nonatomic, readonly, nullable) UIView *businessContainerView;
@property (nonatomic, copy, readonly, nullable) NSString *devPreviewDir;
@property (nonatomic, readonly) BOOL isErrorBannerVisible;
@property (nonatomic, copy, readonly, nullable) NSString *lastBuildErrorMessage;
@property (nonatomic, readonly) int32_t reloadRounds;
@property (nonatomic, readonly) int64_t lastAppliedSeq;
@property (nonatomic, readonly) int64_t lastAppliedAssetsSeq;
@property (nonatomic, readonly) int64_t lastAppliedCmdSeq;
@property (nonatomic, strong, readonly, nullable) BasisUIDevReplay *devReplayRecorder;
@property (nonatomic, strong, readonly, nullable) BasisUIDevHUDView *devHUDView;
@property (nonatomic, assign) BasisUIDevDarkModeOverride devDarkModeOverride;
@property (nonatomic, assign) double devFontScaleOverride;
@property (nonatomic, readonly) BOOL effectiveDarkMode;
@property (nonatomic, readonly) double effectiveFontScale;

- (void)enableDevModeWithPreviewDir:(NSString *)previewDir;
- (BOOL)processDevManifestAtPath:(NSString *)manifestPath;
- (BOOL)processDevCommandAtPath:(NSString *)cmdPath;
- (BOOL)resetDevStateAndRemount;
- (BOOL)hotSwapToDylibAtPath:(NSString *)dylibPath
                         seq:(int64_t)seq
                       error:(NSError * _Nullable * _Nullable)outError;
- (void)showBuildErrorBanner:(NSString *)message;
- (void)hideBuildErrorBanner;
#endif

- (BOOL)closeHost;
- (void)syncEnvironmentNow;

@end

NS_ASSUME_NONNULL_END
