#if BASIS_EDITOR_REPLAY
#import "TestWindow.h"
#import "passkey_journey.h"

// Only presentation and transport are replaced. Preserve the actual SDK
// request, anchor, delegate dispatch, cancellation and service boundary.
@interface TestPicker : ASAuthorizationController
@property(nonatomic) int calls, cancels;
@end
@implementation TestPicker
- (void)performRequests { _calls++; }
- (void)cancel { _cancels++; }
@end

@interface LoginHost : CounterController
@property(nonatomic) NSMutableArray<TestPicker *> *pickers;
@end
@implementation LoginHost
- (UIEdgeInsets)editorSafeArea { return UIEdgeInsetsZero; }
- (CGFloat)editorKeyboardOverlap { return 0; }
- (ASAuthorizationController *)passkeyController:(ASAuthorizationRequest *)request {
    TestPicker *picker = [[TestPicker alloc] initWithAuthorizationRequests:@[request]];
    [_pickers addObject:picker];
    return picker;
}
@end

// The two SDK response classes have no public initializers.
@interface TestAssertion : NSObject <ASAuthorizationPublicKeyCredentialAssertion>
@property(nonatomic, copy) NSData *credentialID, *rawClientDataJSON, *rawAuthenticatorData, *signature, *userID;
@end
@implementation TestAssertion
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithCoder:(NSCoder *)coder { return nil; }
- (void)encodeWithCoder:(NSCoder *)coder { [self doesNotRecognizeSelector:_cmd]; }
- (id)copyWithZone:(NSZone *)zone { return self; }
@end
@interface TestAuthorization : NSObject
@property(nonatomic) TestAssertion *credential;
@end
@implementation TestAuthorization
@end

typedef void (^ChallengeReply)(NSString *, NSData *);
typedef void (^Verdict)(NSNumber *);

@interface PasskeyTests : XCTestCase <BasisPasskeyService>
@property(nonatomic) int fetches, cancels;
@property(nonatomic) BOOL synchronous, configured;
@property(nonatomic) NSUUID *attempt;
@property(nonatomic) TestAssertion *assertion;
@property(nonatomic, copy) ChallengeReply challenge;
@property(nonatomic) NSMutableArray<Verdict> *verdicts;
@property(nonatomic, weak) id lastDelegate;
@end

@implementation PasskeyTests
- (NSData *)sample {
    uint8_t bytes[32] = {8};
    bytes[1] = _fetches;
    return [NSData dataWithBytes:bytes length:sizeof bytes];
}

- (BOOL)availableForDomain:(NSString *)domain application:(NSString *)bundleID {
    XCTAssertTrue([domain isEqual:@"login.invalid"]);
    XCTAssertTrue([bundleID isEqual:NSBundle.mainBundle.bundleIdentifier]);
    return _configured;
}

- (void)begin:(NSUUID *)request reply:(ChallengeReply)reply {
    XCTAssertNotNil(request);
    XCTAssertFalse([_attempt isEqual:request]);
    _attempt = request;
    _fetches++;
    _challenge = [reply copy];
    if (_synchronous) reply(@"login.invalid", self.sample);
}

- (void)verify:(NSUUID *)request assertion:(id<ASAuthorizationPublicKeyCredentialAssertion>)assertion
         reply:(Verdict)reply {
    XCTAssertTrue([request isEqual:_attempt]);
    XCTAssertTrue(assertion == _assertion);
    [_verdicts addObject:[reply copy]];
    if (_synchronous) reply(@YES);
}

- (void)cancel:(NSUUID *)request {
    XCTAssertTrue([request isEqual:_attempt]);
    _cancels++;
}

