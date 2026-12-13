#import <UIKit/UIKit.h>
#include "basis.h"
@class CounterController;

// Frame in unscrolled content coordinates. Only the scroll view translates it.
__attribute__((visibility("default")))
@interface Chart : UIView
@property(nonatomic, readonly) NSUInteger layouts, measures, presentations, contacts;
@property(nonatomic, readonly) BOOL hasBacking;
- (instancetype)initWithController:(CounterController *)controller;
- (BOOL)present:(const CanvasBatch *)batch;
- (int)route:(CanvasInput)kind pointer:(int)pointer local:(CGPoint)point;
- (void)detach;
@end
