#import "BasisUIHost.h"

#import <ImageIO/ImageIO.h>

#include <inttypes.h>
#include <math.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if TARGET_OS_SIMULATOR
#include <sys/stat.h>
#include <unistd.h>
#endif

static NSInteger gBasisUiActiveCallDepth = 0;

void BasisUIEnsureMoonBitInit(void) {
    [[BasisUIBackend staticBackend] ensureMoonBitInitialized];
}

static NSString *stringFromUTF16LE(const uint8_t *bytes, int32_t units) {
    if (bytes == NULL || units <= 0) {
        return @"";
    }
    uint16_t stackBuf[128];
    uint16_t *buf = (units <= 128) ? stackBuf : (uint16_t *)malloc((size_t)units * sizeof(uint16_t));
    if (buf == NULL) {
        return @"";
    }
    for (int32_t i = 0; i < units; i++) {
        buf[i] = basis_ui_wire_read_u16_le(bytes + (size_t)i * 2U);
    }
    NSString *str = [[NSString alloc] initWithCharacters:buf length:(NSUInteger)units];
    if (buf != stackBuf) {
        free(buf);
    }
    return str ?: @"";
}

static BOOL pushI32(int32_t **arr, size_t *len, size_t *cap, int32_t val) {
    if (*len == *cap) {
        size_t nextCap = (*cap == 0U) ? 8U : (*cap * 2U);
        int32_t *next = (int32_t *)malloc(nextCap * sizeof(int32_t));
        if (next == NULL) {
            return NO;
        }
        if (*len > 0U && *arr != NULL) {
            memcpy(next, *arr, (*len) * sizeof(int32_t));
        }
        free(*arr);
        *arr = next;
        *cap = nextCap;
    }
    (*arr)[(*len)++] = val;
    return YES;
}

static void appendFixed2(NSMutableString *out, double value) {
    double safe = isfinite(value) ? value : 0.0;
    long long scaled = llround(safe * 100.0);
    BOOL neg = scaled < 0;
    unsigned long long absVal =
        neg ? (unsigned long long)(-scaled) : (unsigned long long)scaled;
    unsigned long long whole = absVal / 100ULL;
    unsigned int frac = (unsigned int)(absVal % 100ULL);
    if (neg) {
        [out appendString:@"-"];
    }
    [out appendFormat:@"%llu.%02u", whole, frac];
}

static void appendRGBAHex(NSMutableString *out, uint32_t rgba) {
    [out appendFormat:@"\"#%08" PRIx32 "\"", rgba];
}

static double sanitizeNonNegDoubleHost(double value) {
    return (isfinite(value) && value > 0.0) ? value : 0.0;
}

static void appendJSONString(NSMutableString *out, NSString *str) {
    [out appendString:@"\""];
    NSString *s = str ?: @"";
    NSUInteger len = s.length;
    NSUInteger runStart = 0;
    for (NSUInteger i = 0; i < len; i++) {
        unichar c = [s characterAtIndex:i];
        BOOL needsEscape = (c == '"' || c == '\\' || c == '\n' || c == '\r' || c == '\t' || c < 0x20);
        if (needsEscape) {
            if (i > runStart) {
                [out appendString:[s substringWithRange:NSMakeRange(runStart, i - runStart)]];
            }
            switch (c) {
                case '"':
                    [out appendString:@"\\\""];
                    break;
                case '\\':
                    [out appendString:@"\\\\"];
                    break;
                case '\n':
                    [out appendString:@"\\n"];
                    break;
                case '\r':
                    [out appendString:@"\\r"];
                    break;
                case '\t':
                    [out appendString:@"\\t"];
                    break;
                default:
                    [out appendFormat:@"\\u%04x", (unsigned int)c];
                    break;
            }
            runStart = i + 1;
        }
    }
    if (len > runStart) {
        [out appendString:[s substringWithRange:NSMakeRange(runStart, len - runStart)]];
    }
    [out appendString:@"\""];
}

@interface BasisUIWakeBox : NSObject {
@public
    _Atomic int32_t flushScheduled;
    _Atomic int32_t wakePending;
    _Atomic int32_t disposed;
    _Atomic int32_t wakeCount;
    _Atomic int32_t pendingInstance;
}
@property (atomic, weak, nullable) BasisUIHost *host;
@end

@implementation BasisUIWakeBox

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        atomic_init(&flushScheduled, 0);
        atomic_init(&wakePending, 0);
        atomic_init(&disposed, 0);
        atomic_init(&wakeCount, 0);
        atomic_init(&pendingInstance, 0);
    }
    return self;
}

@end

@interface BasisUIRegisteredImage : NSObject
@property (nonatomic, assign) int32_t imageId;
@property (nonatomic, assign) int32_t width;
@property (nonatomic, assign) int32_t height;
@property (nonatomic, strong) UIImage *uiImage;
@end

@implementation BasisUIRegisteredImage
@end

static dispatch_queue_t basisUIImageDecodeQueue(void) {
    static dispatch_queue_t queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(
            DISPATCH_QUEUE_CONCURRENT, QOS_CLASS_USER_INITIATED, 0);
        queue = dispatch_queue_create("lab.fluxion.basis.ui.image.decode", attr);
    });
    return queue;
}

static BOOL basisUIIsSafeRelativeAssetPath(NSString *relPath) {
    if (relPath == nil || relPath.length == 0U) {
        return NO;
    }
    if ([relPath hasPrefix:@"/"] || [relPath containsString:@"\\"]) {
        return NO;
    }
    for (NSUInteger i = 0U; i < relPath.length; i++) {
        if ([relPath characterAtIndex:i] == 0) {
            return NO;
        }
    }
    NSArray<NSString *> *components = [relPath componentsSeparatedByString:@"/"];
    if (components.count == 0U) {
        return NO;
    }
    for (NSString *part in components) {
        if (part.length == 0U || [part isEqualToString:@"."] || [part isEqualToString:@".."]) {
            return NO;
        }
    }
    return YES;
}

static BOOL basisUIParseStrictMemoryImageId(NSString *idStr, int32_t *outId) {
    if (idStr == nil || idStr.length == 0U || idStr.length > 10U || outId == NULL) {
        return NO;
    }
    uint64_t acc = 0ULL;
    for (NSUInteger i = 0U; i < idStr.length; i++) {
        unichar ch = [idStr characterAtIndex:i];
        if (ch < '0' || ch > '9') {
            return NO;
        }
        acc = acc * 10ULL + (uint64_t)(ch - '0');
        if (acc > (uint64_t)BASIS_UI_MAX_IMAGE_ID) {
            return NO;
        }
    }
    if (acc == 0ULL) {
        return NO;
    }
    *outId = (int32_t)acc;
    return YES;
}

static const uint64_t kBasisUIMaxDecodedImageBytes = 64ULL * 1024ULL * 1024ULL;

static BOOL basisUIImageDimensionsWithinBudget(uint64_t width, uint64_t height) {
    if (width == 0ULL || height == 0ULL ||
        width > (uint64_t)BASIS_UI_MAX_IMAGE_DIM ||
        height > (uint64_t)BASIS_UI_MAX_IMAGE_DIM) {
        return NO;
    }
    uint64_t decodedBytes = width * height * 4ULL;
    return decodedBytes > 0ULL && decodedBytes <= kBasisUIMaxDecodedImageBytes;
}

static BOOL basisUICheckImageSourceBounds(CGImageSourceRef src) {
    if (src == NULL) {
        return NO;
    }
    CFDictionaryRef props = CGImageSourceCopyPropertiesAtIndex(src, 0U, NULL);
    if (props == NULL) {
        return NO;
    }
    NSNumber *wNum = (__bridge NSNumber *)CFDictionaryGetValue(props, kCGImagePropertyPixelWidth);
    NSNumber *hNum = (__bridge NSNumber *)CFDictionaryGetValue(props, kCGImagePropertyPixelHeight);
    BOOL ok = NO;
    if ([wNum isKindOfClass:[NSNumber class]] && [hNum isKindOfClass:[NSNumber class]]) {
        int64_t w = wNum.longLongValue;
        int64_t h = hNum.longLongValue;
        if (w > 0 && h > 0) {
            ok = basisUIImageDimensionsWithinBudget((uint64_t)w, (uint64_t)h);
        }
    }
    CFRelease(props);
    return ok;
}

static UIImage * _Nullable basisUICreateImageFromRGBA8(
    const uint8_t *bytes,
    int32_t byteLen,
    int32_t width,
    int32_t height) {
    if (bytes == NULL || width <= 0 || height <= 0 ||
        !basisUIImageDimensionsWithinBudget((uint64_t)width, (uint64_t)height)) {
        return nil;
    }
    uint64_t expected = (uint64_t)width * (uint64_t)height * 4ULL;
    if (expected == 0ULL || (uint64_t)byteLen != expected) {
        return nil;
    }
    CFDataRef cfData = CFDataCreate(kCFAllocatorDefault, bytes, (CFIndex)byteLen);
    if (cfData == NULL) {
        return nil;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(cfData);
    CFRelease(cfData);
    if (provider == NULL) {
        return nil;
    }
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (cs == NULL) {
        CGDataProviderRelease(provider);
        return nil;
    }
    CGBitmapInfo info = (CGBitmapInfo)kCGImageAlphaLast | kCGBitmapByteOrder32Big;
    CGImageRef cgImg = CGImageCreate(
        (size_t)width,
        (size_t)height,
        8U,
        32U,
        (size_t)width * 4U,
        cs,
        info,
        provider,
        NULL,
        false,
        kCGRenderingIntentDefault);
    CGColorSpaceRelease(cs);
    CGDataProviderRelease(provider);
    if (cgImg == NULL) {
        return nil;
    }
    UIImage *img = [UIImage imageWithCGImage:cgImg scale:1.0 orientation:UIImageOrientationUp];
    CGImageRelease(cgImg);
    return img;
}

static UIImage * _Nullable basisUICreateImageFromEncodedData(NSData *data) {
    if (data == nil || data.length == 0U) {
        return nil;
    }
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (src == NULL) {
        return nil;
    }
    if (!basisUICheckImageSourceBounds(src)) {
        CFRelease(src);
        return nil;
    }
    NSDictionary *opts = @{
        (__bridge id)kCGImageSourceShouldCacheImmediately : @YES,
        (__bridge id)kCGImageSourceShouldCache : @YES,
    };
    CGImageRef cgImg = CGImageSourceCreateImageAtIndex(src, 0U, (__bridge CFDictionaryRef)opts);
    CFRelease(src);
    if (cgImg == NULL) {
        return nil;
    }
    size_t w = CGImageGetWidth(cgImg);
    size_t h = CGImageGetHeight(cgImg);
    if (!basisUIImageDimensionsWithinBudget((uint64_t)w, (uint64_t)h)) {
        CGImageRelease(cgImg);
        return nil;
    }
    UIImage *img = [UIImage imageWithCGImage:cgImg scale:1.0 orientation:UIImageOrientationUp];
    CGImageRelease(cgImg);
    return img;
}

static UIImage * _Nullable basisUICreateImageFromFilePath(NSString *filePath) {
    if (filePath == nil || filePath.length == 0U) {
        return nil;
    }
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:filePath isDirectory:&isDir] || isDir) {
        return nil;
    }
    NSURL *url = [NSURL fileURLWithPath:filePath isDirectory:NO];
    if (url == nil) {
        return nil;
    }
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (src == NULL) {
        return nil;
    }
    if (!basisUICheckImageSourceBounds(src)) {
        CFRelease(src);
        return nil;
    }
    NSDictionary *opts = @{
        (__bridge id)kCGImageSourceShouldCacheImmediately : @YES,
        (__bridge id)kCGImageSourceShouldCache : @YES,
    };
    CGImageRef cgImg = CGImageSourceCreateImageAtIndex(src, 0U, (__bridge CFDictionaryRef)opts);
    CFRelease(src);
    if (cgImg == NULL) {
        return nil;
    }
    size_t w = CGImageGetWidth(cgImg);
    size_t h = CGImageGetHeight(cgImg);
    if (!basisUIImageDimensionsWithinBudget((uint64_t)w, (uint64_t)h)) {
        CGImageRelease(cgImg);
        return nil;
    }
    UIImage *img = [UIImage imageWithCGImage:cgImg scale:1.0 orientation:UIImageOrientationUp];
    CGImageRelease(cgImg);
    return img;
}

static UIImage * _Nullable basisUICreateImageFromFilePathUncached(NSString *filePath) {
    if (filePath == nil || filePath.length == 0U) {
        return nil;
    }
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:filePath isDirectory:&isDir] || isDir) {
        return nil;
    }
    NSData *data = [NSData dataWithContentsOfFile:filePath options:NSDataReadingUncached error:nil];
    if (data == nil || data.length == 0U) {
        return nil;
    }
    return basisUICreateImageFromEncodedData(data);
}

static NSString * _Nullable basisUIResolveSafeFileInDir(
    NSString * _Nullable baseDir,
    NSString * _Nullable relPath) {
    if (baseDir == nil || baseDir.length == 0U || !basisUIIsSafeRelativeAssetPath(relPath)) {
        return nil;
    }
    NSString *rootResolved = [baseDir stringByResolvingSymlinksInPath];
    NSString *candidate = [rootResolved stringByAppendingPathComponent:relPath];
    NSString *candidateResolved = [candidate stringByResolvingSymlinksInPath];
    NSString *rootPrefix = [rootResolved hasSuffix:@"/"]
                               ? rootResolved
                               : [rootResolved stringByAppendingString:@"/"];
    if (![candidateResolved hasPrefix:rootPrefix]) {
        return nil;
    }
    return candidateResolved;
}

static NSString * _Nullable basisUIResolveAssetFilePath(
    NSString *relPath,
    NSString * _Nullable devAssetsDir,
    NSBundle * _Nullable bundle) {
    if (!basisUIIsSafeRelativeAssetPath(relPath)) {
        return nil;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    if (devAssetsDir.length > 0U) {
        NSString *devCandidate = basisUIResolveSafeFileInDir(devAssetsDir, relPath);
        BOOL isDir = NO;
        if (devCandidate != nil &&
            [fm fileExistsAtPath:devCandidate isDirectory:&isDir] &&
            !isDir) {
            return devCandidate;
        }
    }
    NSString *resRoot = bundle.resourcePath;
    if (resRoot.length > 0U) {
        NSString *assetsCandidate = [[resRoot stringByAppendingPathComponent:@"assets"]
            stringByAppendingPathComponent:relPath];
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:assetsCandidate isDirectory:&isDir] && !isDir) {
            return assetsCandidate;
        }
        NSString *rootCandidate = [resRoot stringByAppendingPathComponent:relPath];
        isDir = NO;
        if ([fm fileExistsAtPath:rootCandidate isDirectory:&isDir] && !isDir) {
            return rootCandidate;
        }
    }
    return nil;
}

@interface BasisUIHost () {
    basis_text_pool_t _pool;
    BOOL _poolInitialized;
    BOOL _inDraw;
    BOOL _applyingDownlinkFrame;
    BOOL _autoLoadImagesOverride;
    BOOL _autoLoadImagesValue;
    int32_t _activeInstance;
    int32_t _boundWakeInstance;
    BasisUIWakeBox *_wakeBox;
    int32_t _nextEventSeq;
    NSMutableDictionary<NSNumber *, BasisUINodeView *> *_viewsById;
    NSMutableOrderedSet<BasisUITextInputNodeView *> *_dirtyInputs;
    NSMutableDictionary<NSNumber *, NSNumber *> *_nextNavTxByViewId;
    NSMutableDictionary<NSNumber *, BasisUIRegisteredImage *> *_registeredImages;
    NSLock *_imageRegistryLock;
    NSUInteger _assetReloadGeneration;
    UITapGestureRecognizer *_keyboardDismissTapGesture;
}

@property (nonatomic, strong, readwrite) BasisUIBackend *backend;
@property (nonatomic, assign, readwrite) int32_t lastSeq;
@property (nonatomic, assign, readwrite) int32_t cfAllocCount;
@property (nonatomic, assign, readwrite) int32_t cfReleaseCount;
@property (nonatomic, assign, readwrite) int32_t canvasBackingAllocCount;
@property (nonatomic, assign, readwrite) int32_t canvasBackingReleaseCount;
@property (nonatomic, assign, readwrite) int32_t activeCanvasBackingCount;
@property (nonatomic, assign, readwrite) int32_t coreTextMeasureCount;
@property (nonatomic, assign, readwrite) int32_t coreTextDrawCount;
@property (nonatomic, assign, readwrite) int32_t reShapeDuringDrawCount;
@property (nonatomic, assign, readwrite) int32_t acceptedFrames;
@property (nonatomic, assign, readwrite) int32_t rejectedFrames;
@property (nonatomic, assign, readwrite) int32_t lastFrameOps;
@property (nonatomic, assign, readwrite) int32_t wakeFlushCount;
@property (nonatomic, assign, readwrite) int32_t hapticCount;
@property (nonatomic, assign, readwrite) int32_t lastHapticSeq;
@property (nonatomic, assign, readwrite) basis_ui_haptic_kind_t lastHapticKind;

- (BasisUiMeasureResult)handleMeasureUTF16:(const uint16_t *)utf16
                                    length:(int32_t)utf16Len
                                  fontSize:(double)fontSize
                               hasMaxWidth:(int32_t)hasMaxWidth
                                  maxWidth:(double)maxWidth
                                fontWeight:(int32_t)fontWeight
                                 textAlign:(int32_t)textAlign
                                  maxLines:(int32_t)maxLines
                                  ellipsis:(int32_t)ellipsis;
- (void)handleReleaseLayoutId:(int32_t)shapedTextId;
- (void)handlePhysicalDestroyId:(int32_t)shapedTextId nativeObj:(void *)nativeObj;
- (void)handleScheduledFlushForInstance:(int32_t)instance hadWake:(BOOL)hadWake;
- (void)unregisterWakeIfBoundToInstance:(int32_t)instance;
- (nullable BasisUIRegisteredImage *)copyRegisteredImageEntryForId:(int32_t)imageId;
- (void)clearRegisteredImages;
- (void)scheduleAsyncImageLoadForViewId:(int32_t)viewId
                              requestId:(int32_t)requestId
                                 source:(NSString *)source;
- (void)scheduleAutoFlushIfNeeded;

@end

static void basisUIScheduleCoalescedFlush(BasisUIWakeBox *box, int32_t instance, BOOL isWake) {
    if (box == nil || instance <= 0) {
        return;
    }
    if (atomic_load_explicit(&box->disposed, memory_order_acquire) != 0) {
        return;
    }
    if (isWake) {
        atomic_fetch_add_explicit(&box->wakeCount, 1, memory_order_relaxed);
        atomic_store_explicit(&box->wakePending, 1, memory_order_release);
    }
    atomic_store_explicit(&box->pendingInstance, instance, memory_order_release);
    if (atomic_exchange_explicit(&box->flushScheduled, 1, memory_order_acq_rel) != 0) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        atomic_store_explicit(&box->flushScheduled, 0, memory_order_release);
        int32_t hadWake = atomic_exchange_explicit(&box->wakePending, 0, memory_order_acq_rel);
        if (atomic_load_explicit(&box->disposed, memory_order_acquire) != 0) {
            return;
        }
        BasisUIHost *strongHost = box.host;
        if (strongHost == nil) {
            return;
        }
        int32_t targetInstance =
            atomic_load_explicit(&box->pendingInstance, memory_order_acquire);
        [strongHost handleScheduledFlushForInstance:targetInstance hadWake:(hadWake != 0)];
    });
}

static void basisUIWakeCB(void *ctx, int32_t instance) {
    if (ctx == NULL || instance <= 0) {
        return;
    }
    BasisUIWakeBox *box = (__bridge BasisUIWakeBox *)ctx;
    basisUIScheduleCoalescedFlush(box, instance, YES);
}

static void basisUIPoolDestroyFn(void *destroyCtx, int32_t shapedTextId, void *nativeObj) {
    BasisUIHost *host = (__bridge BasisUIHost *)destroyCtx;
    [host handlePhysicalDestroyId:shapedTextId nativeObj:nativeObj];
}

static BasisUiMeasureResult basisUIMeasureCB(
    void *ctx,
    const uint16_t *utf16,
    int32_t utf16Len,
    double fontSize,
    int32_t hasMaxWidth,
    double maxWidth,
    int32_t fontWeight,
    int32_t textAlign,
    int32_t maxLines,
    int32_t ellipsis) {
    BasisUIHost *host = (__bridge BasisUIHost *)ctx;
    return [host handleMeasureUTF16:utf16
                             length:utf16Len
                           fontSize:fontSize
                        hasMaxWidth:hasMaxWidth
                           maxWidth:maxWidth
                         fontWeight:fontWeight
                          textAlign:textAlign
                           maxLines:maxLines
                           ellipsis:ellipsis];
}

static void basisUIReleaseCB(void *ctx, int32_t shapedTextId) {
    BasisUIHost *host = (__bridge BasisUIHost *)ctx;
    [host handleReleaseLayoutId:shapedTextId];
}

static int32_t basisUISubmitCB(void *ctx, const uint8_t *frame, int32_t frameLen) {
    BasisUIHost *host = (__bridge BasisUIHost *)ctx;
    return [host submitFrameBytes:frame length:frameLen];
}

@implementation BasisUIHost

@synthesize activeInstance = _activeInstance;

- (instancetype)initWithHostGen:(int32_t)hostGen
                    poolStartId:(int32_t)poolStartId
              rootContainerView:(UIView *)rootContainerView {
    return [self initWithHostGen:hostGen
                     poolStartId:poolStartId
               rootContainerView:rootContainerView
                         backend:nil];
}

- (instancetype)initWithHostGen:(int32_t)hostGen
                    poolStartId:(int32_t)poolStartId
              rootContainerView:(UIView *)rootContainerView
                        backend:(BasisUIBackend * _Nullable)backend {
    self = [super init];
    if (self != nil) {
        _backend = backend ?: [BasisUIBackend staticBackend];
        [_backend ensureMoonBitInitialized];
        _hostGen = hostGen;
        _lastSeq = 0;
        _nextEventSeq = 1;
        _enableSystemHaptics = YES;
        _lastHapticKind = BASIS_UI_HAPTIC_NONE;
        _rootContainerView = rootContainerView;
        _wakeBox = [[BasisUIWakeBox alloc] init];
        _wakeBox.host = self;
        _viewsById = [NSMutableDictionary dictionary];
        _dirtyInputs = [NSMutableOrderedSet orderedSet];
        _nextNavTxByViewId = [NSMutableDictionary dictionary];
        _registeredImages = [NSMutableDictionary dictionary];
        _imageRegistryLock = [[NSLock alloc] init];
        _assetReloadGeneration = 0U;
        _assetBundle = [NSBundle mainBundle];
        int32_t rc = basis_text_pool_init(
            &_pool, poolStartId, basisUIPoolDestroyFn, (__bridge void *)self);
        _poolInitialized = (rc == BASIS_TEXT_POOL_OK);
        if (_rootContainerView != nil) {
            UITapGestureRecognizer *dismissTap =
                [[UITapGestureRecognizer alloc] initWithTarget:self
                                                        action:@selector(handleKeyboardDismissTap:)];
            dismissTap.cancelsTouchesInView = NO;
            dismissTap.delaysTouchesBegan = NO;
            dismissTap.delaysTouchesEnded = NO;
            dismissTap.delegate = self;
            [_rootContainerView addGestureRecognizer:dismissTap];
            _keyboardDismissTapGesture = dismissTap;
        }
    }
    return self;
}

- (nullable UITapGestureRecognizer *)keyboardDismissTapGesture {
    return _keyboardDismissTapGesture;
}

