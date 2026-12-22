#import <Foundation/Foundation.h>

#include <TargetConditionals.h>

#if TARGET_OS_SIMULATOR

#include "basis_ui_wire.h"

NS_ASSUME_NONNULL_BEGIN

@class BasisUIHost;

FOUNDATION_EXPORT const NSUInteger BasisUIDevReplayMaxEvents;

typedef NS_ENUM(NSInteger, BasisUIDevReplayRecordOutcome) {
    BasisUIDevReplayRecordIgnored = 0,
    BasisUIDevReplayRecordAppended = 1,
    BasisUIDevReplayRecordCoalesced = 2,
    BasisUIDevReplayRecordCancelled = 3,
};

@interface BasisUIDevReplayEntry : NSObject

@property (nonatomic, readonly) BOOL isCanvasPointer;
@property (nonatomic, readonly) int32_t viewId;
@property (nonatomic, readonly) basis_ui_view_kind_t viewKind;
@property (nonatomic, copy, readonly) NSString *a11yLabel;
@property (nonatomic, readonly) basis_ui_uplink_kind_t eventKind;
@property (nonatomic, readonly) basis_ui_uplink_event_t event;
@property (nonatomic, copy, readonly, nullable) NSString *textValue;
@property (nonatomic, readonly) int32_t canvasPointerId;
@property (nonatomic, readonly) int32_t canvasPointerKind;
@property (nonatomic, readonly) double canvasX;
@property (nonatomic, readonly) double canvasY;

@end

@interface BasisUIDevReplay : NSObject

@property (nonatomic, assign, readonly) NSUInteger maxEvents;
@property (nonatomic, readonly) NSUInteger recordedCount;
@property (nonatomic, readonly) NSUInteger droppedCount;
@property (nonatomic, readonly) NSUInteger lastReplayedCount;
@property (nonatomic, readonly) NSUInteger lastSkippedCount;
@property (nonatomic, readonly) NSUInteger lastFallbackMatchCount;
@property (nonatomic, copy, readonly) NSArray<BasisUIDevReplayEntry *> *entries;

- (instancetype)initWithMaxEvents:(NSUInteger)maxEvents NS_DESIGNATED_INITIALIZER;
- (instancetype)init;

- (BasisUIDevReplayRecordOutcome)recordUplinkEvent:(const basis_ui_uplink_event_t *)event
                                          viewKind:(basis_ui_view_kind_t)viewKind
                                         a11yLabel:(NSString * _Nullable)a11yLabel;

- (BasisUIDevReplayRecordOutcome)recordCanvasPointerForViewId:(int32_t)viewId
                                                     viewKind:(basis_ui_view_kind_t)viewKind
                                                    a11yLabel:(NSString * _Nullable)a11yLabel
                                                    pointerId:(int32_t)pointerId
                                                         kind:(int32_t)kind
                                                            x:(double)x
                                                            y:(double)y;

- (void)clear;
- (void)resetLastReplayStats;

- (NSUInteger)replayIntoHost:(BasisUIHost *)host instance:(int32_t)instance;

+ (BOOL)isRecordableUplinkKind:(basis_ui_uplink_kind_t)kind;

@end

NS_ASSUME_NONNULL_END

#endif /* TARGET_OS_SIMULATOR */
