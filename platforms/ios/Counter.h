#import <UIKit/UIKit.h>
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
@end

@interface CounterController : UIViewController
@property(nonatomic, readonly) UIView *column;
@property(nonatomic, readonly) UIButton *button;
@property(nonatomic, readonly) CounterLabel *label;
@property(nonatomic, readonly) NSDictionary<NSNumber *, Paragraph *> *paragraphs;
@property(nonatomic, readonly) NSUInteger commits;
@property(nonatomic, readonly) NSInteger measured;
@property(nonatomic, readonly) NSInteger retired;
@property(nonatomic, readonly) BOOL scheduled;
- (BOOL)flush;
- (BOOL)close;
@end