- (void)handleKeyboardDismissTap:(UITapGestureRecognizer *)gesture {
    if (gesture == _keyboardDismissTapGesture &&
        gesture.state == UIGestureRecognizerStateEnded) {
        [_rootContainerView endEditing:YES];
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer != _keyboardDismissTapGesture) {
        return YES;
    }
    UIView *cur = touch.view;
    while (cur != nil) {
        if ([cur isKindOfClass:[BasisUITextInputNodeView class]] ||
            [cur isKindOfClass:[UITextField class]] ||
            [cur isKindOfClass:[UITextView class]] ||
            [cur isKindOfClass:[BasisUIButtonView class]] ||
            [cur isKindOfClass:[BasisUIPressableView class]] ||
            [cur isKindOfClass:[UIControl class]]) {
            return NO;
        }
        if (cur == _rootContainerView) {
            break;
        }
        cur = cur.superview;
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)otherGestureRecognizer {
    (void)otherGestureRecognizer;
    return (gestureRecognizer == _keyboardDismissTapGesture);
}

- (void)dealloc {
    if (_wakeBox != nil) {
        atomic_store_explicit(&_wakeBox->disposed, 1, memory_order_release);
        _wakeBox.host = nil;
    }
    [self deinitPool];
}

- (BOOL)autoLoadImages {
    return _autoLoadImagesOverride ? _autoLoadImagesValue : !self.deterministicMeasure;
}

- (void)setAutoLoadImages:(BOOL)autoLoadImages {
    _autoLoadImagesOverride = YES;
    _autoLoadImagesValue = autoLoadImages;
}

- (NSUInteger)activeRegisteredImageCount {
    [_imageRegistryLock lock];
    NSUInteger count = _registeredImages.count;
    [_imageRegistryLock unlock];
    return count;
}

- (nullable BasisUIRegisteredImage *)copyRegisteredImageEntryForId:(int32_t)imageId {
    if (imageId <= 0) {
        return nil;
    }
    [_imageRegistryLock lock];
    BasisUIRegisteredImage *entry = _registeredImages[@(imageId)];
    [_imageRegistryLock unlock];
    return entry;
}

- (nullable UIImage *)registeredImageForId:(int32_t)imageId {
    return [self copyRegisteredImageEntryForId:imageId].uiImage;
}

- (void)clearRegisteredImages {
    [_imageRegistryLock lock];
    [_registeredImages removeAllObjects];
    [_imageRegistryLock unlock];
}

- (nullable NSString *)resolvedAssetPathForURI:(NSString *)uri {
    if (uri == nil || ![uri hasPrefix:@"asset://"]) {
        return nil;
    }
    NSString *relPath = [uri substringFromIndex:8U];
    return basisUIResolveAssetFilePath(
        relPath, self.devAssetsDir, self.assetBundle ?: [NSBundle mainBundle]);
}

#if TARGET_OS_SIMULATOR
static const char *basisUIViewKindShortName(basis_ui_view_kind_t kind) {
    switch (kind) {
        case BASIS_UI_VIEW_COLUMN: return "column";
        case BASIS_UI_VIEW_ROW: return "row";
        case BASIS_UI_VIEW_STACK: return "stack";
        case BASIS_UI_VIEW_BOX: return "box";
        case BASIS_UI_VIEW_TEXT: return "text";
        case BASIS_UI_VIEW_BUTTON: return "button";
        case BASIS_UI_VIEW_IMAGE: return "image";
        case BASIS_UI_VIEW_SCROLL_VIEW: return "scroll";
        case BASIS_UI_VIEW_TEXT_FIELD: return "text_field";
        case BASIS_UI_VIEW_MULTILINE_TEXT_FIELD: return "multiline_text_field";
        case BASIS_UI_VIEW_NAVIGATION_STACK: return "nav_stack";
        case BASIS_UI_VIEW_BOTTOM_SHEET: return "bottom_sheet";
        case BASIS_UI_VIEW_CANVAS_VIEW: return "canvas";
        case BASIS_UI_VIEW_MODAL_DIALOG: return "modal_dialog";
        case BASIS_UI_VIEW_PRESSABLE: return "pressable";
    }
    return "unknown";
}

- (void)appendDevViewSummaryJSON:(NSMutableString *)out maxNodes:(NSUInteger)maxNodes {
    NSArray<NSNumber *> *sortedIds =
        [[_viewsById allKeys] sortedArrayUsingSelector:@selector(compare:)];
    [out appendString:@"["];
    NSUInteger emitted = 0U;
    for (NSNumber *key in sortedIds) {
        if (emitted >= maxNodes) {
            break;
        }
        BasisUINodeView *node = _viewsById[key];
        if (node == nil) {
            continue;
        }
        if (emitted > 0U) {
            [out appendString:@","];
        }
        uint32_t bgRGBA = BasisUIRGBAFromUIColor(node.backgroundColor);
        [out appendFormat:@"{\"id\":%" PRId32 ",\"kind\":\"%s\",\"label\":",
                          node.viewId,
                          basisUIViewKindShortName(node.viewKind)];
        appendJSONString(out, node.accessibilityLabel ?: @"");
        [out appendString:@",\"bg\":"];
        appendRGBAHex(out, bgRGBA);
        uint32_t borderRGBA = BasisUIRGBAFromCGColor(node.layer.borderColor);
        [out appendString:@",\"border\":"];
        appendRGBAHex(out, borderRGBA);
        [out appendString:@",\"border_width\":"];
        appendFixed2(out, (double)node.layer.borderWidth);
        [out appendString:@",\"corner_radius\":"];
        appendFixed2(out, (double)node.layer.cornerRadius);
        [out appendString:@",\"opacity\":"];
        appendFixed2(out, (double)node.alpha);
        [out appendFormat:@",\"isolated\":%s,\"hidden\":%s,\"frame_x\":",
                          node.a11yIsolated ? "true" : "false",
                          node.hidden ? "true" : "false"];
        appendFixed2(out, (double)node.frame.origin.x);
        [out appendString:@",\"frame_y\":"];
        appendFixed2(out, (double)node.frame.origin.y);
        [out appendString:@",\"frame_w\":"];
        appendFixed2(out, (double)node.frame.size.width);
        [out appendString:@",\"frame_h\":"];
        appendFixed2(out, (double)node.frame.size.height);
        if ([node isKindOfClass:[BasisUITextView class]]) {
            BasisUITextView *tv = (BasisUITextView *)node;
            [out appendString:@",\"text\":"];
            appendJSONString(out, tv.renderedText ?: @"");
            [out appendString:@",\"text_color\":"];
            appendRGBAHex(out, tv.textRGBA);
            [out appendString:@",\"font_size\":"];
            appendFixed2(out, tv.fontSize);
        } else if ([node isKindOfClass:[BasisUITextInputNodeView class]]) {
            BasisUITextInputNodeView *inp = (BasisUITextInputNodeView *)node;
            BasisUITextInputSnapshot *snap = [inp captureLiveSnapshot];
            [out appendString:@",\"text\":"];
            appendJSONString(out, snap.text ?: @"");
            [out appendFormat:@",\"focused\":%s,\"sel_start\":%" PRId32
                              @",\"sel_end\":%" PRId32 ",\"version\":%" PRId32,
                              snap.focused ? "true" : "false",
                              snap.selStart,
                              snap.selEnd,
                              inp.localVersion];
        } else if ([node isKindOfClass:[BasisUIScrollView class]]) {
            BasisUIScrollView *sv = (BasisUIScrollView *)node;
            CGPoint off = sv.scrollView.contentOffset;
            CGSize csz = sv.scrollView.contentSize;
            [out appendString:@",\"offset_x\":"];
            appendFixed2(out, (double)off.x);
            [out appendString:@",\"offset_y\":"];
            appendFixed2(out, (double)off.y);
            [out appendString:@",\"content_w\":"];
            appendFixed2(out, (double)csz.width);
            [out appendString:@",\"content_h\":"];
            appendFixed2(out, (double)csz.height);
        } else if ([node isKindOfClass:[BasisUINavOverlayNodeView class]]) {
            BasisUINavOverlayNodeView *nav = (BasisUINavOverlayNodeView *)node;
            BOOL sheetOpen = (nav.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0;
            BOOL modalIso = (nav.navFlags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
            [out appendFormat:@",\"nav_active_page\":%" PRId32 ",\"nav_tx_id\":%" PRId32
                              @",\"nav_flags\":%" PRId32 ",\"sheet_open\":%s,\"modal_isolate\":%s"
                              @",\"nav_progress\":",
                              nav.navActivePageViewId,
                              nav.navTransactionId,
                              nav.navFlags,
                              sheetOpen ? "true" : "false",
                              modalIso ? "true" : "false"];
            appendFixed2(out, nav.navProgress);
        } else if ([node isKindOfClass:[BasisUIImageView class]]) {
            BasisUIImageView *iv = (BasisUIImageView *)node;
            int w = 0;
            int h = 0;
            if (iv.loadedImage != nil && iv.loadedImage.CGImage != NULL) {
                w = (int)CGImageGetWidth(iv.loadedImage.CGImage);
                h = (int)CGImageGetHeight(iv.loadedImage.CGImage);
            }
            [out appendString:@",\"src\":"];
            appendJSONString(out, iv.imageSource ?: @"");
            [out appendFormat:@",\"w\":%d,\"h\":%d", w, h];
        }
        [out appendString:@"}"];
        emitted += 1U;
    }
    [out appendString:@"]"];
}
#endif

- (NSUInteger)reloadActiveAssets {
    _assetReloadGeneration += 1U;
    NSMutableArray<BasisUIImageView *> *assetViews = [NSMutableArray array];
    for (NSNumber *key in _viewsById) {
        BasisUINodeView *node = _viewsById[key];
        if ([node isKindOfClass:[BasisUIImageView class]]) {
            BasisUIImageView *iv = (BasisUIImageView *)node;
            if (iv.imageRequestId > 0 && [iv.imageSource hasPrefix:@"asset://"]) {
                [assetViews addObject:iv];
            }
        }
    }
    [assetViews sortUsingComparator:^NSComparisonResult(BasisUIImageView *a, BasisUIImageView *b) {
        if (a.viewId < b.viewId) {
            return NSOrderedAscending;
        }
        if (a.viewId > b.viewId) {
            return NSOrderedDescending;
        }
        return NSOrderedSame;
    }];
    for (BasisUIImageView *iv in assetViews) {
        [self scheduleAsyncImageLoadForViewId:iv.viewId
                                    requestId:iv.imageRequestId
                                       source:iv.imageSource];
    }
    return assetViews.count;
}

- (void)scheduleAsyncImageLoadForViewId:(int32_t)viewId
                              requestId:(int32_t)requestId
                                 source:(NSString *)source {
    if (_wakeBox == nil ||
        atomic_load_explicit(&_wakeBox->disposed, memory_order_acquire) != 0) {
        return;
    }
    BasisUIWakeBox *box = _wakeBox;
    int32_t capturedHostGen = self.hostGen;
    NSUInteger capturedAssetGen = _assetReloadGeneration;
    NSString *capturedSource = [source ?: @"" copy];
    NSBundle *capturedBundle = self.assetBundle ?: [NSBundle mainBundle];
    NSString *capturedDevAssetsDir = self.devAssetsDir;
    BOOL isAssetSource = [capturedSource hasPrefix:@"asset://"];

    dispatch_async(basisUIImageDecodeQueue(), ^{
        if (atomic_load_explicit(&box->disposed, memory_order_acquire) != 0) {
            return;
        }
        UIImage *decodedImage = nil;
        double logicalW = 0.0;
        double logicalH = 0.0;

        @autoreleasepool {
            if ([capturedSource hasPrefix:@"memory://"]) {
                NSString *idStr = [capturedSource substringFromIndex:9U];
                int32_t imageId = 0;
                if (basisUIParseStrictMemoryImageId(idStr, &imageId)) {
                    BasisUIHost *h = box.host;
                    if (h != nil) {
                        BasisUIRegisteredImage *entry = [h copyRegisteredImageEntryForId:imageId];
                        if (entry != nil && entry.uiImage != nil) {
                            decodedImage = entry.uiImage;
                            logicalW = (double)entry.width;
                            logicalH = (double)entry.height;
                        }
                    }
                }
            } else if (isAssetSource) {
                NSString *relPath = [capturedSource substringFromIndex:8U];
                NSString *resolvedPath =
                    basisUIResolveAssetFilePath(relPath, capturedDevAssetsDir, capturedBundle);
                if (resolvedPath != nil) {
                    decodedImage = (capturedDevAssetsDir.length > 0U)
                                       ? basisUICreateImageFromFilePathUncached(resolvedPath)
                                       : basisUICreateImageFromFilePath(resolvedPath);
                    if (decodedImage != nil && decodedImage.CGImage != NULL) {
                        logicalW = (double)CGImageGetWidth(decodedImage.CGImage);
                        logicalH = (double)CGImageGetHeight(decodedImage.CGImage);
                    }
                }
            } else if ([capturedSource hasPrefix:@"file:///"]) {
                NSString *rawPath = [capturedSource substringFromIndex:7U];
                NSString *decodedPath = [rawPath stringByRemovingPercentEncoding] ?: rawPath;
                if ([decodedPath hasPrefix:@"/"] && ![decodedPath containsString:@"\0"]) {
                    decodedImage = basisUICreateImageFromFilePath(decodedPath);
                    if (decodedImage != nil && decodedImage.CGImage != NULL) {
                        logicalW = (double)CGImageGetWidth(decodedImage.CGImage);
                        logicalH = (double)CGImageGetHeight(decodedImage.CGImage);
                    }
                }
            }
            // All other schemes (e.g. avatar://, http://, https://) perform zero network access
            // and fall through with decodedImage == nil -> async IMAGE_FAILED on main queue (N-01).
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (atomic_load_explicit(&box->disposed, memory_order_acquire) != 0) {
                return;
            }
            BasisUIHost *strongHost = box.host;
            if (strongHost == nil || strongHost.hostGen != capturedHostGen) {
                return;
            }
            if (isAssetSource && strongHost->_assetReloadGeneration != capturedAssetGen) {
                return;
            }
            BasisUINodeView *node = strongHost->_viewsById[@(viewId)];
            if (![node isKindOfClass:[BasisUIImageView class]]) {
                return;
            }
            BasisUIImageView *imgView = (BasisUIImageView *)node;
            if (imgView.imageRequestId != requestId ||
                ![imgView.imageSource isEqualToString:capturedSource]) {
                return;
            }
            if (decodedImage != nil && logicalW > 0.0 && logicalH > 0.0) {
                imgView.loadedImage = decodedImage;
                [imgView setNeedsDisplay];
                if ([capturedSource hasPrefix:@"asset://"]) {
                    const char *srcUtf8 = capturedSource.UTF8String ?: "";
                    printf("BASIS_UI_IOS_ASSET_LOADED source=%s width=%d height=%d\n",
                           srcUtf8,
                           (int)llround(logicalW),
                           (int)llround(logicalH));
                    fflush(stdout);
                }
                if (strongHost.activeInstance > 0) {
                    int32_t ok = [strongHost enqueueImageLoadedForViewId:viewId
                                                               requestId:requestId
                                                                   width:logicalW
                                                                  height:logicalH
                                                                instance:strongHost.activeInstance];
                    if (ok == 1) {
                        [strongHost scheduleAutoFlushIfNeeded];
                    }
                }
            } else {
                imgView.loadedImage = nil;
                [imgView setNeedsDisplay];
                if ([capturedSource hasPrefix:@"asset://"]) {
                    const char *srcUtf8 = capturedSource.UTF8String ?: "";
                    printf("BASIS_UI_IOS_ASSET_FAILED source=%s\n", srcUtf8);
                    fflush(stdout);
                }
                if (strongHost.activeInstance > 0) {
                    int32_t ok = [strongHost enqueueImageFailedForViewId:viewId
                                                               requestId:requestId
                                                                instance:strongHost.activeInstance];
                    if (ok == 1) {
                        [strongHost scheduleAutoFlushIfNeeded];
                    }
                }
            }
        });
    });
}

- (int32_t)wakeReceivedCount {
    return (_wakeBox != nil)
               ? atomic_load_explicit(&_wakeBox->wakeCount, memory_order_acquire)
               : 0;
}

- (void)unregisterWakeIfBoundToInstance:(int32_t)instance {
    if (_boundWakeInstance <= 0 || _wakeBox == nil) {
        return;
    }
    if (instance > 0 && _boundWakeInstance != instance) {
        return;
    }
    int32_t bound = _boundWakeInstance;
    _boundWakeInstance = 0;
    if (_backend->fn_basis_ui_unregister_wake != NULL) {
        _backend->fn_basis_ui_unregister_wake(bound, (__bridge void *)_wakeBox);
    }
}

- (void)prepareWakeDrainForInstance:(int32_t)instance {
    if (_wakeBox != nil) {
        atomic_store_explicit(&_wakeBox->disposed, 1, memory_order_release);
        _wakeBox.host = nil;
    }
    _boundWakeInstance = 0;
    _activeInstance = 0;
    if (instance > 0 && _backend->fn_basis_ui_unregister_wake_all != NULL) {
        _backend->fn_basis_ui_unregister_wake_all(instance);
    }
}

- (void)setActiveInstance:(int32_t)activeInstance {
    int32_t normalized = (activeInstance > 0) ? activeInstance : 0;
    if (_activeInstance == normalized && _boundWakeInstance == normalized) {
        return;
    }
    int32_t oldBound = _boundWakeInstance;
    _activeInstance = normalized;
    if (oldBound > 0 && oldBound != normalized) {
        _boundWakeInstance = 0;
        if (_backend->fn_basis_ui_unregister_wake != NULL) {
            _backend->fn_basis_ui_unregister_wake(oldBound, (__bridge void *)_wakeBox);
        }
    }
    if (normalized > 0 &&
        _wakeBox != nil &&
        atomic_load_explicit(&_wakeBox->disposed, memory_order_acquire) == 0 &&
        _backend->fn_basis_ui_register_wake != NULL) {
        _boundWakeInstance = normalized;
        _backend->fn_basis_ui_register_wake(normalized, basisUIWakeCB, (__bridge void *)_wakeBox);
    }
}

- (basis_text_pool_t *)textPool {
    return &_pool;
}

- (BasisUiCallbacks)callbacks {
    BasisUiCallbacks cb;
    cb.context = (__bridge void *)self;
    cb.measure = basisUIMeasureCB;
    cb.release = basisUIReleaseCB;
    cb.submit = basisUISubmitCB;
    return cb;
}

- (BOOL)isPoolClean {
    return _poolInitialized && basis_text_pool_is_clean(&_pool) == 1;
}

- (BOOL)isShapedTextIdLive:(int32_t)shapedTextId {
    return _poolInitialized && basis_text_pool_is_live(&_pool, shapedTextId) == 1;
}

- (BOOL)getHolderCounts:(basis_text_holder_counts_t *)outCounts forShapedTextId:(int32_t)shapedTextId {
    return _poolInitialized && basis_text_pool_get_holders(&_pool, shapedTextId, outCounts) == 1;
}

- (int32_t)acquireDrawTicket:(basis_draw_flight_ticket_t *)outTicket
                      forIds:(const int32_t *)ids
                       count:(size_t)count {
    if (!_poolInitialized) {
        return BASIS_TEXT_POOL_ERR_INVALID_ARG;
    }
    return basis_text_pool_acquire_draw_ticket(&_pool, ids, count, outTicket);
}

- (int32_t)finishDrawTicket:(basis_draw_flight_ticket_t *)ticket {
    if (!_poolInitialized) {
        return BASIS_TEXT_POOL_ERR_INVALID_ARG;
    }
    return basis_text_pool_finish_draw_ticket(&_pool, ticket);
}

- (int32_t)statForInstance:(int32_t)instance field:(int32_t)field {
    if (_backend->fn_basis_ui_stat == NULL) {
        return 0;
    }
    return _backend->fn_basis_ui_stat(instance, field);
}

- (NSUInteger)activeViewCount {
    return _viewsById.count;
}

- (void)handlePhysicalDestroyId:(int32_t)shapedTextId nativeObj:(void *)nativeObj {
    (void)shapedTextId;
    BasisUICoreTextParagraph *para = (BasisUICoreTextParagraph *)nativeObj;
    if (para != NULL) {
        BasisUICoreTextParagraphDestroy(para);
    }
    self.cfReleaseCount += 1;
}

- (BasisUiMeasureResult)handleMeasureUTF16:(const uint16_t *)utf16
                                    length:(int32_t)utf16Len
                                  fontSize:(double)fontSize
                               hasMaxWidth:(int32_t)hasMaxWidth
                                  maxWidth:(double)maxWidth
                                fontWeight:(int32_t)fontWeight
                                 textAlign:(int32_t)textAlign
                                  maxLines:(int32_t)maxLines
                                  ellipsis:(int32_t)ellipsis {
    BasisUiMeasureResult res = {0};
    if (!_poolInitialized || utf16Len < 0 || !isfinite(fontSize) || fontSize <= 0.0) {
        return res;
    }
    if (_inDraw) {
        self.reShapeDuringDrawCount += 1;
    }

    BasisUICoreTextParagraph *para = BasisUICoreTextParagraphCreateStyled(
        utf16,
        utf16Len,
        fontSize,
        hasMaxWidth != 0,
        maxWidth,
        fontWeight,
        textAlign,
        maxLines,
        ellipsis != 0);
    if (para == NULL) {
        return res;
    }

    int32_t shapedId = basis_text_pool_alloc(&_pool, para);
    if (shapedId <= 0) {
        BasisUICoreTextParagraphDestroy(para);
        return res;
    }

    self.cfAllocCount += 1;
    self.coreTextMeasureCount += 1;

    res.id = shapedId;
    if (self.deterministicMeasure) {
        // Still allocates and renders the real CoreText paragraph above, while
        // supplying deterministic metrics for exact cross-host golden reconciliation.
        double weightFactor = 1.0;
        if (fontWeight >= 700) {
            weightFactor = 1.08;
        } else if (fontWeight >= 600) {
            weightFactor = 1.05;
        } else if (fontWeight >= 500) {
            weightFactor = 1.025;
        }
        double rawW = (double)utf16Len * fontSize * 0.5 * weightFactor;
        double lineH = fontSize * 1.25;
        double w = rawW;
        int32_t lines = 1;
        if (hasMaxWidth != 0 && maxWidth > 0.0 && rawW > maxWidth) {
            double rawLines = ceil(rawW / maxWidth);
            int32_t n = 1;
            if (!isfinite(rawLines) || rawLines >= (double)INT32_MAX) {
                n = INT32_MAX;
            } else if (rawLines > 1.0) {
                n = (int32_t)rawLines;
            }
            w = maxWidth;
            lines = n;
        }
        if (maxLines > 0 && lines > maxLines) {
            lines = maxLines;
        }
        res.width = w;
        res.height = lineH * (double)lines;
        res.first_baseline = fontSize;
        res.last_baseline = fontSize + lineH * (double)(lines - 1);
        res.line_count = lines;
    } else {
        res.width = para->width;
        res.height = para->height;
        res.first_baseline = para->firstBaseline;
        res.last_baseline = para->lastBaseline;
        res.line_count = para->lineCount;
    }
    return res;
}

- (void)handleReleaseLayoutId:(int32_t)shapedTextId {
    if (!_poolInitialized) {
        return;
    }
    (void)basis_text_pool_release_layout(&_pool, shapedTextId);
}

- (int32_t)submitFrameBytes:(const uint8_t *)frame length:(int32_t)frameLen {
    if (!_poolInitialized || frame == NULL || frameLen < 0) {
        return 0;
    }
    basis_ui_frame_header_t hdr;
    if (basis_ui_wire_validate_frame(frame, (size_t)frameLen, &hdr) != BASIS_UI_WIRE_OK) {
        return 0;
    }
    if (hdr.host_gen != self.hostGen || hdr.frame_seq <= self.lastSeq) {
        return 0;
    }
    BOOL isFullSync = (hdr.flags & BASIS_UI_FLAG_FULL_SYNC) != 0;
    if (!isFullSync && hdr.base_seq != self.lastSeq) {
        return 0;
    }

    // Phase A: Stage all candidate ShapedTextIds before rejection or view mutation.
    int32_t *staged = NULL;
    size_t stagedCount = 0U;
    size_t stagedCap = 0U;
    basis_ui_wire_cursor_t cur;
    if (basis_ui_wire_cursor_init(&cur, frame, (size_t)frameLen) != BASIS_UI_WIRE_OK) {
        return 0;
    }
    basis_ui_downlink_op_t op;
    int32_t step = 0;
    while ((step = basis_ui_wire_next_op(&cur, &op)) == 1) {
        if (op.opcode == BASIS_UI_OP_SET_SHAPED_TEXT && op.shaped_text_id > 0) {
            if (basis_text_pool_stage_candidate(&_pool, op.shaped_text_id) != BASIS_TEXT_POOL_OK) {
                for (size_t i = 0; i < stagedCount; i++) {
                    (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
                }
                free(staged);
                return 0;
            }
            if (!pushI32(&staged, &stagedCount, &stagedCap, op.shaped_text_id)) {
                (void)basis_text_pool_cancel_candidate(&_pool, op.shaped_text_id);
                for (size_t i = 0; i < stagedCount; i++) {
                    (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
                }
                free(staged);
                return 0;
            }
        } else if (op.opcode == BASIS_UI_OP_SET_CANVAS_FRAME && op.canvas_active_text_count > 0) {
            for (int32_t i = 0; i < op.canvas_active_text_count; i++) {
                int32_t tid = basis_ui_wire_read_i32_le(
                    op.canvas_active_text_ids_le + (size_t)i * 4U);
                if (basis_text_pool_stage_candidate(&_pool, tid) != BASIS_TEXT_POOL_OK) {
                    for (size_t j = 0; j < stagedCount; j++) {
                        (void)basis_text_pool_cancel_candidate(&_pool, staged[j]);
                    }
                    free(staged);
                    return 0;
                }
                if (!pushI32(&staged, &stagedCount, &stagedCap, tid)) {
                    (void)basis_text_pool_cancel_candidate(&_pool, tid);
                    for (size_t j = 0; j < stagedCount; j++) {
                        (void)basis_text_pool_cancel_candidate(&_pool, staged[j]);
                    }
                    free(staged);
                    return 0;
                }
            }
        }
    }
    if (step != 0) {
        for (size_t i = 0; i < stagedCount; i++) {
            (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
        }
        free(staged);
        return 0;
    }

    // Phase B: Host rejection point — cancels candidate_held, preserves live UIViews & view_or_scene_held.
    if (self.rejectNextFrame) {
        self.rejectNextFrame = NO;
        self.rejectedFrames += 1;
        for (size_t i = 0; i < stagedCount; i++) {
            (void)basis_text_pool_cancel_candidate(&_pool, staged[i]);
        }
        free(staged);
        return 0;
    }

    // Phase C: Apply mutations in strict acquire-before-retire order.
    int32_t *retired = NULL;
    size_t retiredCount = 0U;
    size_t retiredCap = 0U;
    NSMutableArray<BasisUITextInputNodeView *> *pendingFocusCorrections = nil;
    NSMutableArray<NSNumber *> *pendingImageLoadViewIds = nil;
    _applyingDownlinkFrame = YES;

    if (isFullSync) {
        // Detach all views BEFORE removing any superview so UIKit willMoveToWindow:nil
        // cannot synchronously trigger resignFirstResponder callbacks into _dirtyInputs.
        for (NSNumber *key in _viewsById) {
            BasisUINodeView *existing = _viewsById[key];
            if ([existing isKindOfClass:[BasisUITextView class]]) {
                BasisUITextView *tv = (BasisUITextView *)existing;
                if (tv.hasShapedText && tv.shapedTextId > 0) {
                    (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                }
            } else if ([existing isKindOfClass:[BasisUICanvasView class]]) {
                BasisUICanvasView *cv = (BasisUICanvasView *)existing;
                const int32_t *held = [cv heldTextIds];
                size_t heldCount = cv.heldTextCount;
                for (size_t j = 0U; j < heldCount; j++) {
                    if (held[j] > 0) {
                        (void)pushI32(&retired, &retiredCount, &retiredCap, held[j]);
                    }
                }
            }
            [existing detachFromHost];
        }
        for (NSNumber *key in _viewsById) {
            [_viewsById[key] removeFromSuperview];
        }
        [_viewsById removeAllObjects];
        while (self.rootContainerView.subviews.count > 0U) {
            [self.rootContainerView.subviews.lastObject removeFromSuperview];
        }
        [_dirtyInputs removeAllObjects];
        [self clearRegisteredImages];
    }

    (void)basis_ui_wire_cursor_init(&cur, frame, (size_t)frameLen);
    while (basis_ui_wire_next_op(&cur, &op) == 1) {
        switch (op.opcode) {
            case BASIS_UI_OP_CREATE_VIEW: {
                NSNumber *key = @(op.view_id);
                BasisUINodeView *existing = _viewsById[key];
                if (existing != nil) {
                    if ([existing isKindOfClass:[BasisUITextView class]]) {
                        BasisUITextView *tv = (BasisUITextView *)existing;
                        if (tv.hasShapedText && tv.shapedTextId > 0) {
                            (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                        }
                    } else if ([existing isKindOfClass:[BasisUICanvasView class]]) {
                        BasisUICanvasView *cv = (BasisUICanvasView *)existing;
                        const int32_t *held = [cv heldTextIds];
                        size_t heldCount = cv.heldTextCount;
                        for (size_t j = 0U; j < heldCount; j++) {
                            if (held[j] > 0) {
                                (void)pushI32(&retired, &retiredCount, &retiredCap, held[j]);
                            }
                        }
                    }
                    UIView *oldParent = existing.superview;
                    [existing detachFromHost];
                    [existing removeFromSuperview];
                    if (oldParent != nil) {
                        (void)BasisUISyncParentBottomSheetIsolation(oldParent, nil);
                    }
                    if ([existing isKindOfClass:[BasisUITextInputNodeView class]]) {
                        [_dirtyInputs removeObject:(BasisUITextInputNodeView *)existing];
                    }
                }
                BasisUINodeView *created = BasisUICreateViewForKind(op.view_id, op.view_kind, self);
                _viewsById[key] = created;
                break;
            }
            case BASIS_UI_OP_INSERT_CHILD: {
                UIView *parent = (op.parent_id == 0)
                                     ? self.rootContainerView
                                     : _viewsById[@(op.parent_id)].contentContainerView;
                BasisUINodeView *child = _viewsById[@(op.child_id)];
                if (parent != nil && child != nil) {
                    UIView *oldParent = child.superview;
                    if (oldParent == parent) {
                        [child removeFromSuperview];
                    } else if (oldParent != nil) {
                        [child removeFromSuperview];
                        child.a11yIsolated = NO;
                        child.overlayHidden = NO;
                        (void)BasisUISyncParentBottomSheetIsolation(oldParent, nil);
                    }
                    NSInteger idx = (NSInteger)op.index;
                    NSInteger maxIdx = (NSInteger)parent.subviews.count;
                    if (idx < 0) {
                        idx = 0;
                    } else if (idx > maxIdx) {
                        idx = maxIdx;
                    }
                    [parent insertSubview:child atIndex:idx];
                    child.parentViewId = op.parent_id;
                    (void)BasisUISyncParentBottomSheetIsolation(parent, nil);
                }
                break;
            }
            case BASIS_UI_OP_REMOVE_CHILD: {
                UIView *parent = (op.parent_id == 0)
                                     ? self.rootContainerView
                                     : _viewsById[@(op.parent_id)].contentContainerView;
                BasisUINodeView *child = _viewsById[@(op.child_id)];
                if (child != nil) {
                    UIView *oldParent = child.superview;
                    if (parent == nil || oldParent == parent) {
                        [child removeFromSuperview];
                    }
                    if (child.parentViewId == op.parent_id) {
                        child.parentViewId = -1;
                        child.a11yIsolated = NO;
                        child.overlayHidden = NO;
                    }
                    if (oldParent != nil) {
                        (void)BasisUISyncParentBottomSheetIsolation(oldParent, nil);
                    }
                    if (parent != nil && parent != oldParent) {
                        (void)BasisUISyncParentBottomSheetIsolation(parent, nil);
                    }
                }
                break;
            }
            case BASIS_UI_OP_REORDER_CHILDREN: {
                UIView *parent = (op.parent_id == 0)
                                     ? self.rootContainerView
                                     : _viewsById[@(op.parent_id)].contentContainerView;
                if (parent != nil) {
                    NSMutableSet<NSNumber *> *orderedIds =
                        [NSMutableSet setWithCapacity:(NSUInteger)op.child_count];
                    NSMutableArray<BasisUINodeView *> *orderedViews =
                        [NSMutableArray arrayWithCapacity:(NSUInteger)op.child_count];
                    NSMutableSet<UIView *> *touchedOldParents = [NSMutableSet set];
                    for (int32_t i = 0; i < op.child_count; i++) {
                        int32_t cid = basis_ui_wire_read_i32_le(op.child_ids_le + (size_t)i * 4U);
                        [orderedIds addObject:@(cid)];
                        BasisUINodeView *child = _viewsById[@(cid)];
                        if (child != nil) {
                            [orderedViews addObject:child];
                        }
                    }
                    for (UIView *sub in [parent.subviews copy]) {
                        if ([sub isKindOfClass:[BasisUINodeView class]]) {
                            BasisUINodeView *node = (BasisUINodeView *)sub;
                            if (![orderedIds containsObject:@(node.viewId)]) {
                                [node removeFromSuperview];
                                if (node.parentViewId == op.parent_id) {
                                    node.parentViewId = -1;
                                    node.a11yIsolated = NO;
                                    node.overlayHidden = NO;
                                }
                            }
                        }
                    }
                    for (BasisUINodeView *child in orderedViews) {
                        if (child.superview != parent) {
                            if (child.superview != nil) {
                                [touchedOldParents addObject:child.superview];
                                child.a11yIsolated = NO;
                                child.overlayHidden = NO;
                            }
                            [parent addSubview:child];
                        }
                        child.parentViewId = op.parent_id;
                    }
                    // In-place reorder via exchangeSubviewAtIndex without detaching any surviving
                    // child (preserves UITextField / UITextView first responder and markedTextRange).
                    NSUInteger slot = 0U;
                    for (BasisUINodeView *child in orderedViews) {
                        NSArray<UIView *> *siblings = parent.subviews;
                        while (slot < siblings.count &&
                               ![siblings[slot] isKindOfClass:[BasisUINodeView class]]) {
                            slot += 1U;
                        }
                        if (slot >= siblings.count) {
                            break;
                        }
                        if (siblings[slot] != child) {
                            NSUInteger curIdx = [siblings indexOfObjectIdenticalTo:child];
                            if (curIdx != NSNotFound && curIdx != slot) {
                                [parent exchangeSubviewAtIndex:(NSInteger)slot
                                            withSubviewAtIndex:(NSInteger)curIdx];
                            }
                        }
                        slot += 1U;
                    }
                    for (UIView *oldParent in touchedOldParents) {
                        (void)BasisUISyncParentBottomSheetIsolation(oldParent, nil);
                    }
                    (void)BasisUISyncParentBottomSheetIsolation(parent, nil);
                }
                break;
            }
            case BASIS_UI_OP_SET_LAYOUT_FRAME: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if (view != nil) {
                    [view applyLayoutFrame:CGRectMake(
                        (CGFloat)op.x, (CGFloat)op.y, (CGFloat)op.width, (CGFloat)op.height)];
                }
                break;
            }
            case BASIS_UI_OP_SET_BOX_STYLE: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if (view != nil) {
                    NSString *label = stringFromUTF16LE(op.utf16le_bytes, op.utf16_units);
                    NSString *testId = stringFromUTF16LE(
                        op.test_id_utf16le_bytes, op.test_id_utf16_units);
                    UIEdgeInsets hitSlop = UIEdgeInsetsMake(
                        (CGFloat)op.hit_slop_top,
                        (CGFloat)op.hit_slop_left,
                        (CGFloat)op.hit_slop_bottom,
                        (CGFloat)op.hit_slop_right);
                    [view applyBoxStyleWithBgRGBA:op.bg_rgba
                                       borderRGBA:op.border_rgba
                                      borderWidth:op.border_width
                                     cornerRadius:op.corner_radius
                                          opacity:op.opacity
                                         a11yRole:op.a11y_role
                                        a11yLabel:label
                                    boxStyleFlags:op.box_style_flags
                                          hitSlop:hitSlop
                                   pressedOpacity:op.pressed_opacity
                                           testId:testId];
                }
                break;
            }
            case BASIS_UI_OP_SET_SHAPED_TEXT: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUITextView class]]) {
                    BasisUITextView *tv = (BasisUITextView *)view;
                    // Acquire new ID BEFORE queuing old ID for retirement (A -> B -> A safety).
                    if (op.shaped_text_id > 0) {
                        (void)basis_text_pool_view_acquire(&_pool, op.shaped_text_id);
                    }
                    if (tv.hasShapedText && tv.shapedTextId > 0) {
                        (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                    }
                    NSString *text = stringFromUTF16LE(op.utf16le_bytes, op.utf16_units);
                    [tv applyShapedTextId:op.shaped_text_id
                                 textRGBA:op.text_rgba
                                 fontSize:op.font_size
                                     text:text];
                }
                break;
            }
            case BASIS_UI_OP_SET_IMAGE: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUIImageView class]]) {
                    BasisUIImageView *iv = (BasisUIImageView *)view;
                    NSString *source = stringFromUTF16LE(op.utf16le_bytes, op.utf16_units);
                    BOOL sourceChanged =
                        [iv applyImageRequestId:op.request_id tintRGBA:op.tint_rgba source:source];
                    if (sourceChanged && self.autoLoadImages && op.request_id > 0) {
                        if (pendingImageLoadViewIds == nil) {
                            pendingImageLoadViewIds = [NSMutableArray array];
                        }
                        [pendingImageLoadViewIds addObject:@(op.view_id)];
                    }
                }
                break;
            }
            case BASIS_UI_OP_SET_SCROLL_PROPS: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUIScrollView class]]) {
                    BasisUIScrollView *sv = (BasisUIScrollView *)view;
                    [sv applyScrollPropsWithFlags:op.scroll_flags
                                     contentWidth:op.content_width
                                    contentHeight:op.content_height
                                          offsetX:op.offset_x
                                          offsetY:op.offset_y];
                }
                break;
            }
            case BASIS_UI_OP_SET_TEXT_INPUT_PROPS: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUITextInputNodeView class]]) {
                    BasisUITextInputNodeView *ti = (BasisUITextInputNodeView *)view;
                    NSString *text = stringFromUTF16LE(op.utf16le_bytes, op.utf16_units);
                    NSString *placeholder = stringFromUTF16LE(
                        op.placeholder_utf16le_bytes, op.placeholder_utf16_units);
                    [ti applyTextInputPropsWithBasisVersion:op.basis_version
                                                   selStart:op.sel_start
                                                     selEnd:op.sel_end
                                                markedStart:op.marked_start
                                                  markedEnd:op.marked_end
                                                 inputFlags:op.input_flags
                                               autofillKind:op.autofill_kind
                                               keyboardType:op.keyboard_type
                                              returnKeyType:op.return_key_type
                                                   textRGBA:op.text_rgba
                                                   fontSize:op.font_size
                                                       text:text
                                                placeholder:placeholder
                                                 isFullSync:isFullSync];
                    [_dirtyInputs removeObject:ti];
                    if (ti.needsFocusCorrection) {
                        if (pendingFocusCorrections == nil) {
                            pendingFocusCorrections = [NSMutableArray array];
                        }
                        [pendingFocusCorrections addObject:ti];
                    }
                }
                break;
            }
            case BASIS_UI_OP_SET_NAV_OVERLAY_PROPS: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUINavOverlayNodeView class]]) {
                    BasisUINavOverlayNodeView *ov = (BasisUINavOverlayNodeView *)view;
                    [ov applyNavOverlayPropsWithActivePageViewId:op.nav_active_page_view_id
                                                   transactionId:op.nav_transaction_id
                                                           flags:op.nav_flags
                                                        progress:op.nav_progress];
                }
                break;
            }
            case BASIS_UI_OP_SET_CANVAS_FRAME: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUICanvasView class]]) {
                    BasisUICanvasView *cv = (BasisUICanvasView *)view;
                    // Acquire ALL new active_text_ids FIRST (Party 2), then queue old held IDs for retirement.
                    size_t nextCount = (size_t)(op.canvas_active_text_count > 0 ? op.canvas_active_text_count : 0);
                    int32_t *nextIds = NULL;
                    if (nextCount > 0U) {
                        nextIds = (int32_t *)malloc(nextCount * sizeof(int32_t));
                        if (nextIds != NULL) {
                            for (size_t i = 0U; i < nextCount; i++) {
                                int32_t tid = basis_ui_wire_read_i32_le(
                                    op.canvas_active_text_ids_le + i * 4U);
                                nextIds[i] = tid;
                                (void)basis_text_pool_view_acquire(&_pool, tid);
                            }
                        } else {
                            nextCount = 0U;
                        }
                    }
                    const int32_t *oldHeld = [cv heldTextIds];
                    size_t oldHeldCount = cv.heldTextCount;
                    for (size_t i = 0U; i < oldHeldCount; i++) {
                        if (oldHeld[i] > 0) {
                            (void)pushI32(&retired, &retiredCount, &retiredCap, oldHeld[i]);
                        }
                    }
                    [cv replaceHeldTextIds:nextIds count:nextCount];
                    free(nextIds);
                    (void)[cv applyCanvasFrameWithFlags:op.canvas_flags
                                           logicalWidth:op.canvas_logical_width
                                          logicalHeight:op.canvas_logical_height
                                                  scale:op.canvas_scale
                                              wireBytes:op.canvas_wire_bytes
                                                wireLen:(size_t)(op.canvas_wire_len > 0 ? op.canvas_wire_len : 0)];
                }
                break;
            }
            case BASIS_UI_OP_SET_CANVAS_A11Y_NODES: {
                BasisUINodeView *view = _viewsById[@(op.view_id)];
                if ([view isKindOfClass:[BasisUICanvasView class]]) {
                    BasisUICanvasView *cv = (BasisUICanvasView *)view;
                    [cv applyCanvasA11yNodesFromBytes:op.canvas_a11y_nodes_bytes
                                               length:op.canvas_a11y_nodes_bytes_len
                                                count:op.canvas_a11y_node_count];
                }
                break;
            }
            case BASIS_UI_OP_TRIGGER_HAPTIC: {
                if (op.haptic_seq > self.lastHapticSeq) {
                    self.lastHapticSeq = op.haptic_seq;
                    self.lastHapticKind = op.haptic_kind;
                    self.hapticCount += 1;
                    if (self.enableSystemHaptics) {
                        [self triggerSystemHapticKind:op.haptic_kind];
                    }
                }
                break;
            }
            case BASIS_UI_OP_REGISTER_IMAGE: {
                UIImage *decoded = nil;
                if (op.image_format == BASIS_UI_IMAGE_FMT_RGBA8) {
                    decoded = basisUICreateImageFromRGBA8(
                        op.image_payload_bytes,
                        op.image_payload_len,
                        op.image_width,
                        op.image_height);
                } else if (op.image_format == BASIS_UI_IMAGE_FMT_PNG) {
                    if (op.image_payload_bytes != NULL && op.image_payload_len > 0) {
                        NSData *pngData = [NSData dataWithBytes:op.image_payload_bytes
                                                         length:(NSUInteger)op.image_payload_len];
                        decoded = basisUICreateImageFromEncodedData(pngData);
                    }
                }
                if (decoded != nil && decoded.CGImage != NULL && op.image_id > 0) {
                    BasisUIRegisteredImage *entry = [[BasisUIRegisteredImage alloc] init];
                    entry.imageId = op.image_id;
                    entry.width = (int32_t)CGImageGetWidth(decoded.CGImage);
                    entry.height = (int32_t)CGImageGetHeight(decoded.CGImage);
                    entry.uiImage = decoded;
                    [_imageRegistryLock lock];
                    _registeredImages[@(op.image_id)] = entry;
                    [_imageRegistryLock unlock];
                }
                break;
            }
            case BASIS_UI_OP_UNREGISTER_IMAGE: {
                if (op.image_id > 0) {
                    [_imageRegistryLock lock];
                    [_registeredImages removeObjectForKey:@(op.image_id)];
                    [_imageRegistryLock unlock];
                }
                break;
            }
            case BASIS_UI_OP_DESTROY_VIEW: {
                NSNumber *key = @(op.view_id);
                BasisUINodeView *view = _viewsById[key];
                if (view != nil) {
                    if ([view isKindOfClass:[BasisUITextView class]]) {
                        BasisUITextView *tv = (BasisUITextView *)view;
                        if (tv.hasShapedText && tv.shapedTextId > 0) {
                            (void)pushI32(&retired, &retiredCount, &retiredCap, tv.shapedTextId);
                        }
                    } else if ([view isKindOfClass:[BasisUICanvasView class]]) {
                        BasisUICanvasView *cv = (BasisUICanvasView *)view;
                        const int32_t *held = [cv heldTextIds];
                        size_t heldCount = cv.heldTextCount;
                        for (size_t j = 0U; j < heldCount; j++) {
                            if (held[j] > 0) {
                                (void)pushI32(&retired, &retiredCount, &retiredCap, held[j]);
                            }
                        }
                    }
                    UIView *oldParent = view.superview;
                    [view detachFromHost];
                    [view removeFromSuperview];
                    if (oldParent != nil) {
                        (void)BasisUISyncParentBottomSheetIsolation(oldParent, nil);
                    }
                    if ([view isKindOfClass:[BasisUITextInputNodeView class]]) {
                        [_dirtyInputs removeObject:(BasisUITextInputNodeView *)view];
                    }
                    [_viewsById removeObjectForKey:key];
                }
                break;
            }
        }
    }

    _applyingDownlinkFrame = NO;

    // Phase D: Retire old view handles, then release candidate_held.
    for (size_t i = 0; i < retiredCount; i++) {
        (void)basis_text_pool_view_retire(&_pool, retired[i]);
    }
    free(retired);

    for (size_t i = 0; i < stagedCount; i++) {
        (void)basis_text_pool_end_candidate(&_pool, staged[i]);
    }
    free(staged);

    self.lastSeq = hdr.frame_seq;
    self.acceptedFrames += 1;
    self.lastFrameOps = hdr.op_count;
    for (BasisUITextInputNodeView *ti in pendingFocusCorrections) {
        if (_viewsById[@(ti.viewId)] == ti) {
            (void)[ti emitFocusCorrectionIfNeeded];
        }
    }
    for (NSNumber *imgVid in pendingImageLoadViewIds) {
        BasisUINodeView *node = _viewsById[imgVid];
        if ([node isKindOfClass:[BasisUIImageView class]]) {
            BasisUIImageView *iv = (BasisUIImageView *)node;
            if (iv.imageRequestId > 0) {
                [self scheduleAsyncImageLoadForViewId:iv.viewId
                                            requestId:iv.imageRequestId
                                               source:iv.imageSource];
            }
        }
    }
    return 1;
}

