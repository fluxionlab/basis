#import <UIKit/UIKit.h>
#include "basis.h"
@class CounterController;

// Frame in unscrolled content coordinates. Only the scroll view translates it.
__attribute__((visibility("default")))
@interface Chart : UIView
@property(nonatomic, readonly) NSUInteger layouts, measures, presentations, contacts, textDraws;
@property(nonatomic, readonly) BOOL hasBacking;
- (instancetype)initWithController:(CounterController *)controller tag:(int)tag;
- (BOOL)stage:(const CanvasSurface *)batch;
- (void)publish:(const CanvasSurface *)batch;
- (void)discardBacking;
- (int)route:(CanvasInput)kind pointer:(int)pointer local:(CGPoint)point;
- (void)refreshElements;
- (void)focusOperations;
- (void)detach;
@end
