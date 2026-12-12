#import <UIKit/UIKit.h>
#include "basis.h"
#import <CoreText/CoreText.h>

@interface Paragraph : NSObject
@property(nonatomic, readonly) NSString *text;
@property(nonatomic, readonly) CTLineRef line;
@property(nonatomic, readonly) CGFloat baseline;
- (instancetype)initWithText:(NSString *)text size:(CGFloat)size;
@end

@interface CounterLabel : UIView
@property(nonatomic, strong) Paragraph *paragraph;
@property(nonatomic, readonly) NSInteger draws;
@property(nonatomic, readonly) NSInteger layouts;
@property(nonatomic) BOOL tinted;
@end

__attribute__((visibility("default")))
@interface CounterController : UIViewController
@property(nonatomic, readonly) UIView *column;
@property(nonatomic, readonly) UIButton *button;
@property(nonatomic, readonly) CounterLabel *label;
@property(nonatomic, readonly) NSDictionary<NSNumber *, Paragraph *> *paragraphs;
@property(nonatomic, readonly) NSUInteger commits;
@property(nonatomic, readonly) NSInteger measured;
@property(nonatomic, readonly) NSInteger retired;
@property(nonatomic, readonly) BOOL scheduled;
@property(nonatomic, readonly) NSUInteger frameWrites;
@property(nonatomic, readonly) NSUInteger inkWrites;
@property(nonatomic, readonly) NSUInteger freed;
@property(nonatomic, readonly) uint32_t generation;
@property(nonatomic, readonly) Paragraph *sharedTitle;
- (BOOL)beginDraw:(Paragraph *)paragraph;
- (BOOL)endDraw:(Paragraph *)paragraph;
- (BOOL)inheritSession:(CounterController *)old;
- (BOOL)send:(BasisEvent)kind caption:(NSString *)text;
- (BOOL)sendButton:(BasisEvent)kind generation:(uint32_t)generation
               tag:(uint32_t)tag sequence:(uint32_t)sequence;
// Returning NO while staging a label update rolls it back before publication.
- (BOOL)stageParagraph:(Paragraph *)paragraph;
- (BOOL)applyBatch:(const BasisBatch *)batch;
- (void)tint;
- (int)stat:(int)field;
- (BOOL)flush;
- (BOOL)close;
@end