- (void)destroyAllViews {
    int32_t *toRetire = NULL;
    size_t retireCount = 0U;
    size_t retireCap = 0U;
    // Pass 1: Detach all views BEFORE removing any superview so UIKit willMoveToWindow:nil
    // cannot re-enqueue resignFirstResponder notifications into _dirtyInputs.
    for (NSNumber *key in _viewsById) {
        BasisUINodeView *view = _viewsById[key];
        if ([view isKindOfClass:[BasisUITextView class]]) {
            BasisUITextView *tv = (BasisUITextView *)view;
            if (tv.hasShapedText && tv.shapedTextId > 0) {
                (void)pushI32(&toRetire, &retireCount, &retireCap, tv.shapedTextId);
            }
        } else if ([view isKindOfClass:[BasisUICanvasView class]]) {
            BasisUICanvasView *cv = (BasisUICanvasView *)view;
            const int32_t *held = [cv heldTextIds];
            size_t heldCount = cv.heldTextCount;
            for (size_t j = 0U; j < heldCount; j++) {
                if (held[j] > 0) {
                    (void)pushI32(&toRetire, &retireCount, &retireCap, held[j]);
                }
            }
        }
        [view detachFromHost];
    }
    // Pass 2: Remove views from UIView hierarchy and clear maps.
    for (NSNumber *key in _viewsById) {
        [_viewsById[key] removeFromSuperview];
    }
    [_viewsById removeAllObjects];
    while (self.rootContainerView.subviews.count > 0U) {
        [self.rootContainerView.subviews.lastObject removeFromSuperview];
    }
    [_dirtyInputs removeAllObjects];
    [self clearRegisteredImages];
    if (_poolInitialized) {
        for (size_t i = 0; i < retireCount; i++) {
            (void)basis_text_pool_view_retire(&_pool, toRetire[i]);
        }
    }
    free(toRetire);
}

- (size_t)deinitPool {
    if (_wakeBox != nil) {
        atomic_store_explicit(&_wakeBox->disposed, 1, memory_order_release);
    }
    if (_keyboardDismissTapGesture != nil) {
        _keyboardDismissTapGesture.delegate = nil;
        [_keyboardDismissTapGesture removeTarget:self action:@selector(handleKeyboardDismissTap:)];
        [_rootContainerView removeGestureRecognizer:_keyboardDismissTapGesture];
        _keyboardDismissTapGesture = nil;
    }
    [self unregisterWakeIfBoundToInstance:0];
    _activeInstance = 0;
    [self destroyAllViews];
    if (!_poolInitialized) {
        return 0U;
    }
    _poolInitialized = NO;
    return basis_text_pool_deinit(&_pool);
}

- (void)synchronizeDirtyInputsForInstance:(int32_t)instance {
    if (_dirtyInputs.count == 0U || instance <= 0) {
        [_dirtyInputs removeAllObjects];
        return;
    }
    int32_t prevActive = _activeInstance;
    if (prevActive <= 0) {
        _activeInstance = instance;
    }
    while (_dirtyInputs.count > 0U) {
        BasisUITextInputNodeView *inputView = _dirtyInputs.firstObject;
        [_dirtyInputs removeObjectAtIndex:0U];
        if (_viewsById[@(inputView.viewId)] == inputView) {
            (void)[inputView synchronizeDirtyState];
        }
    }
    _activeInstance = prevActive;
}

