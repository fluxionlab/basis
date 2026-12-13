#import <UIKit/UIKit.h>
#include "basis.h"
#import "Editor.h"
#import "Passkey.h"
#import "Chart.h"
#import <CoreText/CoreText.h>

@interface Paragraph : NSObject
@property(nonatomic, readonly) NSInteger token, drawings;
@property(nonatomic, readonly) NSUInteger draws;
@property(nonatomic, readonly) NSString *text;
@property(nonatomic, readonly) CTLineRef line;
@property(nonatomic, readonly) CGFloat baseline, size;
@property(nonatomic, readonly) NSAttributedString *styled;
- (instancetype)initWithText:(NSString *)text size:(CGFloat)size;
@end

@interface CounterLabel : UIView
@property(nonatomic, strong) Paragraph *paragraph;
@property(nonatomic, readonly) NSInteger draws;
@property(nonatomic, readonly) NSInteger layouts;
@property(nonatomic) BOOL tinted;
@end

@class CounterController;

// The stationary overlay shields even the part of the list exposed by a pan.
__attribute__((visibility("default")))
@interface ArticleDetail : UIView <UIGestureRecognizerDelegate>
@property(nonatomic, weak, readonly) CounterController *owner;
@property(nonatomic, readonly) UIView *sheet;
@property(nonatomic, readonly) UIButton *back, *openDrawer;
@property(nonatomic, readonly) UIPanGestureRecognizer *drag;
- (BOOL)routeDrag:(UIGestureRecognizerState)state translation:(CGPoint)translation;
@property(nonatomic, readonly) UILabel *excerpt;
@property(nonatomic, readonly) UIScreenEdgePanGestureRecognizer *edge;
@property(nonatomic, readonly) int32_t page, transaction;
@property(nonatomic, readonly) CGFloat progress;
- (BOOL)routeEdge:(UIGestureRecognizerState)state translation:(CGPoint)translation;
- (BOOL)beginBack;
- (BOOL)progressBack:(CGFloat)fraction;
- (BOOL)endBack:(BOOL)commit;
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
@property(nonatomic, readonly) EditorColumn *editors;
// On the UI thread, select a positive business key, or zero to clear.
@property(nonatomic) int32_t oneTimeCodeKey;
// Pass the associated domain and the provisioned app's bundle identifier.
// Detaching a host cancels its request without invoking the completion.
- (void)signInWithDomain:(NSString *)domain application:(NSString *)bundleID
                 service:(id<BasisPasskeyService>)service completion:(BasisPasskeyCompletion)completion;
- (void)cancelPasskey;
@property(nonatomic, readonly) BOOL passkeyActive;
@property(nonatomic, readonly) ArticleDetail *detail, *drawer;
- (BOOL)sendBack:(EditorEvent)kind generation:(uint32_t)generation page:(int32_t)page
      transaction:(int32_t)transaction progress:(CGFloat)progress sequence:(uint32_t)sequence;
- (void)announceNavigation:(UIButton *)target;
@property(nonatomic, readonly) NSUInteger backDecisions, feedbackRequests;
- (BOOL)hasHaptics;
- (void)playFeedback;
@property(nonatomic, readonly) UILabel *headline;
@property(nonatomic, readonly) UIButton *preview;
@property(nonatomic, readonly) UIView *indicator;
@property(nonatomic, readonly) NSUInteger toolbarLayouts, toolbarMeasures;
@property(nonatomic, readonly) NSUInteger titleAdoptions, titleDraws, paragraphCount;
- (int32_t)editorFontScale;
- (BOOL)loadsSamplePicture;
// Supply local encoded data on the UI thread. A higher request supersedes
// the previous decode for article row 1. A failed decode keeps a placeholder.
- (BOOL)loadPicture:(NSData *)data request:(int32_t)request;
@property(nonatomic, readonly) UIImageView *illustration;
@property(nonatomic, readonly) UIImage *shownImage, *stagedImage;
@property(nonatomic, readonly) int32_t imageToken;
@property(nonatomic, readonly) NSUInteger backgroundDecodes, uiDeliveries;
- (BOOL)sendFontScale:(int32_t)permille;
- (BOOL)sendDocument:(EditorEvent)event;
@property(nonatomic, readonly) int32_t instance;
- (BOOL)move:(BasisEditorField *)field to:(int32_t)index;
- (BOOL)sendSnapshot:(const EditorValue *)value generation:(uint32_t)generation tag:(int32_t)tag;
- (UIEdgeInsets)editorSafeArea;
- (CGFloat)editorKeyboardOverlap;
@property(nonatomic, readonly) UIScrollView *chartPage;
@property(nonatomic, readonly) BOOL wantsChartCaption;
@property(nonatomic, readonly) Paragraph *canvasCandidate;
@property(nonatomic, readonly) NSUInteger graphReads, graphDrops;
- (int)captionInput:(CanvasInput)kind generation:(uint32_t)generation tag:(int)tag;
@property(nonatomic, readonly) Chart *chart, *board;
@property(nonatomic, readonly) UIStackView *boardTools;
- (int)boardInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer x:(double)x y:(double)y;
- (BOOL)loseBoard;
- (void)announceCanvasElement:(UIAccessibilityElement *)element;
- (CGFloat)displayScale;
- (void)updateViewport;
- (BOOL)applyCanvas:(const CanvasBatch *)batch;
- (int)chartInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer x:(double)x y:(double)y;
- (BOOL)applyEditors:(const EditorBatch *)batch;
- (BOOL)applyBatch:(const BasisBatch *)batch;
- (void)tint;
- (int)stat:(int)field;
- (BOOL)flush;
- (BOOL)close;
@end