- (LoginHost *)mount:(UIWindow *)window replacing:(LoginHost *)old {
    LoginHost *host = [LoginHost new];
    if (old) XCTAssertTrue([host inheritSession:old]);
    host.pickers = [NSMutableArray array];
    host.view.frame = CGRectMake(0, 0, 320, 120);
    host.view.traitOverrides.displayScale = 2;
    [host beginAppearanceTransition:YES animated:NO];
    [window addSubview:host.view];
    [host endAppearanceTransition];
    XCTAssertTrue([host flush]);
    XCTAssertEqual(host.commits, 1u);
    XCTAssertEqual(host.editors.orderedFields.count, 3u);
    return host;
}

- (void)released:(LoginHost *)host column:(EditorColumn *)column {
    XCTAssertFalse(host.passkeyActive);
    XCTAssertFalse(host.scheduled);
    XCTAssertFalse(host.generation);
    XCTAssertNil(host.editors);
    XCTAssertNil(column.schedule);
    XCTAssertEqual(column.mounts, column.removals);
    XCTAssertEqual(host.paragraphCount, 0u);
    [host.view removeFromSuperview];
}

// Compare every editor counter (including layout cache, patch, binding,
// queue, frame and byte counts) and the actual native controls after each op.
- (NSArray *)baseline:(LoginHost *)h {
    EditorColumn *column = h.editors;
    NSMutableArray *values = [NSMutableArray array];
    for (int i = 0; i < EDITOR_STATS; i++) [values addObject:@([h stat:i])];
    [values addObjectsFromArray:@[@(h.commits), @(h.measured), @(column.frameWrites),
        @(column.updates), @(column.layouts), @(column.nativeMeasures), @(column.decisions)]];
    for (BasisEditorField *field in column.orderedFields) {
        [values addObjectsFromArray:@[field, @(field.key), @(field.tag), field.text, @(field.snapshot.version),
            @(field.isFirstResponder), [NSValue valueWithCGRect:field.frame]]];
    }
    return values;
}