- (int32_t)tickInstance:(int32_t)instance {
    if (_backend->fn_basis_ui_install == NULL || _backend->fn_basis_ui_flush == NULL) {
        return 0;
    }
    int32_t prevActive = _activeInstance;
    if (prevActive <= 0 && instance > 0) {
        _activeInstance = instance;
    }
    [self synchronizeDirtyInputsForInstance:instance];
    gBasisUiActiveCallDepth += 1;
    _backend->fn_basis_ui_install([self callbacks]);
    int32_t ok = _backend->fn_basis_ui_flush(instance);
    BasisUiCallbacks empty = {0};
    _backend->fn_basis_ui_install(empty);
    gBasisUiActiveCallDepth -= 1;
    if (prevActive <= 0) {
        _activeInstance = prevActive;
    }
    return ok;
}

- (int32_t)reconnectInstance:(int32_t)instance
                  newHostGen:(int32_t)newHostGen
                        size:(CGSize)size
                       scale:(double)scale
                    darkMode:(BOOL)darkMode
                    safeArea:(UIEdgeInsets)safeArea {
    [self unregisterWakeIfBoundToInstance:instance];
    if (_activeInstance == instance) {
        _activeInstance = 0;
    }
    [self destroyAllViews];
    if (_backend->fn_basis_ui_install == NULL || _backend->fn_basis_ui_reconnect == NULL) {
        return 0;
    }
    gBasisUiActiveCallDepth += 1;
    _backend->fn_basis_ui_install([self callbacks]);
    int32_t ok = _backend->fn_basis_ui_reconnect(
        instance,
        newHostGen,
        (double)size.width,
        (double)size.height,
        scale,
        darkMode ? 1 : 0,
        (double)safeArea.top,
        (double)safeArea.left,
        (double)safeArea.bottom,
        (double)safeArea.right);
    BasisUiCallbacks empty = {0};
    _backend->fn_basis_ui_install(empty);
    gBasisUiActiveCallDepth -= 1;
    return ok;
}

- (int32_t)reconnectInstanceExt:(int32_t)instance
                     newHostGen:(int32_t)newHostGen
                           size:(CGSize)size
                          scale:(double)scale
                       darkMode:(BOOL)darkMode
                       safeArea:(UIEdgeInsets)safeArea
                  keyboardInset:(double)keyboardInset
                      fontScale:(double)fontScale {
    [self unregisterWakeIfBoundToInstance:instance];
    if (_activeInstance == instance) {
        _activeInstance = 0;
    }
    [self destroyAllViews];
    if (_backend->fn_basis_ui_install == NULL || _backend->fn_basis_ui_reconnect_ext == NULL) {
        return 0;
    }
    gBasisUiActiveCallDepth += 1;
    _backend->fn_basis_ui_install([self callbacks]);
    int32_t ok = _backend->fn_basis_ui_reconnect_ext(
        instance,
        newHostGen,
        (double)size.width,
        (double)size.height,
        scale,
        darkMode ? 1 : 0,
        (double)safeArea.top,
        (double)safeArea.left,
        (double)safeArea.bottom,
        (double)safeArea.right,
        keyboardInset,
        fontScale);
    BasisUiCallbacks empty = {0};
    _backend->fn_basis_ui_install(empty);
    gBasisUiActiveCallDepth -= 1;
    return ok;
}

- (int32_t)disposeInstance:(int32_t)instance {
    [self unregisterWakeIfBoundToInstance:instance];
    if (_activeInstance == instance) {
        _activeInstance = 0;
    }
    [self destroyAllViews];
    if (_backend->fn_basis_ui_install == NULL || _backend->fn_basis_ui_dispose == NULL) {
        return 0;
    }
    gBasisUiActiveCallDepth += 1;
    _backend->fn_basis_ui_install([self callbacks]);
    int32_t ok = _backend->fn_basis_ui_dispose(instance);
    BasisUiCallbacks empty = {0};
    _backend->fn_basis_ui_install(empty);
    gBasisUiActiveCallDepth -= 1;
    return ok;
}

- (nullable BasisUINodeView *)viewForId:(int32_t)viewId {
    if (viewId <= 0) {
        return nil;
    }
    return _viewsById[@(viewId)];
}

- (nullable BasisUINodeView *)viewWithAccessibilityLabel:(NSString *)label {
    BasisUINodeView *best = nil;
    for (NSNumber *key in _viewsById) {
        BasisUINodeView *v = _viewsById[key];
        if ([v.accessibilityLabel isEqualToString:label]) {
            if (best == nil || v.viewId < best.viewId) {
                best = v;
            }
        }
    }
    return best;
}

- (nullable BasisUINodeView *)viewWithTestId:(NSString *)testId {
    if (testId == nil || testId.length == 0U) {
        return nil;
    }
    BasisUINodeView *best = nil;
    for (NSNumber *key in _viewsById) {
        BasisUINodeView *v = _viewsById[key];
        if ([v.testId isEqualToString:testId]) {
            if (best == nil || v.viewId < best.viewId) {
                best = v;
            }
        }
    }
    return best;
}

- (int32_t)enqueueEvent:(const basis_ui_uplink_event_t *)event forInstance:(int32_t)instance {
    if (event == NULL || instance <= 0) {
        return 0;
    }
    size_t needLen = 0U;
    if (basis_ui_wire_event_encoded_size(event, &needLen) != BASIS_UI_WIRE_OK ||
        needLen == 0U || needLen > BASIS_UI_MAX_ALIGNED_LEN) {
        return 0;
    }
    uint8_t stackBuf[256];
    uint8_t *wire = stackBuf;
    uint8_t *heapBuf = NULL;
    if (needLen > sizeof(stackBuf)) {
        heapBuf = (uint8_t *)malloc(needLen);
        if (heapBuf == NULL) {
            return 0;
        }
        wire = heapBuf;
    }
    size_t wireLen = 0U;
    if (basis_ui_wire_encode_event(event, wire, needLen, &wireLen) != BASIS_UI_WIRE_OK) {
        free(heapBuf);
        return 0;
    }
    if (_backend->fn_moonbit_make_bytes_raw == NULL ||
        _backend->fn_basis_ui_enqueue_event == NULL ||
        _backend->fn_moonbit_decref == NULL) {
        free(heapBuf);
        return 0;
    }
    moonbit_bytes_t bytes = _backend->fn_moonbit_make_bytes_raw((int32_t)wireLen);
    memcpy(bytes, wire, wireLen);
    free(heapBuf);
    int32_t ok = _backend->fn_basis_ui_enqueue_event(instance, bytes, (int32_t)wireLen);
    _backend->fn_moonbit_decref(bytes);
#if TARGET_OS_SIMULATOR
    if (ok == 1 && !self.replaying && !_applyingDownlinkFrame && self.devReplayRecorder != nil) {
        BasisUINodeView *node = _viewsById[@(event->view_id)];
        basis_ui_view_kind_t vkind = (node != nil) ? node.viewKind : (basis_ui_view_kind_t)0;
        NSString *vlabel = (node != nil) ? (node.accessibilityLabel ?: @"") : @"";
        (void)[self.devReplayRecorder recordUplinkEvent:event viewKind:vkind a11yLabel:vlabel];
    }
#endif
    return ok;
}

- (int32_t)enqueuePressForViewId:(int32_t)viewId instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_PRESS;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueuePointerKind:(basis_ui_uplink_kind_t)kind
                       viewId:(int32_t)viewId
                        point:(CGPoint)point
                     instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = kind;
    ev.x = (double)point.x;
    ev.y = (double)point.y;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueImageLoadedForViewId:(int32_t)viewId
                             requestId:(int32_t)requestId
                                 width:(double)width
                                height:(double)height
                              instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_IMAGE_LOADED;
    ev.request_id = requestId;
    ev.width = width;
    ev.height = height;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueImageFailedForViewId:(int32_t)viewId
                             requestId:(int32_t)requestId
                              instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_IMAGE_FAILED;
    ev.request_id = requestId;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueEnvironmentDarkMode:(BOOL)darkMode
                                 size:(CGSize)size
                                scale:(double)scale
                             safeArea:(UIEdgeInsets)safeArea
                             instance:(int32_t)instance {
    return [self enqueueEnvironmentDarkMode:darkMode
                                       size:size
                                      scale:scale
                                   safeArea:safeArea
                              keyboardInset:0.0
                                  fontScale:1.0
                                   instance:instance];
}

- (int32_t)enqueueEnvironmentDarkMode:(BOOL)darkMode
                                 size:(CGSize)size
                                scale:(double)scale
                             safeArea:(UIEdgeInsets)safeArea
                        keyboardInset:(double)keyboardInset
                            fontScale:(double)fontScale
                             instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = 0;
    ev.kind = BASIS_UI_UPLINK_ENVIRONMENT_CHANGED;
    ev.dark_mode = darkMode ? 1 : 0;
    ev.width = (double)size.width;
    ev.height = (double)size.height;
    ev.scale = scale;
    ev.safe_top = (double)safeArea.top;
    ev.safe_left = (double)safeArea.left;
    ev.safe_bottom = (double)safeArea.bottom;
    ev.safe_right = (double)safeArea.right;
    ev.has_env_ext = 1;
    ev.keyboard_inset = keyboardInset;
    ev.font_scale = fontScale;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueNavTransactionForViewId:(int32_t)viewId
                                    phase:(basis_ui_nav_tx_phase_t)phase
                            transactionId:(int32_t)transactionId
                                 progress:(double)progress
                                 instance:(int32_t)instance {
    [self noteObservedNavTransactionId:transactionId forViewId:viewId];
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_NAV_TRANSACTION;
    ev.nav_tx_phase = phase;
    ev.nav_tx_id = transactionId;
    ev.nav_tx_progress = progress;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueCanvasA11yActionForViewId:(int32_t)viewId
                                     action:(basis_ui_canvas_a11y_action_t)action
                                     itemId:(int32_t)itemId
                                   instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_CANVAS_A11Y_ACTION;
    ev.canvas_a11y_action = action;
    ev.canvas_a11y_item_id = itemId;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueCanvasBackingLostForViewId:(int32_t)viewId instance:(int32_t)instance {
    BasisUINodeView *view = _viewsById[@(viewId)];
    if ([view isKindOfClass:[BasisUICanvasView class]]) {
        [(BasisUICanvasView *)view discardBacking];
    }
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_CANVAS_BACKING_LOST;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)dispatchCanvasPointerForViewId:(int32_t)viewId
                                pointerId:(int32_t)pointerId
                                     kind:(int32_t)kind
                                    point:(CGPoint)point
                                 instance:(int32_t)instance {
    if (instance <= 0 || _backend->fn_basis_ui_canvas_pointer == NULL) {
        return -1;
    }
    int32_t flags = _backend->fn_basis_ui_canvas_pointer(
        instance, self.hostGen, viewId, pointerId, kind, (double)point.x, (double)point.y);
#if TARGET_OS_SIMULATOR
    if (flags >= 0 && !self.replaying && !_applyingDownlinkFrame && self.devReplayRecorder != nil) {
        BasisUINodeView *node = _viewsById[@(viewId)];
        basis_ui_view_kind_t vkind = (node != nil) ? node.viewKind : (basis_ui_view_kind_t)0;
        NSString *vlabel = (node != nil) ? (node.accessibilityLabel ?: @"") : @"";
        (void)[self.devReplayRecorder recordCanvasPointerForViewId:viewId
                                                          viewKind:vkind
                                                         a11yLabel:vlabel
                                                         pointerId:pointerId
                                                              kind:kind
                                                                 x:(double)point.x
                                                                 y:(double)point.y];
    }
#endif
    return flags;
}

- (void)forceFullRedrawAllCanvasesForInstance:(int32_t)instance {
    NSMutableArray<NSNumber *> *canvasIds = [NSMutableArray array];
    for (NSNumber *key in _viewsById) {
        BasisUINodeView *v = _viewsById[key];
        if (v.viewKind == BASIS_UI_VIEW_CANVAS_VIEW) {
            [canvasIds addObject:key];
        }
    }
    [canvasIds sortUsingSelector:@selector(compare:)];
    for (NSNumber *key in canvasIds) {
        (void)[self enqueueCanvasBackingLostForViewId:key.intValue instance:instance];
    }
}

- (void)triggerSystemHapticKind:(basis_ui_haptic_kind_t)kind {
    switch (kind) {
        case BASIS_UI_HAPTIC_NONE:
            break;
        case BASIS_UI_HAPTIC_LIGHT: {
            UIImpactFeedbackGenerator *gen =
                [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [gen impactOccurred];
            break;
        }
        case BASIS_UI_HAPTIC_MEDIUM: {
            UIImpactFeedbackGenerator *gen =
                [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
            [gen impactOccurred];
            break;
        }
        case BASIS_UI_HAPTIC_HEAVY: {
            UIImpactFeedbackGenerator *gen =
                [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
            [gen impactOccurred];
            break;
        }
        case BASIS_UI_HAPTIC_SELECTION: {
            UISelectionFeedbackGenerator *gen = [[UISelectionFeedbackGenerator alloc] init];
            [gen selectionChanged];
            break;
        }
        case BASIS_UI_HAPTIC_SUCCESS: {
            UINotificationFeedbackGenerator *gen = [[UINotificationFeedbackGenerator alloc] init];
            [gen notificationOccurred:UINotificationFeedbackTypeSuccess];
            break;
        }
        case BASIS_UI_HAPTIC_WARNING: {
            UINotificationFeedbackGenerator *gen = [[UINotificationFeedbackGenerator alloc] init];
            [gen notificationOccurred:UINotificationFeedbackTypeWarning];
            break;
        }
        case BASIS_UI_HAPTIC_ERROR: {
            UINotificationFeedbackGenerator *gen = [[UINotificationFeedbackGenerator alloc] init];
            [gen notificationOccurred:UINotificationFeedbackTypeError];
            break;
        }
    }
}

- (int32_t)enqueueScrollForViewId:(int32_t)viewId
                          offsetX:(double)offsetX
                          offsetY:(double)offsetY
                        viewportW:(double)viewportW
                        viewportH:(double)viewportH
                         dragging:(BOOL)dragging
                     decelerating:(BOOL)decelerating
                         instance:(int32_t)instance {
    double ox = sanitizeNonNegDoubleHost(offsetX);
    double oy = sanitizeNonNegDoubleHost(offsetY);
    double vw = sanitizeNonNegDoubleHost(viewportW);
    double vh = sanitizeNonNegDoubleHost(viewportH);
    BasisUINodeView *view = _viewsById[@(viewId)];
    if (view != nil) {
        if (vw == 0.0) {
            vw = sanitizeNonNegDoubleHost((double)view.frame.size.width);
        }
        if (vh == 0.0) {
            vh = sanitizeNonNegDoubleHost((double)view.frame.size.height);
        }
    }
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_SCROLL_CHANGED;
    ev.scroll_flags =
        (dragging ? BASIS_UI_SCROLL_EVENT_FLAG_DRAGGING : 0) |
        (decelerating ? BASIS_UI_SCROLL_EVENT_FLAG_DECELERATING : 0);
    ev.offset_x = ox;
    ev.offset_y = oy;
    ev.viewport_w = vw;
    ev.viewport_h = vh;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueTextInputSnapshotForViewId:(int32_t)viewId
                                     version:(int32_t)version
                                        text:(NSString *)text
                                    selStart:(int32_t)selStart
                                      selEnd:(int32_t)selEnd
                                 markedStart:(int32_t)markedStart
                                   markedEnd:(int32_t)markedEnd
                                     focused:(BOOL)focused
                                    instance:(int32_t)instance {
    NSString *safeText = text ?: @"";
    NSUInteger len = safeText.length;
    if (len > (NSUInteger)INT32_MAX) {
        return 0;
    }
    uint16_t stackU16[128];
    uint16_t *u16 = stackU16;
    uint16_t *heapU16 = NULL;
    if (len > 128U) {
        heapU16 = (uint16_t *)malloc(len * sizeof(uint16_t));
        if (heapU16 == NULL) {
            return 0;
        }
        u16 = heapU16;
    }
    if (len > 0U) {
        [safeText getCharacters:u16 range:NSMakeRange(0U, len)];
    }

    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT;
    ev.input_version = version;
    ev.sel_start = selStart;
    ev.sel_end = selEnd;
    ev.marked_start = markedStart;
    ev.marked_end = markedEnd;
    ev.input_flags = focused ? BASIS_UI_TEXT_INPUT_EVENT_FLAG_FOCUSED : 0;
    ev.focused = focused ? 1 : 0;
    ev.text_utf16 = (len > 0U) ? u16 : NULL;
    ev.text_utf16_units = (int32_t)len;
    int32_t ok = [self enqueueEvent:&ev forInstance:instance];
    free(heapU16);
    return ok;
}

- (int32_t)enqueueTextInputFocusForViewId:(int32_t)viewId
                                  focused:(BOOL)focused
                                 instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_FOCUS;
    ev.focused = focused ? 1 : 0;
    return [self enqueueEvent:&ev forInstance:instance];
}

- (int32_t)enqueueTextInputSubmitForViewId:(int32_t)viewId
                                  instance:(int32_t)instance {
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = self.hostGen;
    ev.event_seq = basis_ui_next_event_seq(&_nextEventSeq);
    ev.view_id = viewId;
    ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT;
    return [self enqueueEvent:&ev forInstance:instance];
}

#pragma mark - BasisUIHostSink

- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  bounds:(CGRect)bounds
                   color:(UIColor *)color
                centered:(BOOL)centered {
    if (!_poolInitialized || shapedTextId <= 0 || context == NULL) {
        return NO;
    }
    if (basis_text_pool_begin_draw_flight(&_pool, shapedTextId) != BASIS_TEXT_POOL_OK) {
        return NO;
    }
    BOOL drew = NO;
    BasisUICoreTextParagraph *para =
        (BasisUICoreTextParagraph *)basis_text_pool_get(&_pool, shapedTextId);
    if (para != NULL) {
        CGPoint origin = CGPointZero;
        CGFloat containerW = bounds.size.width;
        if (centered) {
            CGFloat dy = floor((bounds.size.height - (CGFloat)para->height) / 2.0);
            origin.x = 0.0;
            origin.y = dy > 0.0 ? dy : 0.0;
            containerW = bounds.size.width;
        }
        _inDraw = YES;
        BasisUICoreTextParagraphDrawInWidth(para, context, origin, containerW, color);
        _inDraw = NO;
        self.coreTextDrawCount += 1;
        drew = YES;
    }
    (void)basis_text_pool_end_draw_flight(&_pool, shapedTextId);
    return drew;
}

- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  origin:(CGPoint)origin
                clipRect:(CGRect)clipRect
                   color:(UIColor *)color {
    if (!_poolInitialized || shapedTextId <= 0 || context == NULL) {
        return NO;
    }
    if (basis_text_pool_begin_draw_flight(&_pool, shapedTextId) != BASIS_TEXT_POOL_OK) {
        return NO;
    }
    BOOL drew = NO;
    BasisUICoreTextParagraph *para =
        (BasisUICoreTextParagraph *)basis_text_pool_get(&_pool, shapedTextId);
    if (para != NULL) {
        CGContextSaveGState(context);
        CGContextClipToRect(context, clipRect);
        _inDraw = YES;
        BasisUICoreTextParagraphDrawInWidth(para, context, origin, clipRect.size.width, color);
        _inDraw = NO;
        CGContextRestoreGState(context);
        self.coreTextDrawCount += 1;
        drew = YES;
    }
    (void)basis_text_pool_end_draw_flight(&_pool, shapedTextId);
    return drew;
}

- (BOOL)dispatchPressForViewId:(int32_t)viewId {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueuePressForViewId:viewId instance:self.activeInstance];
    if (ok == 1 && self.autoFlushInteractiveEvents) {
        return [self tickInstance:self.activeInstance] == 1;
    }
    return ok == 1;
}

- (void)handleScheduledFlushForInstance:(int32_t)instance hadWake:(BOOL)hadWake {
    if (_wakeBox == nil ||
        atomic_load_explicit(&_wakeBox->disposed, memory_order_acquire) != 0) {
        return;
    }
    if (instance <= 0 || _activeInstance != instance) {
        return;
    }
    if (hadWake) {
        self.wakeFlushCount += 1;
    }
    (void)[self tickInstance:instance];
}

- (void)scheduleAutoFlushIfNeeded {
    if (self.autoFlushInteractiveEvents && _activeInstance > 0 && _wakeBox != nil) {
        basisUIScheduleCoalescedFlush(_wakeBox, _activeInstance, NO);
    }
}

- (BOOL)isApplyingDownlinkFrame {
    return _applyingDownlinkFrame;
}

- (BOOL)dispatchPointerKind:(basis_ui_uplink_kind_t)kind
                     viewId:(int32_t)viewId
                      point:(CGPoint)point {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueuePointerKind:kind
                                   viewId:viewId
                                    point:point
                                 instance:self.activeInstance];
    if (ok == 1) {
        [self scheduleAutoFlushIfNeeded];
    }
    return ok == 1;
}

- (BOOL)dispatchScrollForViewId:(int32_t)viewId
                        offsetX:(double)offsetX
                        offsetY:(double)offsetY
                      viewportW:(double)viewportW
                      viewportH:(double)viewportH
                       dragging:(BOOL)dragging
                   decelerating:(BOOL)decelerating {
    if (_applyingDownlinkFrame || self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueueScrollForViewId:viewId
                                      offsetX:offsetX
                                      offsetY:offsetY
                                    viewportW:viewportW
                                    viewportH:viewportH
                                     dragging:dragging
                                 decelerating:decelerating
                                     instance:self.activeInstance];
    if (ok == 1 && self.autoFlushInteractiveEvents) {
        return [self tickInstance:self.activeInstance] == 1;
    }
    return ok == 1;
}

- (void)noteTextInputDirty:(BasisUITextInputNodeView *)inputView {
    if (_applyingDownlinkFrame || inputView == nil) {
        return;
    }
    [_dirtyInputs addObject:inputView];
    [self scheduleAutoFlushIfNeeded];
}

- (BOOL)dispatchTextInputSnapshotForViewId:(int32_t)viewId
                                   version:(int32_t)version
                                      text:(NSString *)text
                                  selStart:(int32_t)selStart
                                    selEnd:(int32_t)selEnd
                               markedStart:(int32_t)markedStart
                                 markedEnd:(int32_t)markedEnd
                                   focused:(BOOL)focused {
    if (self.activeInstance <= 0) {
        return NO;
    }
    return [self enqueueTextInputSnapshotForViewId:viewId
                                           version:version
                                              text:text
                                          selStart:selStart
                                            selEnd:selEnd
                                       markedStart:markedStart
                                         markedEnd:markedEnd
                                           focused:focused
                                          instance:self.activeInstance] == 1;
}

- (BOOL)dispatchTextInputFocusForViewId:(int32_t)viewId focused:(BOOL)focused {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueueTextInputFocusForViewId:viewId
                                              focused:focused
                                             instance:self.activeInstance];
    if (ok == 1) {
        [self scheduleAutoFlushIfNeeded];
    }
    return ok == 1;
}

- (BOOL)dispatchTextInputSubmitForViewId:(int32_t)viewId {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueueTextInputSubmitForViewId:viewId instance:self.activeInstance];
    if (ok == 1 && self.autoFlushInteractiveEvents) {
        return [self tickInstance:self.activeInstance] == 1;
    }
    return ok == 1;
}

- (BOOL)dispatchNavTransactionForViewId:(int32_t)viewId
                                  phase:(basis_ui_nav_tx_phase_t)phase
                          transactionId:(int32_t)transactionId
                               progress:(double)progress {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueueNavTransactionForViewId:viewId
                                                phase:phase
                                        transactionId:transactionId
                                             progress:progress
                                             instance:self.activeInstance];
    if (ok == 1 && self.autoFlushInteractiveEvents) {
        return [self tickInstance:self.activeInstance] == 1;
    }
    return ok == 1;
}

- (int32_t)nextNavTransactionIdForViewId:(int32_t)viewId {
    if (viewId <= 0) {
        return 0;
    }
    NSNumber *key = @(viewId);
    NSNumber *curObj = _nextNavTxByViewId[key];
    int32_t nextTx = (curObj != nil && curObj.intValue >= 1) ? curObj.intValue : 1;
    int32_t after = (nextTx < INT32_MAX) ? (nextTx + 1) : INT32_MAX;
    _nextNavTxByViewId[key] = @(after);
    return nextTx;
}

