#import <UIKit/UIKit.h>

#import "BasisUITextParagraph.h"
#import "BasisUIViews.h"

#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_wire.h"

NS_ASSUME_NONNULL_BEGIN

void BasisUIEnsureMoonBitInit(void);

@interface BasisUIHost : NSObject <BasisUIHostSink>

@property (nonatomic, readonly) int32_t hostGen;
@property (nonatomic, readonly) int32_t lastSeq;
@property (nonatomic, assign) int32_t activeInstance;
@property (nonatomic, assign) BOOL rejectNextFrame;
@property (nonatomic, assign) BOOL deterministicMeasure;
@property (nonatomic, assign) BOOL autoFlushInteractiveEvents;

@property (nonatomic, readonly) int32_t cfAllocCount;
@property (nonatomic, readonly) int32_t cfReleaseCount;
@property (nonatomic, readonly) int32_t coreTextMeasureCount;
@property (nonatomic, readonly) int32_t coreTextDrawCount;
@property (nonatomic, readonly) int32_t reShapeDuringDrawCount;
@property (nonatomic, readonly) int32_t acceptedFrames;
@property (nonatomic, readonly) int32_t rejectedFrames;
@property (nonatomic, readonly) int32_t lastFrameOps;
@property (nonatomic, readonly) UIView *rootContainerView;

- (instancetype)initWithHostGen:(int32_t)hostGen
                    poolStartId:(int32_t)poolStartId
              rootContainerView:(UIView *)rootContainerView NS_DESIGNATED_INITIALIZER;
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
- (int32_t)disposeInstance:(int32_t)instance;

- (void)destroyAllViews;
- (size_t)deinitPool;

- (nullable BasisUINodeView *)viewForId:(int32_t)viewId;
- (nullable BasisUINodeView *)viewWithAccessibilityLabel:(NSString *)label;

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
- (void)synchronizeDirtyInputsForInstance:(int32_t)instance;

- (void)renderTreeForCoreTextVerification;

- (NSString *)goldenStepJSONForStepName:(NSString *)stepName
                               accepted:(BOOL)accepted
                      layoutSolvesDelta:(int32_t)layoutSolvesDelta
                      textMeasuresDelta:(int32_t)textMeasuresDelta
                               frameOps:(int32_t)frameOps
                staleImageEventsIgnored:(int32_t)staleImageEventsIgnored;

@end

@interface BasisUIHostViewController : UIViewController

@property (nonatomic, readonly, nullable) BasisUIHost *uiHost;
@property (nonatomic, readonly) int32_t instanceId;
@property (nonatomic, readonly) BOOL mounted;

- (BOOL)closeHost;
- (void)syncEnvironmentNow;

@end

NS_ASSUME_NONNULL_END