- (void)runPath:(int)path window:(UIWindow *)window {
    _fetches = _cancels = 0;
    _synchronous = NO;
    _verdicts = [NSMutableArray array];
    LoginHost *host = [self mount:window replacing:nil];
    EditorColumn *column = host.editors;
    NSArray *baseline = [self baseline:host];
    LoginHost *next = nil;
    NSMutableString *events = [NSMutableString string];
    id<ASAuthorizationControllerDelegate> receiver = nil;
    NSArray *expected = [passkeyCounts[path] componentsSeparatedByString:@" "];
    int step = 0;
    for (NSString *op in [passkeyPaths[path] componentsSeparatedByString:@" "]) {
        TestPicker *picker = host.pickers.lastObject;
        if ([op hasPrefix:@"no"] || [op isEqual:@"wrongIdentity"] || [op isEqual:@"begin"] || [op isEqual:@"sync"]) {
            _synchronous = [op isEqual:@"sync"];
            _configured = ![op isEqual:@"noTestAccount"];
            NSString *identity = [op isEqual:@"noIdentity"] ? nil : [op isEqual:@"wrongIdentity"]
                ? @"other.invalid" : NSBundle.mainBundle.bundleIdentifier;
            [host signInWithDomain:[op isEqual:@"noDomain"] ? nil : @"login.invalid"
                       application:identity service:[op isEqual:@"noService"] ? nil : self
                        completion:^(BasisPasskeyResult result) {
                XCTAssertTrue(NSThread.isMainThread);
                switch (result) {
                    case BasisPasskeySuccess: [events appendString:@"S"]; break;
                    case BasisPasskeyCancelled: [events appendString:@"C"]; break;
                    case BasisPasskeyUnavailable: [events appendString:@"U"]; break;
                    case BasisPasskeyError: [events appendString:@"E"]; break;
                }
            }];
        } else if ([op isEqual:@"challenge"] || [op isEqual:@"failure"] || [op isEqual:@"wrongDomain"]) {
            _challenge([op isEqual:@"wrongDomain"] ? @"other.invalid" : @"login.invalid",
                       [op isEqual:@"failure"] ? nil : self.sample);
        } else if ([op isEqual:@"assertion"] || [op isEqual:@"malformed"]) {
            TestAuthorization *reply = [TestAuthorization new];
            _assertion = reply.credential = [TestAssertion new];
            _assertion.credentialID = _assertion.rawClientDataJSON = _assertion.rawAuthenticatorData =
                _assertion.userID = self.sample;
            if (![op isEqual:@"malformed"]) _assertion.signature = self.sample;
            [receiver authorizationController:picker didCompleteWithAuthorization:(id)reply];
        } else if ([op isEqual:@"error"] || [op isEqual:@"dismiss"] || [op isEqual:@"unavailable"]) {
            NSInteger code = [op isEqual:@"error"] ? ASAuthorizationErrorFailed :
                [op isEqual:@"dismiss"] ? ASAuthorizationErrorCanceled : ASAuthorizationErrorNotHandled;
            [receiver authorizationController:picker didCompleteWithError:
                [NSError errorWithDomain:ASAuthorizationErrorDomain code:code userInfo:nil]];
        } else if ([op isEqual:@"cancel"]) {
            [host cancelPasskey];
        } else if ([op isEqual:@"close"] || [op isEqual:@"inherit"]) {
            if ([op isEqual:@"inherit"]) next = [self mount:window replacing:host];
            else XCTAssertTrue([host close]);
            [self released:host column:column];
        } else if ([op isEqual:@"oldAccept"]) {
            _verdicts.firstObject(@YES);
        } else if ([op isEqual:@"accept"] || [op isEqual:@"reject"] || [op isEqual:@"offline"]) {
            _verdicts.lastObject([op isEqual:@"offline"] ? nil : @([op isEqual:@"accept"]));
        } else XCTFail(@"Unknown Passkey action");

        if (host.generation) {
            XCTAssertFalse(host.scheduled);
            XCTAssertTrue([[self baseline:host] isEqual:baseline]);
        }
        XCTAssertFalse(next.passkeyActive);
        picker = host.pickers.lastObject;
        if (picker.delegate) {
            self.lastDelegate = receiver = picker.delegate; // retain a stale delegate for deliberate replay
            XCTAssertEqual([picker.presentationContextProvider presentationAnchorForAuthorizationController:picker], window);
            XCTAssertEqual(picker.authorizationRequests.count, 1u);
            ASAuthorizationPlatformPublicKeyCredentialAssertionRequest *request = (id)picker.authorizationRequests.firstObject;
            XCTAssertTrue([request isKindOfClass:ASAuthorizationPlatformPublicKeyCredentialAssertionRequest.class]);
            XCTAssertTrue([request.relyingPartyIdentifier isEqual:@"login.invalid"]);
            XCTAssertTrue([request.challenge isEqual:self.sample]);
        }
        int calls = 0, stops = 0;
        for (TestPicker *p in host.pickers) {
            calls += p.calls;
            stops += p.cancels;
            if (!host.passkeyActive || p != picker) {
                XCTAssertNil(p.delegate);
                XCTAssertNil(p.presentationContextProvider);
            }
        }
        NSString *counts = [NSString stringWithFormat:@"%d%d%lu%d%d%d%@", _fetches, calls,
                (unsigned long)_verdicts.count, _cancels, stops, host.passkeyActive, events.length ? events : @"-"];
        NSLog(@"Passkey path=%d step=%d op=%@ counts=%@", path, step, op, counts);
        XCTAssertEqualObjects(counts, expected[step], @"path %d step %d", path, step);
        step++;
    }
    XCTAssertFalse(host.passkeyActive);
    LoginHost *live = next ?: host;
    if (live.generation) {
        EditorColumn *last = live.editors;
        XCTAssertTrue([live close]);
        [self released:live column:last];
    }
    _challenge = nil;
    _verdicts = nil;
    _assertion = nil;
}

- (void)testLogin {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    for (int i = 0; i < sizeof passkeyPaths / sizeof *passkeyPaths; i++) {
        @autoreleasepool { [self runPath:i window:window]; }
        XCTAssertNil(self.lastDelegate);
    }
}
@end
#endif