- (void)noteObservedNavTransactionId:(int32_t)transactionId forViewId:(int32_t)viewId {
    if (viewId <= 0 || transactionId <= 0) {
        return;
    }
    NSNumber *key = @(viewId);
    NSNumber *curObj = _nextNavTxByViewId[key];
    int32_t cur = (curObj != nil && curObj.intValue >= 1) ? curObj.intValue : 1;
    int32_t candidate = (transactionId < INT32_MAX) ? (transactionId + 1) : INT32_MAX;
    if (candidate > cur) {
        _nextNavTxByViewId[key] = @(candidate);
    }
}

- (int32_t)dispatchCanvasPointerForViewId:(int32_t)viewId
                                pointerId:(int32_t)pointerId
                                     kind:(int32_t)kind
                                    point:(CGPoint)point {
    if (self.activeInstance <= 0) {
        return -1;
    }
    int32_t flags = [self dispatchCanvasPointerForViewId:viewId
                                               pointerId:pointerId
                                                    kind:kind
                                                   point:point
                                                instance:self.activeInstance];
    if (flags >= 0) {
        [self scheduleAutoFlushIfNeeded];
    }
    return flags;
}

- (BOOL)dispatchCanvasA11yActionForViewId:(int32_t)viewId
                                   action:(basis_ui_canvas_a11y_action_t)action
                                   itemId:(int32_t)itemId {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueueCanvasA11yActionForViewId:viewId
                                                 action:action
                                                 itemId:itemId
                                               instance:self.activeInstance];
    if (ok == 1 && self.autoFlushInteractiveEvents) {
        return [self tickInstance:self.activeInstance] == 1;
    }
    return ok == 1;
}

- (BOOL)dispatchCanvasBackingLostForViewId:(int32_t)viewId {
    if (self.activeInstance <= 0) {
        return NO;
    }
    int32_t ok = [self enqueueCanvasBackingLostForViewId:viewId instance:self.activeInstance];
    if (ok == 1 && self.autoFlushInteractiveEvents) {
        return [self tickInstance:self.activeInstance] == 1;
    }
    return ok == 1;
}

- (void)noteCanvasBackingAllocated {
    self.canvasBackingAllocCount += 1;
    self.activeCanvasBackingCount += 1;
}

- (void)noteCanvasBackingReleased {
    self.canvasBackingReleaseCount += 1;
    if (self.activeCanvasBackingCount > 0) {
        self.activeCanvasBackingCount -= 1;
    }
}

#pragma mark - Rendering & Golden Readback

- (void)renderTreeForCoreTextVerification {
    CGRect bounds = self.rootContainerView.bounds;
    if (bounds.size.width <= 0.0 || bounds.size.height <= 0.0) {
        bounds = CGRectMake(0.0, 0.0, 390.0, 844.0);
    }
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:bounds.size format:fmt];
    (void)[renderer imageWithActions:^(UIGraphicsImageRendererContext *rendererContext) {
        [self.rootContainerView.layer renderInContext:rendererContext.CGContext];
    }];
}

- (void)appendViewPreorder:(UIView *)parent
                      into:(NSMutableString *)out
                     first:(BOOL *)first {
    for (UIView *sub in parent.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *v = (BasisUINodeView *)sub;
        if (!*first) {
            [out appendString:@","];
        }
        *first = NO;

        [out appendFormat:@"{\"view_id\":%" PRId32 ",\"kind\":", v.viewId];
        appendJSONString(out, [NSString stringWithUTF8String:basis_ui_view_kind_name(v.viewKind)]);
        [out appendFormat:@",\"parent_id\":%" PRId32 ",\"children\":[", v.parentViewId];
        UIView *childContainer = v.contentContainerView;
        BOOL firstChild = YES;
        for (UIView *c in childContainer.subviews) {
            if (![c isKindOfClass:[BasisUINodeView class]]) {
                continue;
            }
            BasisUINodeView *cv = (BasisUINodeView *)c;
            if (!firstChild) {
                [out appendString:@","];
            }
            firstChild = NO;
            [out appendFormat:@"%" PRId32, cv.viewId];
        }
        CGRect frame = v.frame;
        [out appendString:@"],\"frame\":{\"x\":"];
        appendFixed2(out, (double)frame.origin.x);
        [out appendString:@",\"y\":"];
        appendFixed2(out, (double)frame.origin.y);
        [out appendString:@",\"w\":"];
        appendFixed2(out, (double)frame.size.width);
        [out appendString:@",\"h\":"];
        appendFixed2(out, (double)frame.size.height);
        [out appendString:@"},\"bg\":"];
        appendRGBAHex(out, BasisUIRGBAFromUIColor(v.backgroundColor));
        [out appendString:@",\"border\":"];
        appendRGBAHex(out, BasisUIRGBAFromCGColor(v.layer.borderColor));
        [out appendString:@",\"border_w\":"];
        appendFixed2(out, (double)v.layer.borderWidth);
        [out appendString:@",\"radius\":"];
        appendFixed2(out, (double)v.layer.cornerRadius);
        [out appendString:@",\"opacity\":"];
        appendFixed2(out, (double)v.alpha);
        [out appendString:@",\"a11y_role\":"];
        appendJSONString(out, [NSString stringWithUTF8String:basis_ui_a11y_role_name(v.a11yRole)]);
        [out appendString:@",\"a11y_label\":"];
        appendJSONString(out, v.accessibilityLabel ?: @"");

        if ([v isKindOfClass:[BasisUITextView class]]) {
            BasisUITextView *tv = (BasisUITextView *)v;
            if (tv.hasShapedText) {
                [out appendFormat:@",\"has_shaped_text_id\":%s,\"text\":",
                                  (tv.shapedTextId > 0) ? "true" : "false"];
                appendJSONString(out, tv.renderedText ?: @"");
                [out appendString:@",\"text_rgba\":"];
                appendRGBAHex(out, tv.textRGBA);
                [out appendString:@",\"font_size\":"];
                appendFixed2(out, tv.fontSize);
            }
        }
        if ([v isKindOfClass:[BasisUIImageView class]]) {
            BasisUIImageView *iv = (BasisUIImageView *)v;
            [out appendString:@",\"image_source\":"];
            appendJSONString(out, iv.imageSource ?: @"");
            [out appendFormat:@",\"image_request_id\":%" PRId32 ",\"image_tint\":",
                              iv.imageRequestId];
            appendRGBAHex(out, iv.imageTintRGBA);
        }
        if ([v isKindOfClass:[BasisUIScrollView class]]) {
            BasisUIScrollView *sv = (BasisUIScrollView *)v;
            CGSize cs = sv.hasScrollProps ? sv.scrollView.contentSize : CGSizeZero;
            CGPoint co = sv.scrollView.bounds.origin;
            [out appendString:@",\"scroll_content_w\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)cs.width));
            [out appendString:@",\"scroll_content_h\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)cs.height));
            [out appendString:@",\"scroll_offset_x\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)co.x));
            [out appendString:@",\"scroll_offset_y\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)co.y));
        }
        if ([v isKindOfClass:[BasisUITextInputNodeView class]]) {
            BasisUITextInputNodeView *ti = (BasisUITextInputNodeView *)v;
            BasisUITextInputSnapshot *snap = [ti captureLiveSnapshot];
            basis_ui_autofill_kind_t liveAutofill = [ti liveAutofillKind];
            [out appendString:@",\"input_text\":"];
            appendJSONString(out, snap.text);
            [out appendString:@",\"input_placeholder\":"];
            appendJSONString(out, ti.placeholderText ?: @"");
            [out appendFormat:@",\"input_sel_start\":%" PRId32
                              @",\"input_sel_end\":%" PRId32
                              @",\"input_marked_start\":%" PRId32
                              @",\"input_marked_end\":%" PRId32
                              @",\"input_focused\":%s"
                              @",\"input_multiline\":%s"
                              @",\"input_autofill\":",
                              snap.selStart,
                              snap.selEnd,
                              snap.markedStart,
                              snap.markedEnd,
                              snap.focused ? "true" : "false",
                              (ti.viewKind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD) ? "true" : "false"];
            appendJSONString(
                out, [NSString stringWithUTF8String:basis_ui_autofill_kind_name(liveAutofill)]);
            [out appendFormat:@",\"input_version\":%" PRId32, ti.localVersion];
        }
        [out appendString:@"}"];

        [self appendViewPreorder:childContainer into:out first:first];
    }
}

- (NSString *)goldenStepJSONForStepName:(NSString *)stepName
                               accepted:(BOOL)accepted
                      layoutSolvesDelta:(int32_t)layoutSolvesDelta
                      textMeasuresDelta:(int32_t)textMeasuresDelta
                               frameOps:(int32_t)frameOps
                staleImageEventsIgnored:(int32_t)staleImageEventsIgnored {
    NSMutableString *out = [NSMutableString stringWithCapacity:4096];
    [out appendString:@"{\"step_name\":"];
    appendJSONString(out, stepName);
    [out appendFormat:@",\"host_gen\":%" PRId32
                      @",\"accepted\":%s"
                      @",\"layout_solves_delta\":%" PRId32
                      @",\"text_measures_delta\":%" PRId32
                      @",\"frame_ops\":%" PRId32
                      @",\"active_views\":%lu"
                      @",\"active_text_pool_entries\":%zu"
                      @",\"pool_violations\":%" PRId32
                      @",\"stale_image_events_ignored\":%" PRId32
                      @",\"root_children\":[",
                      self.hostGen,
                      accepted ? "true" : "false",
                      layoutSolvesDelta,
                      textMeasuresDelta,
                      frameOps,
                      (unsigned long)_viewsById.count,
                      _pool.active_count,
                      _pool.violation_count,
                      staleImageEventsIgnored];
    BOOL firstRoot = YES;
    for (UIView *sub in self.rootContainerView.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *v = (BasisUINodeView *)sub;
        if (!firstRoot) {
            [out appendString:@","];
        }
        firstRoot = NO;
        [out appendFormat:@"%" PRId32, v.viewId];
    }
    [out appendString:@"],\"views\":["];
    BOOL firstView = YES;
    [self appendViewPreorder:self.rootContainerView into:out first:&firstView];
    [out appendString:@"]}"];
    return out;
}

typedef struct BasisUINavCanvasProbeSpec {
    const char *name;
    double x;
    double y;
} BasisUINavCanvasProbeSpec;

static const BasisUINavCanvasProbeSpec kBasisUIChartCanvasProbes[] = {
    {"bar1_init", 40.0, 70.0},
    {"bar1_drag", 88.0, 70.0},
    {"bar1_inc", 124.0, 70.0},
    {"bar2", 200.0, 70.0},
    {"blank", 280.0, 110.0},
};

static const BasisUINavCanvasProbeSpec kBasisUISparklineCanvasProbes[] = {
    {"spark_bar", 36.0, 28.0},
    {"spark_bar2", 96.0, 30.0},
    {"spark_blank", 280.0, 28.0},
};

- (nullable BasisUICanvasView *)findMatchingRefCanvasInHost:(BasisUIHost * _Nullable)refHost
                                                  forCanvas:(BasisUICanvasView *)canvas {
    if (refHost == nil || canvas == nil) {
        return nil;
    }
    NSString *label = canvas.accessibilityLabel ?: @"";
    BasisUINodeView *byId = [refHost viewForId:canvas.viewId];
    if ([byId isKindOfClass:[BasisUICanvasView class]] &&
        [(byId.accessibilityLabel ?: @"") isEqualToString:label]) {
        return (BasisUICanvasView *)byId;
    }
    BasisUINodeView *byLabel = [refHost viewWithAccessibilityLabel:label];
    if ([byLabel isKindOfClass:[BasisUICanvasView class]]) {
        return (BasisUICanvasView *)byLabel;
    }
    return nil;
}

- (void)appendNavCanvasViewPreorder:(UIView *)parent
                            refHost:(BasisUIHost * _Nullable)refHost
                               into:(NSMutableString *)out
                              first:(BOOL *)first {
    for (UIView *sub in parent.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *v = (BasisUINodeView *)sub;
        if (!*first) {
            [out appendString:@","];
        }
        *first = NO;

        [out appendFormat:@"{\"view_id\":%" PRId32 ",\"kind\":", v.viewId];
        appendJSONString(out, [NSString stringWithUTF8String:basis_ui_view_kind_name(v.viewKind)]);
        [out appendFormat:@",\"parent_id\":%" PRId32 ",\"children\":[", v.parentViewId];
        UIView *childContainer = v.contentContainerView;
        BOOL firstChild = YES;
        for (UIView *c in childContainer.subviews) {
            if (![c isKindOfClass:[BasisUINodeView class]]) {
                continue;
            }
            BasisUINodeView *cv = (BasisUINodeView *)c;
            if (!firstChild) {
                [out appendString:@","];
            }
            firstChild = NO;
            [out appendFormat:@"%" PRId32, cv.viewId];
        }
        CGRect frame = v.frame;
        [out appendString:@"],\"frame\":{\"x\":"];
        appendFixed2(out, (double)frame.origin.x);
        [out appendString:@",\"y\":"];
        appendFixed2(out, (double)frame.origin.y);
        [out appendString:@",\"w\":"];
        appendFixed2(out, (double)frame.size.width);
        [out appendString:@",\"h\":"];
        appendFixed2(out, (double)frame.size.height);
        [out appendString:@"},\"bg\":"];
        appendRGBAHex(out, BasisUIRGBAFromUIColor(v.backgroundColor));
        [out appendString:@",\"border\":"];
        appendRGBAHex(out, BasisUIRGBAFromCGColor(v.layer.borderColor));
        [out appendString:@",\"border_w\":"];
        appendFixed2(out, (double)v.layer.borderWidth);
        [out appendString:@",\"radius\":"];
        appendFixed2(out, (double)v.layer.cornerRadius);
        [out appendString:@",\"opacity\":"];
        appendFixed2(out, (double)v.alpha);
        [out appendString:@",\"a11y_role\":"];
        appendJSONString(out, [NSString stringWithUTF8String:basis_ui_a11y_role_name(v.a11yRole)]);
        [out appendString:@",\"a11y_label\":"];
        appendJSONString(out, v.accessibilityLabel ?: @"");
        [out appendFormat:@",\"a11y_isolated\":%s", v.accessibilityElementsHidden ? "true" : "false"];

        if ([v isKindOfClass:[BasisUITextView class]]) {
            BasisUITextView *tv = (BasisUITextView *)v;
            if (tv.hasShapedText) {
                [out appendFormat:@",\"has_shaped_text_id\":%s,\"text\":",
                                  (tv.shapedTextId > 0) ? "true" : "false"];
                appendJSONString(out, tv.renderedText ?: @"");
                [out appendString:@",\"text_rgba\":"];
                appendRGBAHex(out, tv.textRGBA);
                [out appendString:@",\"font_size\":"];
                appendFixed2(out, tv.fontSize);
            }
        }
        if ([v isKindOfClass:[BasisUIImageView class]]) {
            BasisUIImageView *iv = (BasisUIImageView *)v;
            [out appendString:@",\"image_source\":"];
            appendJSONString(out, iv.imageSource ?: @"");
            [out appendFormat:@",\"image_request_id\":%" PRId32 ",\"image_tint\":",
                              iv.imageRequestId];
            appendRGBAHex(out, iv.imageTintRGBA);
        }
        if ([v isKindOfClass:[BasisUIScrollView class]]) {
            BasisUIScrollView *sv = (BasisUIScrollView *)v;
            CGSize cs = sv.hasScrollProps ? sv.scrollView.contentSize : CGSizeZero;
            CGPoint co = sv.scrollView.bounds.origin;
            [out appendString:@",\"scroll_content_w\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)cs.width));
            [out appendString:@",\"scroll_content_h\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)cs.height));
            [out appendString:@",\"scroll_offset_x\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)co.x));
            [out appendString:@",\"scroll_offset_y\":"];
            appendFixed2(out, sanitizeNonNegDoubleHost((double)co.y));
        }
        if ([v isKindOfClass:[BasisUITextInputNodeView class]]) {
            BasisUITextInputNodeView *ti = (BasisUITextInputNodeView *)v;
            BasisUITextInputSnapshot *snap = [ti captureLiveSnapshot];
            basis_ui_autofill_kind_t liveAutofill = [ti liveAutofillKind];
            [out appendString:@",\"input_text\":"];
            appendJSONString(out, snap.text);
            [out appendString:@",\"input_placeholder\":"];
            appendJSONString(out, ti.placeholderText ?: @"");
            [out appendFormat:@",\"input_sel_start\":%" PRId32
                              @",\"input_sel_end\":%" PRId32
                              @",\"input_marked_start\":%" PRId32
                              @",\"input_marked_end\":%" PRId32
                              @",\"input_focused\":%s"
                              @",\"input_multiline\":%s"
                              @",\"input_autofill\":",
                              snap.selStart,
                              snap.selEnd,
                              snap.markedStart,
                              snap.markedEnd,
                              snap.focused ? "true" : "false",
                              (ti.viewKind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD) ? "true" : "false"];
            appendJSONString(
                out, [NSString stringWithUTF8String:basis_ui_autofill_kind_name(liveAutofill)]);
            [out appendFormat:@",\"input_version\":%" PRId32, ti.localVersion];
        }
        if ([v isKindOfClass:[BasisUINavOverlayNodeView class]]) {
            BasisUINavOverlayNodeView *ov = (BasisUINavOverlayNodeView *)v;
            int32_t activePage = ov.hasNavOverlayProps ? ov.navActivePageViewId : 0;
            int32_t txId = ov.hasNavOverlayProps ? ov.navTransactionId : 0;
            int32_t nf = ov.hasNavOverlayProps ? ov.navFlags : 0;
            double prog = ov.hasNavOverlayProps ? ov.navProgress : 0.0;
            [out appendFormat:@",\"nav_active_page_view_id\":%" PRId32
                              @",\"nav_tx_id\":%" PRId32
                              @",\"nav_modal_a11y_isolate\":%s"
                              @",\"nav_restore_focus\":%s"
                              @",\"nav_sheet_open\":%s"
                              @",\"nav_progress\":",
                              activePage,
                              txId,
                              (nf & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0 ? "true" : "false",
                              (nf & BASIS_UI_NAV_FLAG_RESTORE_FOCUS) != 0 ? "true" : "false",
                              (nf & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0 ? "true" : "false"];
            appendFixed2(out, prog);
            [out appendFormat:@",\"nav_focus_restore_count\":%" PRId32, ov.focusRestoreCount];
        }
        if ([v isKindOfClass:[BasisUICanvasView class]]) {
            BasisUICanvasView *cv = (BasisUICanvasView *)v;
            int32_t wPx = cv.hasBacking ? cv.backingWidthPx : 0;
            int32_t hPx = cv.hasBacking ? cv.backingHeightPx : 0;
            int32_t diffPx = -1;
            if (cv.hasBacking) {
                BasisUICanvasView *refCv = [self findMatchingRefCanvasInHost:refHost forCanvas:cv];
                if (refCv != nil && refCv.hasBacking) {
                    diffPx = [cv diffPixelsAgainstCanvas:refCv];
                }
            }
            [out appendFormat:@",\"canvas_width_px\":%" PRId32
                              @",\"canvas_height_px\":%" PRId32
                              @",\"canvas_active_text_count\":%zu"
                              @",\"canvas_frame_count\":%" PRId32
                              @",\"canvas_full_redraw_count\":%" PRId32
                              @",\"canvas_ref_diff_pixels\":%" PRId32
                              @",\"canvas_a11y_nodes\":[",
                              wPx,
                              hPx,
                              cv.heldTextCount,
                              cv.canvasFrameCount,
                              cv.canvasFullRedrawCount,
                              diffPx];
            BOOL firstNode = YES;
            for (id obj in cv.accessibilityElements) {
                if (![obj isKindOfClass:[BasisUICanvasA11yElement class]]) {
                    continue;
                }
                BasisUICanvasA11yElement *el = (BasisUICanvasA11yElement *)obj;
                if (!firstNode) {
                    [out appendString:@","];
                }
                firstNode = NO;
                CGRect nf = el.accessibilityFrameInContainerSpace;
                [out appendFormat:@"{\"item_id\":%" PRId32 ",\"role\":", el.itemId];
                appendJSONString(
                    out, [NSString stringWithUTF8String:basis_ui_a11y_role_name(el.nodeRole)]);
                [out appendFormat:@",\"actions_mask\":%" PRId32 ",\"frame\":{\"x\":", el.actionsMask];
                appendFixed2(out, (double)nf.origin.x);
                [out appendString:@",\"y\":"];
                appendFixed2(out, (double)nf.origin.y);
                [out appendString:@",\"w\":"];
                appendFixed2(out, (double)nf.size.width);
                [out appendString:@",\"h\":"];
                appendFixed2(out, (double)nf.size.height);
                [out appendString:@"},\"label\":"];
                appendJSONString(out, el.accessibilityLabel ?: @"");
                [out appendString:@",\"value\":"];
                appendJSONString(out, el.accessibilityValue ?: @"");
                [out appendString:@"}"];
            }
            [out appendString:@"],\"canvas_probes\":["];
            if (cv.hasBacking) {
                const BasisUINavCanvasProbeSpec *specs = NULL;
                size_t specCount = 0U;
                NSString *canvasLabel = cv.accessibilityLabel ?: @"";
                if ([canvasLabel isEqualToString:@"Chart Canvas"]) {
                    specs = kBasisUIChartCanvasProbes;
                    specCount = sizeof(kBasisUIChartCanvasProbes) / sizeof(kBasisUIChartCanvasProbes[0]);
                } else if ([canvasLabel isEqualToString:@"Mini Sparkline Canvas"]) {
                    specs = kBasisUISparklineCanvasProbes;
                    specCount =
                        sizeof(kBasisUISparklineCanvasProbes) / sizeof(kBasisUISparklineCanvasProbes[0]);
                }
                for (size_t j = 0U; j < specCount; j++) {
                    if (j > 0U) {
                        [out appendString:@","];
                    }
                    uint32_t rgba = [cv sampleLogicalRGBAWithX:specs[j].x y:specs[j].y];
                    [out appendString:@"{\"name\":"];
                    appendJSONString(out, [NSString stringWithUTF8String:specs[j].name]);
                    [out appendString:@",\"x\":"];
                    appendFixed2(out, specs[j].x);
                    [out appendString:@",\"y\":"];
                    appendFixed2(out, specs[j].y);
                    [out appendString:@",\"rgba\":"];
                    appendRGBAHex(out, rgba);
                    [out appendString:@"}"];
                }
            }
            [out appendString:@"]"];
        }
        [out appendString:@"}"];

        [self appendNavCanvasViewPreorder:childContainer refHost:refHost into:out first:first];
    }
}

- (NSString *)navCanvasGoldenStepJSONForStepName:(NSString *)stepName
                                         refHost:(BasisUIHost * _Nullable)refHost
                                        accepted:(BOOL)accepted
                               layoutSolvesDelta:(int32_t)layoutSolvesDelta
                               textMeasuresDelta:(int32_t)textMeasuresDelta
                                        frameOps:(int32_t)frameOps
                             pointerArbitrations:(NSArray<NSNumber *> * _Nullable)pointerArbitrations {
    int32_t violations = _pool.violation_count + _pool.premature_release_count;
    NSMutableString *out = [NSMutableString stringWithCapacity:8192];
    [out appendString:@"{\"step_name\":"];
    appendJSONString(out, stepName);
    [out appendFormat:@",\"host_gen\":%" PRId32
                      @",\"accepted\":%s"
                      @",\"layout_solves_delta\":%" PRId32
                      @",\"text_measures_delta\":%" PRId32
                      @",\"frame_ops\":%" PRId32
                      @",\"active_views\":%lu"
                      @",\"active_text_pool_entries\":%zu"
                      @",\"pool_violations\":%" PRId32
                      @",\"pointer_arbitrations\":[",
                      self.hostGen,
                      accepted ? "true" : "false",
                      layoutSolvesDelta,
                      textMeasuresDelta,
                      frameOps,
                      (unsigned long)_viewsById.count,
                      _pool.active_count,
                      violations];
    for (NSUInteger i = 0U; i < pointerArbitrations.count; i++) {
        if (i > 0U) {
            [out appendString:@","];
        }
        [out appendFormat:@"%" PRId32, pointerArbitrations[i].intValue];
    }
    [out appendFormat:@"],\"haptic_count\":%" PRId32
                      @",\"last_haptic_seq\":%" PRId32
                      @",\"last_haptic_kind\":",
                      self.hapticCount,
                      self.lastHapticSeq];
    appendJSONString(
        out,
        [NSString stringWithUTF8String:
            (self.hapticCount > 0 ? basis_ui_haptic_kind_name(self.lastHapticKind) : "None")]);
    [out appendString:@",\"root_children\":["];
    BOOL firstRoot = YES;
    for (UIView *sub in self.rootContainerView.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *v = (BasisUINodeView *)sub;
        if (!firstRoot) {
            [out appendString:@","];
        }
        firstRoot = NO;
        [out appendFormat:@"%" PRId32, v.viewId];
    }
    [out appendString:@"],\"views\":["];
    BOOL firstView = YES;
    [self appendNavCanvasViewPreorder:self.rootContainerView
                              refHost:refHost
                                 into:out
                                first:&firstView];
    [out appendString:@"]}"];
    return out;
}

@end

@interface BasisUIHostViewController ()
#if TARGET_OS_SIMULATOR
<BasisUIDevHUDDelegate>
#endif
@property (nonatomic, strong, readwrite, nullable) BasisUIHost *uiHost;
@property (nonatomic, assign, readwrite) int32_t instanceId;
@property (nonatomic, assign, readwrite) BOOL mounted;
@property (nonatomic, assign) CGSize lastEnvSize;
@property (nonatomic, assign) UIEdgeInsets lastEnvSafeArea;
@property (nonatomic, assign) BOOL lastEnvDarkMode;
@property (nonatomic, assign) double lastEnvKeyboardInset;
@property (nonatomic, assign) double lastEnvFontScale;
@property (nonatomic, assign) double currentKeyboardInset;
@property (nonatomic, assign) BOOL scheduledEnvSync;
#if TARGET_OS_SIMULATOR
@property (nonatomic, assign, readwrite) BOOL devModeEnabled;
@property (nonatomic, strong, readwrite, nullable) UIView *businessContainerView;
@property (nonatomic, copy, readwrite, nullable) NSString *devPreviewDir;
@property (nonatomic, copy, nullable) NSString *currentDevAssetsDir;
@property (nonatomic, assign, readwrite) int32_t reloadRounds;
@property (nonatomic, assign, readwrite) int64_t lastAppliedSeq;
@property (nonatomic, assign, readwrite) int64_t lastAppliedAssetsSeq;
@property (nonatomic, assign, readwrite) int64_t lastAppliedCmdSeq;
@property (nonatomic, strong, readwrite, nullable) BasisUIDevReplay *devReplayRecorder;
@property (nonatomic, strong, readwrite, nullable) BasisUIDevHUDView *devHUDView;
@property (nonatomic, assign) int32_t lastHostGen;
@property (nonatomic, strong, nullable) dispatch_source_t devMailboxTimer;
@property (nonatomic, assign) BOOL lastManifestStatValid;
@property (nonatomic, assign) int64_t lastManifestMtimeSec;
@property (nonatomic, assign) int64_t lastManifestMtimeNsec;
@property (nonatomic, assign) int64_t lastManifestSize;
@property (nonatomic, assign) uint64_t lastManifestIno;
@property (nonatomic, assign) BOOL lastCmdStatValid;
@property (nonatomic, assign) int64_t lastCmdMtimeSec;
@property (nonatomic, assign) int64_t lastCmdMtimeNsec;
@property (nonatomic, assign) int64_t lastCmdSize;
@property (nonatomic, assign) uint64_t lastCmdIno;
@property (nonatomic, strong, nullable) UIView *errorBannerView;
@property (nonatomic, strong, nullable) UITextView *errorBannerTextView;
@property (nonatomic, copy, readwrite, nullable) NSString *lastBuildErrorMessage;
#endif
@end

#if TARGET_OS_SIMULATOR
static BOOL basisUIIsDevModeEnabledFromProcess(void) {
    const char *env = getenv("BASIS_DEV_MODE");
    if (env != NULL && strcmp(env, "1") == 0) {
        return YES;
    }
    NSArray<NSString *> *args = [NSProcessInfo processInfo].arguments;
    for (NSString *arg in args) {
        if ([arg isEqualToString:@"--basis-dev-mode"]) {
            return YES;
        }
    }
    return NO;
}

static NSString *basisUIDefaultDevPreviewDir(void) {
    NSString *caches =
        NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    if (caches.length == 0U) {
        caches = NSTemporaryDirectory();
    }
    return [caches stringByAppendingPathComponent:@"BasisPreview"];
}

static NSString *basisUIUnescapeManifestValue(NSString *raw) {
    if (raw.length == 0U || ![raw containsString:@"\\"]) {
        return raw ?: @"";
    }
    NSMutableString *out = [NSMutableString stringWithCapacity:raw.length];
    NSUInteger len = raw.length;
    for (NSUInteger i = 0U; i < len; i++) {
        unichar c = [raw characterAtIndex:i];
        if (c == '\\' && i + 1U < len) {
            unichar next = [raw characterAtIndex:i + 1U];
            if (next == 'n') {
                [out appendString:@"\n"];
                i += 1U;
                continue;
            }
            if (next == 'r') {
                [out appendString:@"\r"];
                i += 1U;
                continue;
            }
            if (next == 't') {
                [out appendString:@"\t"];
                i += 1U;
                continue;
            }
            if (next == '\\') {
                [out appendString:@"\\"];
                i += 1U;
                continue;
            }
        }
        [out appendFormat:@"%C", c];
    }
    return out;
}

static NSDictionary<NSString *, NSString *> *basisUIParseManifestString(NSString *contents) {
    NSMutableDictionary<NSString *, NSString *> *dict = [NSMutableDictionary dictionary];
    NSArray<NSString *> *lines = [contents componentsSeparatedByCharactersInSet:
                                               [NSCharacterSet newlineCharacterSet]];
    for (NSString *rawLine in lines) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:
                                      [NSCharacterSet whitespaceCharacterSet]];
        if (line.length == 0U || [line hasPrefix:@"#"]) {
            continue;
        }
        NSRange eq = [line rangeOfString:@"="];
        if (eq.location == NSNotFound || eq.location == 0U) {
            continue;
        }
        NSString *key = [[line substringToIndex:eq.location]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *val = [line substringFromIndex:eq.location + 1U];
        if (key.length > 0U) {
            dict[key] = val;
        }
    }
    return dict;
}

static BOOL basisUIParseStrictInt64(NSString * _Nullable s, int64_t *outVal) {
    if (s == nil || outVal == NULL) {
        return NO;
    }
    NSString *trimmed = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (trimmed.length == 0U) {
        return NO;
    }
    const char *cstr = trimmed.UTF8String;
    if (cstr == NULL || cstr[0] == '\0') {
        return NO;
    }
    char *endptr = NULL;
    long long parsed = strtoll(cstr, &endptr, 10);
    if (endptr == cstr || *endptr != '\0' || parsed < 0) {
        return NO;
    }
    *outVal = (int64_t)parsed;
    return YES;
}
#endif

static double basisUIDynamicTypeFontScale(void) {
    CGFloat scaled = [[UIFontMetrics defaultMetrics] scaledValueForValue:16.0];
    double ratio = (double)scaled / 16.0;
    if (!isfinite(ratio) || ratio <= 0.0) {
        return 1.0;
    }
    if (ratio > BASIS_UI_MAX_FONT_SCALE) {
        return BASIS_UI_MAX_FONT_SCALE;
    }
    return ratio;
}

@implementation BasisUIHostViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.currentKeyboardInset = 0.0;
    self.lastEnvKeyboardInset = 0.0;
    self.lastEnvFontScale = 1.0;
#if TARGET_OS_SIMULATOR
    if (!self.devModeEnabled && basisUIIsDevModeEnabledFromProcess()) {
        self.devModeEnabled = YES;
        self.devPreviewDir = basisUIDefaultDevPreviewDir();
    }
    if (self.devModeEnabled) {
        [self ensureBusinessContainerView];
        [self ensureDevHUDView];
    }
#endif
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self
           selector:@selector(handleKeyboardFrameNotification:)
               name:UIKeyboardWillChangeFrameNotification
             object:nil];
    [nc addObserver:self
           selector:@selector(handleKeyboardHideNotification:)
               name:UIKeyboardWillHideNotification
             object:nil];
    [nc addObserver:self
           selector:@selector(handleContentSizeCategoryChanged:)
               name:UIContentSizeCategoryDidChangeNotification
             object:nil];
    if (@available(iOS 17.0, *)) {
        __weak typeof(self) weakSelf = self;
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class]]
                          withHandler:^(__kindof id<UITraitEnvironment> traitEnvironment,
                                        UITraitCollection *previousCollection) {
                              (void)traitEnvironment;
                              (void)previousCollection;
                              [weakSelf syncEnvironmentNow];
                          }];
    }
}

- (void)scheduleSyncEnvironment {
    if (self.scheduledEnvSync) {
        return;
    }
    self.scheduledEnvSync = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        BasisUIHostViewController *strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        strongSelf.scheduledEnvSync = NO;
        [strongSelf syncEnvironmentNow];
    });
}

- (void)handleKeyboardFrameNotification:(NSNotification *)note {
    NSValue *endVal = note.userInfo[UIKeyboardFrameEndUserInfoKey];
    if (endVal == nil || self.view.window == nil) {
        return;
    }
    CGRect kbWindow = [self.view.window convertRect:endVal.CGRectValue fromWindow:nil];
    CGRect kbLocal = [self.view convertRect:kbWindow fromView:self.view.window];
    CGRect overlap = CGRectIntersection(self.view.bounds, kbLocal);
    self.currentKeyboardInset =
        CGRectIsNull(overlap) ? 0.0 : sanitizeNonNegDoubleHost((double)overlap.size.height);
    [self scheduleSyncEnvironment];
}

- (void)handleKeyboardHideNotification:(NSNotification *)note {
    (void)note;
    self.currentKeyboardInset = 0.0;
    [self scheduleSyncEnvironment];
}

- (void)handleContentSizeCategoryChanged:(NSNotification *)note {
    (void)note;
    [self scheduleSyncEnvironment];
}

- (UIView *)activeHostContainerView {
#if TARGET_OS_SIMULATOR
    if (self.devModeEnabled) {
        return [self ensureBusinessContainerView];
    }
#endif
    return self.view;
}

- (void)mountIfNeeded {
    if (self.mounted) {
        return;
    }
    CGSize size = self.view.bounds.size;
    if (size.width <= 0.0 || size.height <= 0.0) {
        return;
    }
#if TARGET_OS_SIMULATOR
    if (!self.devModeEnabled && basisUIIsDevModeEnabledFromProcess()) {
        self.devModeEnabled = YES;
        self.devPreviewDir = basisUIDefaultDevPreviewDir();
    }
#endif
    BasisUIBackend *backend = [BasisUIBackend staticBackend];
    [backend ensureMoonBitInitialized];
    double scale = (double)(self.view.window.screen.scale > 0.0 ? self.view.window.screen.scale : 2.0);
#if TARGET_OS_SIMULATOR
    BOOL dark = self.devModeEnabled
                    ? [self effectiveDarkMode]
                    : (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
#else
    BOOL dark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
#endif
    UIEdgeInsets sa = self.view.safeAreaInsets;
    int32_t initialHostGen = 1;

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:initialHostGen
                                                 poolStartId:1
                                           rootContainerView:[self activeHostContainerView]
                                                     backend:backend];
    host.autoFlushInteractiveEvents = YES;
#if TARGET_OS_SIMULATOR
    if (self.devModeEnabled) {
        if (self.currentDevAssetsDir.length > 0U) {
            host.devAssetsDir = self.currentDevAssetsDir;
        }
        host.devReplayRecorder = [self ensureDevReplayRecorder];
    }
#endif
    int32_t inst = (backend->fn_basis_ui_mount != NULL)
                       ? backend->fn_basis_ui_mount(
                             initialHostGen,
                             (double)size.width,
                             (double)size.height,
                             scale,
                             dark ? 1 : 0,
                             (double)sa.top,
                             (double)sa.left,
                             (double)sa.bottom,
                             (double)sa.right)
                       : 0;
    if (inst <= 0) {
        [host deinitPool];
        return;
    }
    host.activeInstance = inst;
    self.uiHost = host;
    self.instanceId = inst;
    self.mounted = YES;
#if TARGET_OS_SIMULATOR
    self.lastHostGen = initialHostGen;
#endif
    self.lastEnvSize = size;
    self.lastEnvSafeArea = sa;
    self.lastEnvDarkMode = dark;
    self.lastEnvKeyboardInset = 0.0;
    self.lastEnvFontScale = 1.0;
#if TARGET_OS_SIMULATOR
    double initialFontScale = self.devModeEnabled
                                  ? [self effectiveFontScale]
                                  : basisUIDynamicTypeFontScale();
#else
    double initialFontScale = basisUIDynamicTypeFontScale();
#endif
    if (self.currentKeyboardInset > 0.0 || fabs(initialFontScale - 1.0) > 0.001) {
        self.lastEnvKeyboardInset = self.currentKeyboardInset;
        self.lastEnvFontScale = initialFontScale;
        (void)[host enqueueEnvironmentDarkMode:dark
                                          size:size
                                         scale:scale
                                      safeArea:sa
                                 keyboardInset:self.currentKeyboardInset
                                     fontScale:initialFontScale
                                      instance:inst];
    }
    (void)[host tickInstance:inst];
    printf("BASIS_UI_IOS_SMOKE mounted=1 views=%lu accepted_frames=%" PRId32 " instance=%" PRId32 "\n",
           (unsigned long)[host activeViewCount],
           host.acceptedFrames,
           inst);
    fflush(stdout);
#if TARGET_OS_SIMULATOR
    if (self.devModeEnabled) {
        [self ensureDevHUDView];
        [self.devHUDView refreshOverlaysAndReadout];
        [self ensureDevPreviewDirExists];
        [self writeDevAckWithSeq:self.lastAppliedSeq
                           dylib:self.uiHost.backend.dylibPath.lastPathComponent ?: @""
                       assetsSeq:self.lastAppliedAssetsSeq
                       assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                              ok:YES
                    cleanDispose:YES
                       poolClean:YES
                       dlcloseOk:YES
                  reloadedAssets:0U
                           error:@""];
        [self startDevMailboxTimerIfNeeded];
        [self pollDevMailbox];
    }
#endif
}

#if TARGET_OS_SIMULATOR
- (UIView *)ensureBusinessContainerView {
    if (self.businessContainerView != nil) {
        return self.businessContainerView;
    }
    UIView *container = [[UIView alloc] initWithFrame:self.view.bounds];
    container.backgroundColor = UIColor.clearColor;
    container.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view insertSubview:container atIndex:0];
    self.businessContainerView = container;
    return container;
}

- (BasisUIDevHUDView *)ensureDevHUDView {
    if (self.devHUDView != nil) {
        return self.devHUDView;
    }
    BasisUIDevHUDView *hud = [[BasisUIDevHUDView alloc] initWithFrame:self.view.bounds];
    hud.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    hud.delegate = self;
    hud.darkModeOverride = self.devDarkModeOverride;
    hud.fontScaleOverride = self.devFontScaleOverride;
    [self.view addSubview:hud];
    self.devHUDView = hud;
    if (self.errorBannerView != nil && !self.errorBannerView.hidden) {
        [self.view bringSubviewToFront:self.errorBannerView];
    }
    return hud;
}

- (BOOL)effectiveDarkMode {
    switch (self.devDarkModeOverride) {
        case BasisUIDevDarkModeOverrideLight:
            return NO;
        case BasisUIDevDarkModeOverrideDark:
            return YES;
        case BasisUIDevDarkModeOverrideAuto:
            return (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    }
    return (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
}

- (double)effectiveFontScale {
    if (self.devFontScaleOverride > 0.0 && isfinite(self.devFontScaleOverride)) {
        return MIN(self.devFontScaleOverride, BASIS_UI_MAX_FONT_SCALE);
    }
    return basisUIDynamicTypeFontScale();
}

- (void)setDevDarkModeOverride:(BasisUIDevDarkModeOverride)devDarkModeOverride {
    _devDarkModeOverride = devDarkModeOverride;
    if (self.devHUDView != nil) {
        self.devHUDView.darkModeOverride = devDarkModeOverride;
    }
    if (@available(iOS 13.0, *)) {
        switch (devDarkModeOverride) {
            case BasisUIDevDarkModeOverrideAuto:
                self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
                break;
            case BasisUIDevDarkModeOverrideLight:
                self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
                break;
            case BasisUIDevDarkModeOverrideDark:
                self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
                break;
        }
    }
    [self syncEnvironmentNow];
    [self.devHUDView refreshOverlaysAndReadout];
}

- (void)setDevFontScaleOverride:(double)devFontScaleOverride {
    double sanitized = (devFontScaleOverride > 0.0 && isfinite(devFontScaleOverride))
                           ? MIN(devFontScaleOverride, BASIS_UI_MAX_FONT_SCALE)
                           : 0.0;
    _devFontScaleOverride = sanitized;
    if (self.devHUDView != nil) {
        self.devHUDView.fontScaleOverride = sanitized;
    }
    [self syncEnvironmentNow];
    [self.devHUDView refreshOverlaysAndReadout];
}

#pragma mark - BasisUIDevHUDDelegate

- (nullable BasisUIHost *)devHUDActiveHost:(BasisUIDevHUDView *)hud {
    (void)hud;
    return self.uiHost;
}

- (nullable UIView *)devHUDBusinessContainerView:(BasisUIDevHUDView *)hud {
    (void)hud;
    return self.businessContainerView;
}

- (void)devHUD:(BasisUIDevHUDView *)hud didChangeDarkModeOverride:(BasisUIDevDarkModeOverride)override {
    (void)hud;
    self.devDarkModeOverride = override;
}

- (void)devHUD:(BasisUIDevHUDView *)hud didChangeFontScaleOverride:(double)fontScale {
    (void)hud;
    self.devFontScaleOverride = fontScale;
}

- (void)devHUDDidRequestReload:(BasisUIDevHUDView *)hud {
    (void)hud;
    if (!self.devModeEnabled) {
        return;
    }
    int64_t seqBefore = self.lastAppliedSeq;
    int64_t assetsBefore = self.lastAppliedAssetsSeq;
    NSString *manifestPath =
        [self.devPreviewDir stringByAppendingPathComponent:@"manifest.txt"];
    if (manifestPath.length > 0U &&
        [[NSFileManager defaultManager] fileExistsAtPath:manifestPath]) {
        self.lastManifestStatValid = NO;
        [self pollDevMailbox];
    }
    BOOL mailboxAdvanced =
        (self.lastAppliedSeq != seqBefore) || (self.lastAppliedAssetsSeq != assetsBefore);
    if (!mailboxAdvanced && self.uiHost != nil) {
        (void)[self remountSameBackendKeepingReplay:YES];
    }
    [self.devHUDView refreshOverlaysAndReadout];
}

- (void)devHUDDidRequestResetState:(BasisUIDevHUDView *)hud {
    (void)hud;
    (void)[self resetDevStateAndRemount];
}

- (BOOL)devHUDEffectiveDarkMode:(BasisUIDevHUDView *)hud {
    (void)hud;
    return [self effectiveDarkMode];
}

- (double)devHUDEffectiveFontScale:(BasisUIDevHUDView *)hud {
    (void)hud;
    return [self effectiveFontScale];
}

- (void)ensureDevPreviewDirExists {
    if (self.devPreviewDir.length == 0U) {
        self.devPreviewDir = basisUIDefaultDevPreviewDir();
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:self.devPreviewDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
}

- (BasisUIDevReplay *)ensureDevReplayRecorder {
    if (self.devReplayRecorder == nil) {
        self.devReplayRecorder = [[BasisUIDevReplay alloc] init];
    }
    return self.devReplayRecorder;
}

- (void)enableDevModeWithPreviewDir:(NSString *)previewDir {
    self.devModeEnabled = YES;
    self.devPreviewDir =
        (previewDir.length > 0U) ? [previewDir copy] : basisUIDefaultDevPreviewDir();
    [self ensureDevPreviewDirExists];
    BasisUIDevReplay *recorder = [self ensureDevReplayRecorder];
    if (self.isViewLoaded) {
        [self ensureBusinessContainerView];
        [self ensureDevHUDView];
    }
    if (self.uiHost != nil) {
        self.uiHost.devReplayRecorder = recorder;
    }
    if (self.mounted) {
        [self startDevMailboxTimerIfNeeded];
    }
}

- (void)stopDevMailboxTimer {
    if (self.devMailboxTimer != nil) {
        dispatch_source_cancel(self.devMailboxTimer);
        self.devMailboxTimer = nil;
    }
}

- (void)startDevMailboxTimerIfNeeded {
    if (!self.devModeEnabled || self.devMailboxTimer != nil) {
        return;
    }
    [self ensureDevPreviewDirExists];
    dispatch_source_t timer =
        dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    if (timer == nil) {
        return;
    }
    dispatch_source_set_timer(
        timer,
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(50 * NSEC_PER_MSEC)),
        (uint64_t)(50 * NSEC_PER_MSEC),
        (uint64_t)(10 * NSEC_PER_MSEC));
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(timer, ^{
        [weakSelf pollDevMailbox];
    });
    self.devMailboxTimer = timer;
    dispatch_resume(timer);
}

- (void)pollDevCommandMailbox {
    if (!self.devModeEnabled || self.devPreviewDir.length == 0U) {
        return;
    }
    NSString *cmdPath = [self.devPreviewDir stringByAppendingPathComponent:@"cmd.txt"];
    const char *cPath = cmdPath.fileSystemRepresentation;
    if (cPath == NULL) {
        return;
    }
    struct stat st;
    if (stat(cPath, &st) != 0 || !S_ISREG(st.st_mode)) {
        return;
    }
    int64_t mtimeSec = (int64_t)st.st_mtimespec.tv_sec;
    int64_t mtimeNsec = (int64_t)st.st_mtimespec.tv_nsec;
    int64_t fsize = (int64_t)st.st_size;
    uint64_t ino = (uint64_t)st.st_ino;
    if (self.lastCmdStatValid &&
        mtimeSec == self.lastCmdMtimeSec &&
        mtimeNsec == self.lastCmdMtimeNsec &&
        fsize == self.lastCmdSize &&
        ino == self.lastCmdIno) {
        return;
    }
    self.lastCmdStatValid = YES;
    self.lastCmdMtimeSec = mtimeSec;
    self.lastCmdMtimeNsec = mtimeNsec;
    self.lastCmdSize = fsize;
    self.lastCmdIno = ino;
    (void)[self processDevCommandAtPath:cmdPath];
}

- (void)pollDevMailbox {
    if (!self.devModeEnabled || self.devPreviewDir.length == 0U) {
        return;
    }
    NSString *manifestPath = [self.devPreviewDir stringByAppendingPathComponent:@"manifest.txt"];
    const char *cPath = manifestPath.fileSystemRepresentation;
    if (cPath != NULL) {
        struct stat st;
        if (stat(cPath, &st) == 0 && S_ISREG(st.st_mode)) {
            int64_t mtimeSec = (int64_t)st.st_mtimespec.tv_sec;
            int64_t mtimeNsec = (int64_t)st.st_mtimespec.tv_nsec;
            int64_t fsize = (int64_t)st.st_size;
            uint64_t ino = (uint64_t)st.st_ino;
            if (!self.lastManifestStatValid ||
                mtimeSec != self.lastManifestMtimeSec ||
                mtimeNsec != self.lastManifestMtimeNsec ||
                fsize != self.lastManifestSize ||
                ino != self.lastManifestIno) {
                self.lastManifestStatValid = YES;
                self.lastManifestMtimeSec = mtimeSec;
                self.lastManifestMtimeNsec = mtimeNsec;
                self.lastManifestSize = fsize;
                self.lastManifestIno = ino;
                (void)[self processDevManifestAtPath:manifestPath];
            }
        }
    }
    [self pollDevCommandMailbox];
}

- (void)writeDevAckWithSeq:(int64_t)seq
                     dylib:(NSString *)dylibName
                 assetsSeq:(int64_t)assetsSeq
                 assetsDir:(NSString *)assetsDirName
                        ok:(BOOL)ok
              cleanDispose:(BOOL)cleanDispose
                 poolClean:(BOOL)poolClean
                 dlcloseOk:(BOOL)dlcloseOk
            reloadedAssets:(NSUInteger)reloadedAssets
                     error:(NSString *)errorMessage {
    if (self.devPreviewDir.length == 0U) {
        return;
    }
    [self ensureDevPreviewDirExists];
    NSMutableString *json = [NSMutableString stringWithCapacity:512];
    [json appendFormat:@"{\"pid\":%d,\"seq\":%" PRId64 ",\"dylib\":", (int)getpid(), seq];
    appendJSONString(json, dylibName ?: @"");
    [json appendFormat:@",\"assets_seq\":%" PRId64 ",\"assets_dir\":", assetsSeq];
    appendJSONString(json, assetsDirName ?: @"");
    [json appendFormat:@",\"ok\":%s,\"mounted\":%s,\"views\":%lu,\"accepted_frames\":%" PRId32
                       @",\"host_gen\":%" PRId32 ",\"instance\":%" PRId32
                       @",\"clean_dispose\":%d,\"pool_clean\":%d,\"dlclose_ok\":%d"
                       @",\"is_dynamic\":%d,\"reloaded_assets\":%lu,\"reload_rounds\":%" PRId32
                       @",\"error\":",
                       ok ? "true" : "false",
                       self.mounted ? "true" : "false",
                       (unsigned long)(self.uiHost != nil ? [self.uiHost activeViewCount] : 0U),
                       self.uiHost != nil ? self.uiHost.acceptedFrames : 0,
                       self.uiHost != nil ? self.uiHost.hostGen : 0,
                       self.instanceId,
                       cleanDispose ? 1 : 0,
                       poolClean ? 1 : 0,
                       dlcloseOk ? 1 : 0,
                       (self.uiHost != nil && self.uiHost.backend.isDynamic) ? 1 : 0,
                       (unsigned long)reloadedAssets,
                       self.reloadRounds];
    appendJSONString(json, errorMessage ?: @"");
    BasisUIDevReplay *rec = self.devReplayRecorder;
    [json appendFormat:@",\"recorded_events\":%lu,\"dropped_events\":%lu"
                       @",\"replayed_events\":%lu,\"skipped_events\":%lu"
                       @",\"fallback_matches\":%lu"
                       @",\"hud_mounted\":%d,\"hud_dark_override\":",
                       (unsigned long)(rec != nil ? rec.recordedCount : 0U),
                       (unsigned long)(rec != nil ? rec.droppedCount : 0U),
                       (unsigned long)(rec != nil ? rec.lastReplayedCount : 0U),
                       (unsigned long)(rec != nil ? rec.lastSkippedCount : 0U),
                       (unsigned long)(rec != nil ? rec.lastFallbackMatchCount : 0U),
                       self.devHUDView != nil ? 1 : 0];
    appendJSONString(json, BasisUIDevDarkModeOverrideName(self.devDarkModeOverride));
    [json appendString:@",\"hud_font_scale_override\":"];
    appendFixed2(json, self.devFontScaleOverride);
    [json appendFormat:@",\"hud_effective_dark\":%s,\"hud_effective_font_scale\":",
                       [self effectiveDarkMode] ? "true" : "false"];
    appendFixed2(json, [self effectiveFontScale]);
    [json appendFormat:@",\"hud_audit_count\":%lu",
                       (unsigned long)(self.devHUDView != nil ? self.devHUDView.auditViolations.count : 0U)];
    [json appendString:@",\"ui_nodes\":"];
    if (self.uiHost != nil) {
        [self.uiHost appendDevViewSummaryJSON:json maxNodes:256U];
    } else {
        [json appendString:@"[]"];
    }
    [json appendString:@"}\n"];

    NSString *ackPath = [self.devPreviewDir stringByAppendingPathComponent:@"ack.json"];
    NSString *tmpPath = [self.devPreviewDir
        stringByAppendingPathComponent:[NSString stringWithFormat:@".ack.tmp.%d", (int)getpid()]];
    NSError *writeErr = nil;
    if ([json writeToFile:tmpPath atomically:NO encoding:NSUTF8StringEncoding error:&writeErr]) {
        const char *src = tmpPath.fileSystemRepresentation;
        const char *dst = ackPath.fileSystemRepresentation;
        if (src != NULL && dst != NULL) {
            (void)rename(src, dst);
        }
    }
}

- (BOOL)isErrorBannerVisible {
    return self.errorBannerView != nil && !self.errorBannerView.hidden;
}

- (void)handleErrorBannerDismissTapped:(UIButton *)sender {
    (void)sender;
    [self hideBuildErrorBanner];
}

- (void)showBuildErrorBanner:(NSString *)message {
    NSString *safeMsg = (message.length > 0U) ? [message copy] : @"Unknown hot reload build error";
    self.lastBuildErrorMessage = safeMsg;
    if (!self.isViewLoaded) {
        return;
    }
    if (self.errorBannerView == nil) {
        UIView *banner = [[UIView alloc] initWithFrame:CGRectZero];
        banner.backgroundColor = [UIColor colorWithRed:0.42 green:0.08 blue:0.10 alpha:0.95];
        banner.layer.cornerRadius = 12.0;
        banner.layer.borderColor =
            [UIColor colorWithRed:0.98 green:0.45 blue:0.45 alpha:0.85].CGColor;
        banner.layer.borderWidth = 1.0;
        banner.accessibilityIdentifier = @"BasisDevErrorBanner";
        banner.accessibilityLabel = @"Hot Reload Compile Error";

        UILabel *title = [[UILabel alloc] initWithFrame:CGRectZero];
        title.text = @"Hot Reload Compile Error";
        title.textColor = UIColor.whiteColor;
        title.font = [UIFont boldSystemFontOfSize:13.0];
        title.tag = 1001;
        [banner addSubview:title];

        UIButton *dismiss = [UIButton buttonWithType:UIButtonTypeSystem];
        [dismiss setTitle:@"Dismiss" forState:UIControlStateNormal];
        [dismiss setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        dismiss.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
        dismiss.tag = 1002;
        [dismiss addTarget:self
                      action:@selector(handleErrorBannerDismissTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [banner addSubview:dismiss];

        UITextView *textView = [[UITextView alloc] initWithFrame:CGRectZero];
        textView.backgroundColor = UIColor.clearColor;
        textView.textColor = [UIColor colorWithRed:1.0 green:0.92 blue:0.92 alpha:1.0];
        textView.font = [UIFont monospacedSystemFontOfSize:11.0 weight:UIFontWeightRegular];
        textView.editable = NO;
        textView.selectable = YES;
        textView.textContainerInset = UIEdgeInsetsMake(4.0, 0.0, 4.0, 0.0);
        textView.accessibilityIdentifier = @"BasisDevErrorBannerText";
        [banner addSubview:textView];

        [self.view addSubview:banner];
        self.errorBannerView = banner;
        self.errorBannerTextView = textView;
    }
    self.errorBannerTextView.text = safeMsg;
    self.errorBannerView.hidden = NO;
    [self.view bringSubviewToFront:self.errorBannerView];
    [self layoutErrorBannerIfNeeded];
}

- (void)layoutErrorBannerIfNeeded {
    if (self.errorBannerView == nil || self.errorBannerView.hidden) {
        return;
    }
    UIEdgeInsets sa = self.view.safeAreaInsets;
    CGFloat margin = 12.0;
    CGFloat width = MAX(120.0, self.view.bounds.size.width - margin * 2.0);
    CGFloat height = MIN(220.0, MAX(96.0, self.view.bounds.size.height * 0.28));
    CGFloat top = sa.top + 8.0;
    self.errorBannerView.frame = CGRectMake(margin, top, width, height);

    UIView *title = [self.errorBannerView viewWithTag:1001];
    UIView *dismiss = [self.errorBannerView viewWithTag:1002];
    title.frame = CGRectMake(12.0, 8.0, width - 92.0, 22.0);
    dismiss.frame = CGRectMake(width - 76.0, 4.0, 64.0, 30.0);
    self.errorBannerTextView.frame = CGRectMake(12.0, 34.0, width - 24.0, height - 42.0);
}

- (void)hideBuildErrorBanner {
    self.lastBuildErrorMessage = nil;
    if (self.errorBannerView != nil) {
        self.errorBannerView.hidden = YES;
    }
}

- (BOOL)hotSwapToDylibAtPath:(NSString *)dylibPath
                         seq:(int64_t)seq
                       error:(NSError * _Nullable * _Nullable)outError {
    if (!self.devModeEnabled) {
        if (outError != NULL) {
            *outError = [NSError errorWithDomain:BasisUIBackendErrorDomain
                                            code:BasisUIBackendErrorInvalidPath
                                        userInfo:@{
                                            NSLocalizedDescriptionKey :
                                                @"hotSwapToDylibAtPath requires devModeEnabled"
                                        }];
        }
        return NO;
    }
    NSError *loadErr = nil;
    BasisUIBackend *newBackend = [BasisUIBackend loadDylibAtPath:dylibPath error:&loadErr];
    if (newBackend == nil) {
        NSString *msg = loadErr.localizedDescription ?: @"Failed to load dynamic library";
        if (seq > self.lastAppliedSeq) {
            self.lastAppliedSeq = seq;
        }
        if (outError != NULL) {
            *outError = loadErr;
        }
        [self showBuildErrorBanner:msg];
        [self writeDevAckWithSeq:seq
                           dylib:dylibPath.lastPathComponent ?: @""
                       assetsSeq:self.lastAppliedAssetsSeq
                       assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                              ok:NO
                    cleanDispose:YES
                       poolClean:YES
                       dlcloseOk:YES
                  reloadedAssets:0U
                           error:msg];
        return NO;
    }

    // Strict teardown order (D-04):
    // 1. Dispose wakeBox + basis_ui_unregister_wake_all
    // 2. destroyAllViews
    // 3. basis_ui_dispose == 1
    // 4. isPoolClean && deinitPool == 0
    // 5. dlclose == 0
    BasisUIHost *oldHost = self.uiHost;
    BasisUIBackend *oldBackend = oldHost.backend;
    NSString *oldDylibPath = (oldBackend != nil && oldBackend.isDynamic) ? oldBackend.dylibPath : nil;
    int32_t oldInst = self.instanceId;
    BOOL cleanDispose = YES;
    BOOL poolClean = YES;
    BOOL dlcloseOk = YES;

    if (oldHost != nil) {
        oldHost.devReplayRecorder = nil;
        [oldHost prepareWakeDrainForInstance:oldInst];
        [oldHost destroyAllViews];
        if (oldInst > 0) {
            int32_t disposeRc = [oldHost disposeInstance:oldInst];
            cleanDispose = (disposeRc == 1);
        }
        BOOL isClean = [oldHost isPoolClean];
        size_t leaked = [oldHost deinitPool];
        poolClean = isClean && (leaked == 0U);
    }
    self.uiHost = nil;
    self.instanceId = 0;
    self.mounted = NO;
    if (oldBackend != nil && oldBackend.isDynamic) {
        dlcloseOk = [oldBackend closeDynamicLibrary];
    }
    oldHost = nil;
    oldBackend = nil;

    // Remove previous dylib strictly inside devPreviewDir after dlclose succeeds (N-02).
    if (dlcloseOk && oldDylibPath.length > 0U && self.devPreviewDir.length > 0U) {
        NSString *resolvedRoot = [self.devPreviewDir stringByResolvingSymlinksInPath];
        NSString *resolvedOld = [oldDylibPath stringByResolvingSymlinksInPath];
        NSString *resolvedNew = [dylibPath stringByResolvingSymlinksInPath];
        NSString *rootPrefix = [resolvedRoot hasSuffix:@"/"]
                                   ? resolvedRoot
                                   : [resolvedRoot stringByAppendingString:@"/"];
        if ([resolvedOld hasPrefix:rootPrefix] && ![resolvedOld isEqualToString:resolvedNew]) {
            [[NSFileManager defaultManager] removeItemAtPath:resolvedOld error:nil];
        }
    }

    int32_t nextHostGen = (self.lastHostGen >= 1 && self.lastHostGen < INT32_MAX)
                              ? (self.lastHostGen + 1)
                              : 1;
    self.lastHostGen = nextHostGen;

    CGSize size = self.view.bounds.size;
    if (size.width <= 0.0 || size.height <= 0.0) {
        size = (self.lastEnvSize.width > 0.0 && self.lastEnvSize.height > 0.0)
                   ? self.lastEnvSize
                   : CGSizeMake(390.0, 844.0);
    }
    double scale = (double)(self.view.window.screen.scale > 0.0 ? self.view.window.screen.scale : 2.0);
    BOOL dark = [self effectiveDarkMode];
    UIEdgeInsets sa = self.view.safeAreaInsets;
    double kb = sanitizeNonNegDoubleHost(self.currentKeyboardInset);
    double fs = [self effectiveFontScale];

    BasisUIHost *newHost = [[BasisUIHost alloc] initWithHostGen:nextHostGen
                                                    poolStartId:1
                                              rootContainerView:[self activeHostContainerView]
                                                        backend:newBackend];
    newHost.autoFlushInteractiveEvents = YES;
    if (self.currentDevAssetsDir.length > 0U) {
        newHost.devAssetsDir = self.currentDevAssetsDir;
    }

    int32_t newInst = (newBackend->fn_basis_ui_mount != NULL)
                          ? newBackend->fn_basis_ui_mount(
                                nextHostGen,
                                (double)size.width,
                                (double)size.height,
                                scale,
                                dark ? 1 : 0,
                                (double)sa.top,
                                (double)sa.left,
                                (double)sa.bottom,
                                (double)sa.right)
                          : 0;
    if (newInst <= 0) {
        [newHost deinitPool];
        (void)[newBackend closeDynamicLibrary];
        NSString *msg = @"New dylib basis_ui_mount returned <= 0";
        if (seq > self.lastAppliedSeq) {
            self.lastAppliedSeq = seq;
        }
        if (outError != NULL) {
            *outError = [NSError errorWithDomain:BasisUIBackendErrorDomain
                                            code:BasisUIBackendErrorOpenFailed
                                        userInfo:@{NSLocalizedDescriptionKey : msg}];
        }
        [self showBuildErrorBanner:msg];
        [self writeDevAckWithSeq:seq
                           dylib:dylibPath.lastPathComponent ?: @""
                       assetsSeq:self.lastAppliedAssetsSeq
                       assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                              ok:NO
                    cleanDispose:cleanDispose
                       poolClean:poolClean
                       dlcloseOk:dlcloseOk
                  reloadedAssets:0U
                           error:msg];
        return NO;
    }

    newHost.activeInstance = newInst;
    self.uiHost = newHost;
    self.instanceId = newInst;
    self.mounted = YES;
    self.lastEnvSize = size;
    self.lastEnvSafeArea = sa;
    self.lastEnvDarkMode = dark;
    self.lastEnvKeyboardInset = kb;
    self.lastEnvFontScale = fs;

    if (kb > 0.0 || fabs(fs - 1.0) > 0.001) {
        (void)[newHost enqueueEnvironmentDarkMode:dark
                                             size:size
                                            scale:scale
                                         safeArea:sa
                                    keyboardInset:kb
                                        fontScale:fs
                                         instance:newInst];
    }
    int32_t tickOk = [newHost tickInstance:newInst];
    BasisUIDevReplay *recorder = [self ensureDevReplayRecorder];
    if (tickOk == 1 && recorder.recordedCount > 0U) {
        (void)[recorder replayIntoHost:newHost instance:newInst];
    } else {
        [recorder resetLastReplayStats];
    }
    newHost.devReplayRecorder = recorder;
    BOOL overallOk = (tickOk == 1) && cleanDispose && poolClean && dlcloseOk;
    if (seq > self.lastAppliedSeq) {
        self.lastAppliedSeq = seq;
    }
    if (overallOk) {
        self.reloadRounds += 1;
        [self hideBuildErrorBanner];
    }
    [self.devHUDView refreshOverlaysAndReadout];
    NSString *errMsg = overallOk ? @""
                                 : [NSString stringWithFormat:
                                                 @"Hot swap degraded: tick=%d clean_dispose=%d pool_clean=%d dlclose_ok=%d",
                                                 tickOk,
                                                 cleanDispose ? 1 : 0,
                                                 poolClean ? 1 : 0,
                                                 dlcloseOk ? 1 : 0];
    if (!overallOk) {
        [self showBuildErrorBanner:errMsg];
    }
    [self writeDevAckWithSeq:seq
                       dylib:dylibPath.lastPathComponent ?: @""
                   assetsSeq:self.lastAppliedAssetsSeq
                   assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                          ok:overallOk
                cleanDispose:cleanDispose
                   poolClean:poolClean
                   dlcloseOk:dlcloseOk
              reloadedAssets:0U
                       error:errMsg];
    printf("BASIS_UI_IOS_DEV_RELOAD seq=%" PRId64 " pid=%d ok=%d clean_dispose=%d "
           "pool_clean=%d dlclose_ok=%d views=%lu replayed=%lu skipped=%lu fallback=%lu dylib=%s\n",
           seq,
           (int)getpid(),
           overallOk ? 1 : 0,
           cleanDispose ? 1 : 0,
           poolClean ? 1 : 0,
           dlcloseOk ? 1 : 0,
           (unsigned long)[newHost activeViewCount],
           (unsigned long)recorder.lastReplayedCount,
           (unsigned long)recorder.lastSkippedCount,
           (unsigned long)recorder.lastFallbackMatchCount,
           (dylibPath.lastPathComponent ?: @"").UTF8String ?: "");
    fflush(stdout);
    return overallOk;
}

- (void)writeDevCmdResponseWithSeq:(int64_t)cmdSeq
                            action:(NSString *)action
                                ok:(BOOL)ok
                             error:(NSString *)errorMessage {
    if (self.devPreviewDir.length == 0U) {
        return;
    }
    [self ensureDevPreviewDirExists];
    BasisUIDevReplay *rec = self.devReplayRecorder;
    NSMutableString *json = [NSMutableString stringWithCapacity:512];
    [json appendFormat:@"{\"pid\":%d,\"cmd_seq\":%" PRId64 ",\"action\":",
                       (int)getpid(),
                       cmdSeq];
    appendJSONString(json, action ?: @"");
    [json appendFormat:@",\"ok\":%s,\"views\":%lu,\"accepted_frames\":%" PRId32
                       @",\"host_gen\":%" PRId32 ",\"instance\":%" PRId32
                       @",\"reload_rounds\":%" PRId32
                       @",\"recorded_events\":%lu,\"dropped_events\":%lu"
                       @",\"replayed_events\":%lu,\"skipped_events\":%lu"
                       @",\"fallback_matches\":%lu,\"error\":",
                       ok ? "true" : "false",
                       (unsigned long)(self.uiHost != nil ? [self.uiHost activeViewCount] : 0U),
                       self.uiHost != nil ? self.uiHost.acceptedFrames : 0,
                       self.uiHost != nil ? self.uiHost.hostGen : 0,
                       self.instanceId,
                       self.reloadRounds,
                       (unsigned long)(rec != nil ? rec.recordedCount : 0U),
                       (unsigned long)(rec != nil ? rec.droppedCount : 0U),
                       (unsigned long)(rec != nil ? rec.lastReplayedCount : 0U),
                       (unsigned long)(rec != nil ? rec.lastSkippedCount : 0U),
                       (unsigned long)(rec != nil ? rec.lastFallbackMatchCount : 0U)];
    appendJSONString(json, errorMessage ?: @"");
    [json appendString:@",\"hud\":"];
    if (self.devHUDView != nil) {
        [self.devHUDView appendStateJSON:json];
    } else {
        [json appendString:@"{\"mounted\":false}"];
    }
    [json appendString:@",\"ui_nodes\":"];
    if (self.uiHost != nil) {
        [self.uiHost appendDevViewSummaryJSON:json maxNodes:256U];
    } else {
        [json appendString:@"[]"];
    }
    [json appendString:@"}\n"];

    NSString *respPath = [self.devPreviewDir stringByAppendingPathComponent:@"cmd_resp.json"];
    NSString *tmpPath = [self.devPreviewDir
        stringByAppendingPathComponent:[NSString stringWithFormat:@".cmd_resp.tmp.%d", (int)getpid()]];
    NSError *writeErr = nil;
    if ([json writeToFile:tmpPath atomically:NO encoding:NSUTF8StringEncoding error:&writeErr]) {
        const char *src = tmpPath.fileSystemRepresentation;
        const char *dst = respPath.fileSystemRepresentation;
        if (src != NULL && dst != NULL) {
            (void)rename(src, dst);
        }
    }
}

- (nullable BasisUINodeView *)resolveDevTargetViewFromKV:(NSDictionary<NSString *, NSString *> *)kv {
    if (self.uiHost == nil) {
        return nil;
    }
    NSString *label = kv[@"label"];
    if (label.length > 0U) {
        BasisUINodeView *found = [self.uiHost viewWithAccessibilityLabel:label];
        if (found != nil) {
            return found;
        }
    }
    int64_t vid = 0;
    if (basisUIParseStrictInt64(kv[@"view_id"], &vid) && vid > 0 && vid <= INT32_MAX) {
        return [self.uiHost viewForId:(int32_t)vid];
    }
    return nil;
}

- (BOOL)remountSameBackendKeepingReplay:(BOOL)keepReplay {
    if (!self.devModeEnabled) {
        return NO;
    }
    BasisUIDevReplay *recorder = [self ensureDevReplayRecorder];
    if (!keepReplay) {
        [recorder clear];
    }

    BasisUIHost *oldHost = self.uiHost;
    BasisUIBackend *sameBackend = oldHost.backend ?: [BasisUIBackend staticBackend];
    int32_t oldInst = self.instanceId;
    BOOL cleanDispose = YES;
    BOOL poolClean = YES;

    if (oldHost != nil) {
        oldHost.devReplayRecorder = nil;
        [oldHost prepareWakeDrainForInstance:oldInst];
        [oldHost destroyAllViews];
        if (oldInst > 0) {
            int32_t disposeRc = [oldHost disposeInstance:oldInst];
            cleanDispose = (disposeRc == 1);
        }
        BOOL isClean = [oldHost isPoolClean];
        size_t leaked = [oldHost deinitPool];
        poolClean = isClean && (leaked == 0U);
    }
    self.uiHost = nil;
    self.instanceId = 0;
    self.mounted = NO;
    oldHost = nil;

    int32_t nextHostGen = (self.lastHostGen >= 1 && self.lastHostGen < INT32_MAX)
                              ? (self.lastHostGen + 1)
                              : 1;
    self.lastHostGen = nextHostGen;

    CGSize size = self.view.bounds.size;
    if (size.width <= 0.0 || size.height <= 0.0) {
        size = (self.lastEnvSize.width > 0.0 && self.lastEnvSize.height > 0.0)
                   ? self.lastEnvSize
                   : CGSizeMake(390.0, 844.0);
    }
    double scale = (double)(self.view.window.screen.scale > 0.0 ? self.view.window.screen.scale : 2.0);
    BOOL dark = [self effectiveDarkMode];
    UIEdgeInsets sa = self.view.safeAreaInsets;
    double kb = sanitizeNonNegDoubleHost(self.currentKeyboardInset);
    double fs = [self effectiveFontScale];

    BasisUIHost *newHost = [[BasisUIHost alloc] initWithHostGen:nextHostGen
                                                    poolStartId:1
                                              rootContainerView:[self activeHostContainerView]
                                                        backend:sameBackend];
    newHost.autoFlushInteractiveEvents = YES;
    if (self.currentDevAssetsDir.length > 0U) {
        newHost.devAssetsDir = self.currentDevAssetsDir;
    }
    int32_t newInst = (sameBackend->fn_basis_ui_mount != NULL)
                          ? sameBackend->fn_basis_ui_mount(
                                nextHostGen,
                                (double)size.width,
                                (double)size.height,
                                scale,
                                dark ? 1 : 0,
                                (double)sa.top,
                                (double)sa.left,
                                (double)sa.bottom,
                                (double)sa.right)
                          : 0;
    if (newInst <= 0) {
        [newHost deinitPool];
        NSString *msg = keepReplay ? @"Reload basis_ui_mount returned <= 0"
                                   : @"Reset basis_ui_mount returned <= 0";
        [self showBuildErrorBanner:msg];
        [self writeDevAckWithSeq:self.lastAppliedSeq
                           dylib:sameBackend.dylibPath.lastPathComponent ?: @""
                       assetsSeq:self.lastAppliedAssetsSeq
                       assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                              ok:NO
                    cleanDispose:cleanDispose
                       poolClean:poolClean
                       dlcloseOk:YES
                  reloadedAssets:0U
                           error:msg];
        return NO;
    }
    newHost.activeInstance = newInst;
    self.uiHost = newHost;
    self.instanceId = newInst;
    self.mounted = YES;
    self.lastEnvSize = size;
    self.lastEnvSafeArea = sa;
    self.lastEnvDarkMode = dark;
    self.lastEnvKeyboardInset = kb;
    self.lastEnvFontScale = fs;
    if (kb > 0.0 || fabs(fs - 1.0) > 0.001) {
        (void)[newHost enqueueEnvironmentDarkMode:dark
                                             size:size
                                            scale:scale
                                         safeArea:sa
                                    keyboardInset:kb
                                        fontScale:fs
                                         instance:newInst];
    }
    int32_t tickOk = [newHost tickInstance:newInst];
    if (keepReplay && tickOk == 1 && recorder.recordedCount > 0U) {
        (void)[recorder replayIntoHost:newHost instance:newInst];
    } else {
        [recorder resetLastReplayStats];
    }
    newHost.devReplayRecorder = recorder;
    [self.devHUDView refreshOverlaysAndReadout];
    BOOL overallOk = (tickOk == 1) && cleanDispose && poolClean;
    NSString *errMsg = overallOk ? @""
                                 : (keepReplay ? @"Reload state degraded"
                                               : @"Reset state degraded");
    [self writeDevAckWithSeq:self.lastAppliedSeq
                       dylib:sameBackend.dylibPath.lastPathComponent ?: @""
                   assetsSeq:self.lastAppliedAssetsSeq
                   assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                          ok:overallOk
                cleanDispose:cleanDispose
                   poolClean:poolClean
                   dlcloseOk:YES
              reloadedAssets:0U
                       error:errMsg];
    if (keepReplay) {
        printf("BASIS_UI_IOS_DEV_RELOAD seq=%" PRId64 " pid=%d ok=%d clean_dispose=%d "
               "pool_clean=%d dlclose_ok=1 views=%lu replayed=%lu skipped=%lu fallback=%lu "
               "same_backend=1 dylib=%s\n",
               self.lastAppliedSeq,
               (int)getpid(),
               overallOk ? 1 : 0,
               cleanDispose ? 1 : 0,
               poolClean ? 1 : 0,
               (unsigned long)[newHost activeViewCount],
               (unsigned long)recorder.lastReplayedCount,
               (unsigned long)recorder.lastSkippedCount,
               (unsigned long)recorder.lastFallbackMatchCount,
               (sameBackend.dylibPath.lastPathComponent ?: @"").UTF8String ?: "");
    } else {
        printf("BASIS_UI_IOS_DEV_RESET pid=%d ok=%d clean_dispose=%d pool_clean=%d views=%lu\n",
               (int)getpid(),
               overallOk ? 1 : 0,
               cleanDispose ? 1 : 0,
               poolClean ? 1 : 0,
               (unsigned long)[newHost activeViewCount]);
    }
    fflush(stdout);
    return overallOk;
}

- (BOOL)resetDevStateAndRemount {
    return [self remountSameBackendKeepingReplay:NO];
}

- (BOOL)processDevCommandAtPath:(NSString *)cmdPath {
    if (!self.devModeEnabled || cmdPath.length == 0U) {
        return NO;
    }
    NSString *contents = [NSString stringWithContentsOfFile:cmdPath
                                                   encoding:NSUTF8StringEncoding
                                                      error:nil];
    if (contents == nil) {
        return NO;
    }
    NSDictionary<NSString *, NSString *> *kv = basisUIParseManifestString(contents);
    int64_t cmdSeq = 0;
    if (!basisUIParseStrictInt64(kv[@"cmd_seq"], &cmdSeq) || cmdSeq <= self.lastAppliedCmdSeq) {
        return NO;
    }
    self.lastAppliedCmdSeq = cmdSeq;

    NSString *action = [[kv[@"action"] ?: @""
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
    BOOL ok = NO;
    NSString *errMsg = @"";

    if ([action isEqualToString:@"snapshot"]) {
        ok = (self.uiHost != nil && self.mounted);
        if (!ok) {
            errMsg = @"Host not mounted";
        }
    } else if ([action isEqualToString:@"reset_state"]) {
        ok = [self resetDevStateAndRemount];
        if (!ok) {
            errMsg = @"reset_state failed";
        }
    } else if (self.uiHost == nil || !self.mounted || self.instanceId <= 0) {
        errMsg = @"Host not mounted";
    } else if ([action isEqualToString:@"press"]) {
        BasisUINodeView *target = [self resolveDevTargetViewFromKV:kv];
        if (target == nil) {
            errMsg = [NSString stringWithFormat:@"Target not found for press (label=%@ view_id=%@)",
                                                kv[@"label"] ?: @"",
                                                kv[@"view_id"] ?: @""];
        } else if ([target isKindOfClass:[BasisUIButtonView class]]) {
            ok = [(BasisUIButtonView *)target triggerPress];
        } else if ([target isKindOfClass:[BasisUIPressableView class]]) {
            ok = [(BasisUIPressableView *)target triggerPress];
        } else {
            ok = [self.uiHost dispatchPressForViewId:target.viewId];
        }
    } else if ([action isEqualToString:@"text_input"]) {
        BasisUINodeView *target = [self resolveDevTargetViewFromKV:kv];
        if (![target isKindOfClass:[BasisUITextInputNodeView class]]) {
            errMsg = [NSString stringWithFormat:@"TextInput target not found (label=%@ view_id=%@)",
                                                kv[@"label"] ?: @"",
                                                kv[@"view_id"] ?: @""];
        } else {
            BasisUITextInputNodeView *inputNode = (BasisUITextInputNodeView *)target;
            NSString *txt = @"";
            NSString *txtB64 = [kv[@"text_b64"] ?: @""
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (txtB64.length > 0U) {
                NSData *decoded =
                    [[NSData alloc] initWithBase64EncodedString:txtB64
                                                        options:NSDataBase64DecodingIgnoreUnknownCharacters];
                if (decoded != nil) {
                    txt = [[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding] ?: @"";
                }
            } else if (kv[@"text"] != nil) {
                txt = basisUIUnescapeManifestValue(kv[@"text"]);
            }
            int64_t selS = (int64_t)txt.length;
            int64_t selE = selS;
            (void)basisUIParseStrictInt64(kv[@"sel_start"], &selS);
            (void)basisUIParseStrictInt64(kv[@"sel_end"], &selE);
            if (selS < 0) {
                selS = 0;
            }
            if (selS > (int64_t)txt.length) {
                selS = (int64_t)txt.length;
            }
            if (selE < selS) {
                selE = selS;
            }
            if (selE > (int64_t)txt.length) {
                selE = (int64_t)txt.length;
            }
            int64_t focusedNum = 1;
            (void)basisUIParseStrictInt64(kv[@"focused"], &focusedNum);
            BOOL focused = (focusedNum != 0);
            int32_t nextVersion = (inputNode.localVersion < INT32_MAX)
                                      ? (inputNode.localVersion + 1)
                                      : INT32_MAX;
            int32_t enqOk = [self.uiHost enqueueTextInputSnapshotForViewId:inputNode.viewId
                                                                   version:nextVersion
                                                                      text:txt
                                                                  selStart:(int32_t)selS
                                                                    selEnd:(int32_t)selE
                                                               markedStart:-1
                                                                 markedEnd:-1
                                                                   focused:focused
                                                                  instance:self.instanceId];
            if (enqOk == 1) {
                [inputNode applyReplayTextSnapshotWithVersion:nextVersion
                                                         text:txt
                                                     selStart:(int32_t)selS
                                                       selEnd:(int32_t)selE
                                                  markedStart:-1
                                                    markedEnd:-1
                                                      focused:focused];
                ok = ([self.uiHost tickInstance:self.instanceId] == 1);
            } else {
                errMsg = @"enqueueTextInputSnapshot failed";
            }
        }
    } else if ([action isEqualToString:@"text_focus"]) {
        BasisUINodeView *target = [self resolveDevTargetViewFromKV:kv];
        if (![target isKindOfClass:[BasisUITextInputNodeView class]]) {
            errMsg = @"TextInput target not found for text_focus";
        } else {
            int64_t focusedNum = 0;
            (void)basisUIParseStrictInt64(kv[@"focused"], &focusedNum);
            ok = [self.uiHost dispatchTextInputFocusForViewId:target.viewId
                                                      focused:(focusedNum != 0)];
            if (ok) {
                (void)[self.uiHost tickInstance:self.instanceId];
            }
        }
    } else if ([action isEqualToString:@"text_submit"]) {
        BasisUINodeView *target = [self resolveDevTargetViewFromKV:kv];
        if (![target isKindOfClass:[BasisUITextInputNodeView class]]) {
            errMsg = @"TextInput target not found for text_submit";
        } else {
            ok = [self.uiHost dispatchTextInputSubmitForViewId:target.viewId];
        }
    } else if ([action isEqualToString:@"scroll"]) {
        BasisUINodeView *target = [self resolveDevTargetViewFromKV:kv];
        if (![target isKindOfClass:[BasisUIScrollView class]]) {
            errMsg = [NSString stringWithFormat:@"ScrollView target not found (label=%@ view_id=%@)",
                                                kv[@"label"] ?: @"",
                                                kv[@"view_id"] ?: @""];
        } else {
            double ox = (kv[@"offset_x"] != nil) ? kv[@"offset_x"].doubleValue : 0.0;
            double oy = (kv[@"offset_y"] != nil) ? kv[@"offset_y"].doubleValue : 0.0;
            int64_t draggingNum = 0;
            int64_t decelNum = 0;
            (void)basisUIParseStrictInt64(kv[@"dragging"], &draggingNum);
            (void)basisUIParseStrictInt64(kv[@"decelerating"], &decelNum);
            [(BasisUIScrollView *)target setScrollOffset:CGPointMake((CGFloat)ox, (CGFloat)oy)
                                                dragging:(draggingNum != 0)
                                            decelerating:(decelNum != 0)];
            ok = YES;
        }
    } else if ([action isEqualToString:@"nav_tx"]) {
        BasisUINodeView *target = [self resolveDevTargetViewFromKV:kv];
        if (target == nil) {
            errMsg = @"NavOverlay target not found for nav_tx";
        } else {
            NSString *phaseStr = [[kv[@"phase"] ?: @""
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
            basis_ui_nav_tx_phase_t phase = BASIS_UI_NAV_TX_COMMIT;
            BOOL validPhase = YES;
            if ([phaseStr isEqualToString:@"start"]) {
                phase = BASIS_UI_NAV_TX_START;
            } else if ([phaseStr isEqualToString:@"progress"]) {
                phase = BASIS_UI_NAV_TX_PROGRESS;
            } else if ([phaseStr isEqualToString:@"cancel"]) {
                phase = BASIS_UI_NAV_TX_CANCEL;
            } else if ([phaseStr isEqualToString:@"commit"]) {
                phase = BASIS_UI_NAV_TX_COMMIT;
            } else {
                validPhase = NO;
            }
            if (!validPhase) {
                errMsg = [NSString stringWithFormat:@"Invalid nav_tx phase: %@", phaseStr];
            } else {
                int64_t txId64 = 0;
                (void)basisUIParseStrictInt64(kv[@"tx_id"], &txId64);
                int32_t txId = (txId64 > 0 && txId64 <= INT32_MAX)
                                   ? (int32_t)txId64
                                   : [self.uiHost nextNavTransactionIdForViewId:target.viewId];
                double progress = (kv[@"progress"] != nil) ? kv[@"progress"].doubleValue : 0.0;
                ok = [self.uiHost dispatchNavTransactionForViewId:target.viewId
                                                            phase:phase
                                                    transactionId:txId
                                                         progress:progress];
            }
        }
    } else if ([action isEqualToString:@"hud_state"]) {
        BasisUIDevHUDView *hud = [self ensureDevHUDView];
        [hud refreshOverlaysAndReadout];
        ok = (self.uiHost != nil && self.mounted);
        if (!ok) {
            errMsg = @"Host not mounted";
        }
    } else if ([action isEqualToString:@"hud_mode"]) {
        BasisUIDevHUDView *hud = [self ensureDevHUDView];
        BasisUIDevHUDMode mode = BasisUIDevHUDModeCollapsed;
        if (BasisUIDevParseHUDMode(kv[@"mode"], &mode)) {
            hud.mode = mode;
            ok = YES;
        } else {
            errMsg = [NSString stringWithFormat:@"Invalid hud_mode: %@", kv[@"mode"] ?: @""];
        }
    } else if ([action isEqualToString:@"hud_wireframes"]) {
        BasisUIDevHUDView *hud = [self ensureDevHUDView];
        int64_t en = 0;
        if (basisUIParseStrictInt64(kv[@"enabled"], &en)) {
            hud.wireframesEnabled = (en != 0);
            ok = YES;
        } else {
            errMsg = @"Invalid enabled flag for hud_wireframes";
        }
    } else if ([action isEqualToString:@"hud_inspect"]) {
        BasisUIDevHUDView *hud = [self ensureDevHUDView];
        BasisUIDevHUDNodeInspection *info = nil;
        if (kv[@"x"] != nil && kv[@"y"] != nil) {
            CGPoint pt = CGPointMake((CGFloat)kv[@"x"].doubleValue, (CGFloat)kv[@"y"].doubleValue);
            info = [hud inspectAtPointInContainer:pt];
        } else if (kv[@"label"].length > 0U) {
            info = [hud inspectNodeWithLabel:kv[@"label"]];
        } else {
            int64_t vid = 0;
            if (basisUIParseStrictInt64(kv[@"view_id"], &vid) && vid > 0 && vid <= INT32_MAX) {
                info = [hud inspectNodeWithViewId:(int32_t)vid];
            }
        }
        if (info != nil) {
            ok = YES;
        } else {
            errMsg = @"Target node not found for hud_inspect";
        }
    } else if ([action isEqualToString:@"hud_audit"]) {
        BasisUIDevHUDView *hud = [self ensureDevHUDView];
        hud.auditEnabled = YES;
        (void)[hud runTouchTargetAudit];
        ok = YES;
    } else if ([action isEqualToString:@"hud_dark"]) {
        (void)[self ensureDevHUDView];
        BasisUIDevDarkModeOverride ov = BasisUIDevDarkModeOverrideAuto;
        if (BasisUIDevParseDarkModeOverride(kv[@"mode"], &ov)) {
            self.devDarkModeOverride = ov;
            ok = YES;
        } else {
            errMsg = [NSString stringWithFormat:@"Invalid hud_dark mode: %@", kv[@"mode"] ?: @""];
        }
    } else if ([action isEqualToString:@"hud_font_scale"]) {
        (void)[self ensureDevHUDView];
        NSString *rawScale = [[kv[@"scale"] ?: @""
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
        if ([rawScale isEqualToString:@"system"] || [rawScale isEqualToString:@"sys"] ||
            [rawScale isEqualToString:@"0"] || [rawScale isEqualToString:@"auto"]) {
            self.devFontScaleOverride = 0.0;
            ok = YES;
        } else {
            double sc = rawScale.doubleValue;
            if (isfinite(sc) && sc > 0.0 && sc <= BASIS_UI_MAX_FONT_SCALE) {
                self.devFontScaleOverride = sc;
                ok = YES;
            } else {
                errMsg = [NSString stringWithFormat:@"Invalid hud_font_scale: %@", rawScale];
            }
        }
    } else if ([action isEqualToString:@"hud_reload"]) {
        (void)[self ensureDevHUDView];
        [self devHUDDidRequestReload:self.devHUDView];
        ok = (self.uiHost != nil && self.mounted);
    } else if ([action isEqualToString:@"hud_reset"]) {
        ok = [self resetDevStateAndRemount];
        if (!ok) {
            errMsg = @"hud_reset failed";
        }
    } else {
        errMsg = [NSString stringWithFormat:@"Unknown dev command action: %@", action];
    }

    if (self.devModeEnabled && ![action isEqualToString:@"reset_state"] &&
        ![action isEqualToString:@"hud_reset"] &&
        !([action isEqualToString:@"hud_reload"] && self.uiHost != nil)) {
        [self writeDevAckWithSeq:self.lastAppliedSeq
                           dylib:self.uiHost.backend.dylibPath.lastPathComponent ?: @""
                       assetsSeq:self.lastAppliedAssetsSeq
                       assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                              ok:ok
                    cleanDispose:YES
                       poolClean:YES
                       dlcloseOk:YES
                  reloadedAssets:0U
                           error:errMsg];
    }
    [self writeDevCmdResponseWithSeq:cmdSeq action:action ok:ok error:errMsg];
    return ok;
}

- (BOOL)processDevManifestAtPath:(NSString *)manifestPath {
    if (!self.devModeEnabled || manifestPath.length == 0U) {
        return NO;
    }
    NSError *readErr = nil;
    NSString *contents = [NSString stringWithContentsOfFile:manifestPath
                                                   encoding:NSUTF8StringEncoding
                                                      error:&readErr];
    if (contents == nil) {
        return NO;
    }
    NSDictionary<NSString *, NSString *> *kv = basisUIParseManifestString(contents);
    int64_t seq = self.lastAppliedSeq;
    (void)basisUIParseStrictInt64(kv[@"seq"], &seq);
    int64_t assetsSeq = self.lastAppliedAssetsSeq;
    (void)basisUIParseStrictInt64(kv[@"assets_seq"], &assetsSeq);

    NSString *dylibRel = [kv[@"dylib"] ?: @""
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSString *assetsRel = [kv[@"assets_dir"] ?: @""
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

    NSString *buildError = @"";
    NSString *errB64 = [kv[@"build_error_b64"] ?: @""
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (errB64.length > 0U) {
        NSData *decoded =
            [[NSData alloc] initWithBase64EncodedString:errB64
                                                options:NSDataBase64DecodingIgnoreUnknownCharacters];
        if (decoded != nil) {
            buildError = [[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding] ?: @"";
        }
    } else if (kv[@"build_error"].length > 0U) {
        buildError = basisUIUnescapeManifestValue(kv[@"build_error"]);
    }

    NSString *baseDir = [manifestPath stringByDeletingLastPathComponent];
    BOOL seqAdvanced = (seq > self.lastAppliedSeq);
    BOOL assetsAdvanced = (assetsSeq > self.lastAppliedAssetsSeq);

    if (seqAdvanced && buildError.length > 0U) {
        self.lastAppliedSeq = seq;
        [self showBuildErrorBanner:buildError];
        [self writeDevAckWithSeq:seq
                           dylib:dylibRel
                       assetsSeq:self.lastAppliedAssetsSeq
                       assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                              ok:NO
                    cleanDispose:YES
                       poolClean:YES
                       dlcloseOk:YES
                  reloadedAssets:0U
                           error:buildError];
        return NO;
    }

    BOOL willSwapDylib = (seqAdvanced && dylibRel.length > 0U);
    NSUInteger reloadedAssets = 0U;
    if (assetsAdvanced) {
        NSString *resolvedAssetsDir = nil;
        if (assetsRel.length > 0U) {
            resolvedAssetsDir = basisUIResolveSafeFileInDir(baseDir, assetsRel);
            BOOL isDir = NO;
            if (resolvedAssetsDir == nil ||
                ![[NSFileManager defaultManager] fileExistsAtPath:resolvedAssetsDir
                                                      isDirectory:&isDir] ||
                !isDir) {
                NSString *msg =
                    [NSString stringWithFormat:@"Invalid or missing assets_dir: %@", assetsRel];
                self.lastAppliedAssetsSeq = assetsSeq;
                [self showBuildErrorBanner:msg];
                [self writeDevAckWithSeq:seq
                                   dylib:dylibRel
                               assetsSeq:assetsSeq
                               assetsDir:assetsRel
                                      ok:NO
                            cleanDispose:YES
                               poolClean:YES
                               dlcloseOk:YES
                          reloadedAssets:0U
                                   error:msg];
                return NO;
            }
        }
        self.currentDevAssetsDir = resolvedAssetsDir;
        self.lastAppliedAssetsSeq = assetsSeq;
        if (!willSwapDylib && self.uiHost != nil) {
            self.uiHost.devAssetsDir = resolvedAssetsDir;
            reloadedAssets = [self.uiHost reloadActiveAssets];
            [self writeDevAckWithSeq:self.lastAppliedSeq
                               dylib:self.uiHost.backend.dylibPath.lastPathComponent ?: @""
                           assetsSeq:assetsSeq
                           assetsDir:assetsRel
                                  ok:YES
                        cleanDispose:YES
                           poolClean:YES
                           dlcloseOk:YES
                      reloadedAssets:reloadedAssets
                               error:@""];
            printf("BASIS_UI_IOS_DEV_ASSETS seq=%" PRId64 " pid=%d reloaded=%lu dir=%s\n",
                   assetsSeq,
                   (int)getpid(),
                   (unsigned long)reloadedAssets,
                   assetsRel.UTF8String ?: "");
            fflush(stdout);
        }
    }

    if (willSwapDylib) {
        NSString *resolvedDylib = basisUIResolveSafeFileInDir(baseDir, dylibRel);
        if (resolvedDylib == nil) {
            NSString *msg = [NSString stringWithFormat:@"Invalid dylib relative path: %@", dylibRel];
            self.lastAppliedSeq = seq;
            [self showBuildErrorBanner:msg];
            [self writeDevAckWithSeq:seq
                               dylib:dylibRel
                           assetsSeq:self.lastAppliedAssetsSeq
                           assetsDir:self.currentDevAssetsDir.lastPathComponent ?: @""
                                  ok:NO
                        cleanDispose:YES
                           poolClean:YES
                           dlcloseOk:YES
                      reloadedAssets:0U
                               error:msg];
            return NO;
        }
        NSError *swapErr = nil;
        return [self hotSwapToDylibAtPath:resolvedDylib seq:seq error:&swapErr];
    }

    return YES;
}
#endif

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.mounted) {
        [self mountIfNeeded];
    } else {
        [self syncEnvironmentNow];
    }
#if TARGET_OS_SIMULATOR
    [self layoutErrorBannerIfNeeded];
#endif
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    if (self.mounted) {
        [self syncEnvironmentNow];
    }
}

- (void)syncEnvironmentNow {
    if (!self.mounted || self.uiHost == nil || self.instanceId <= 0) {
        return;
    }
    if (gBasisUiActiveCallDepth > 0) {
        [self scheduleSyncEnvironment];
        return;
    }
    CGSize size = self.view.bounds.size;
    if (size.width <= 0.0 || size.height <= 0.0) {
        return;
    }
    UIEdgeInsets sa = self.view.safeAreaInsets;
#if TARGET_OS_SIMULATOR
    BOOL dark = self.devModeEnabled
                    ? [self effectiveDarkMode]
                    : (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    double kb = sanitizeNonNegDoubleHost(self.currentKeyboardInset);
    double fs = self.devModeEnabled
                    ? [self effectiveFontScale]
                    : basisUIDynamicTypeFontScale();
#else
    BOOL dark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    double kb = sanitizeNonNegDoubleHost(self.currentKeyboardInset);
    double fs = basisUIDynamicTypeFontScale();
#endif
    if (CGSizeEqualToSize(size, self.lastEnvSize) &&
        UIEdgeInsetsEqualToEdgeInsets(sa, self.lastEnvSafeArea) &&
        dark == self.lastEnvDarkMode &&
        fabs(kb - self.lastEnvKeyboardInset) < 0.001 &&
        fabs(fs - self.lastEnvFontScale) < 0.001) {
        return;
    }
    self.lastEnvSize = size;
    self.lastEnvSafeArea = sa;
    self.lastEnvDarkMode = dark;
    self.lastEnvKeyboardInset = kb;
    self.lastEnvFontScale = fs;
    double scale = (double)(self.view.window.screen.scale > 0.0 ? self.view.window.screen.scale : 2.0);
    if ([self.uiHost enqueueEnvironmentDarkMode:dark
                                           size:size
                                          scale:scale
                                       safeArea:sa
                                  keyboardInset:kb
                                      fontScale:fs
                                       instance:self.instanceId] == 1) {
        (void)[self.uiHost tickInstance:self.instanceId];
#if TARGET_OS_SIMULATOR
        [self.devHUDView refreshOverlaysAndReadout];
#endif
    }
}

- (BOOL)closeHost {
#if TARGET_OS_SIMULATOR
    [self stopDevMailboxTimer];
#endif
    if (!self.mounted || self.uiHost == nil || self.instanceId <= 0) {
        return YES;
    }
    BasisUIBackend *oldBackend = self.uiHost.backend;
#if TARGET_OS_SIMULATOR
    self.uiHost.devReplayRecorder = nil;
#endif
    [self.uiHost prepareWakeDrainForInstance:self.instanceId];
    [self.uiHost destroyAllViews];
    int32_t ok = [self.uiHost disposeInstance:self.instanceId];
    BOOL poolClean = [self.uiHost isPoolClean];
    size_t leaked = [self.uiHost deinitPool];
    self.uiHost = nil;
    self.instanceId = 0;
    self.mounted = NO;
    BOOL dlcloseOk = (oldBackend != nil && oldBackend.isDynamic)
                         ? [oldBackend closeDynamicLibrary]
                         : YES;
    return ok == 1 && poolClean && leaked == 0U && dlcloseOk;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    (void)[self closeHost];
}

@end
