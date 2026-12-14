#import "Counter.h"
#import "PasskeyLogin.h"

// A new delegate per attempt keeps stale callbacks separate even when two
// attempts on the same screen are both waiting for a verification verdict.
@interface CounterController (PasskeyPresentation)
- (ASAuthorizationController *)passkeyController:(ASAuthorizationRequest *)request;
@end

typedef NS_ENUM(NSInteger, LoginPhase) { LoginIdle, LoginChallenge, LoginPicker, LoginVerification };

@implementation PasskeyLogin {
    __weak CounterController *_host;
    NSString *_domain;
    id<BasisPasskeyService> _service;
    NSUUID *_request;
    ASAuthorizationController *_picker;
    BasisPasskeyCompletion _completion;
    LoginPhase _phase;
}

- (void)finish:(BasisPasskeyResult)result {
    BasisPasskeyCompletion completion = _completion;
    _phase = LoginIdle;
    _completion = nil;
    _picker.delegate = nil;
    _picker.presentationContextProvider = nil;
    _picker = nil;
    _service = nil;
    completion(result);
}

- (void)cancel {
    if (_phase == LoginIdle) return;
    // Sever the delegate and consume the phase before calling cancellation
    // hooks. They can synchronously deliver one last reply.
    id<BasisPasskeyService> service = _service;
    NSUUID *request = _request;
    ASAuthorizationController *picker = _picker;
    _phase = LoginIdle;
    picker.delegate = nil;
    picker.presentationContextProvider = nil;
    [picker cancel];
    [service cancel:request];
    [self finish:BasisPasskeyCancelled];
}

- (ASPresentationAnchor)presentationAnchorForAuthorizationController:(ASAuthorizationController *)controller {
    return _host.viewIfLoaded.window;
}

- (void)receivedDomain:(NSString *)rp challenge:(NSData *)challenge {
    NSCAssert(NSThread.isMainThread, @"Passkey service must reply on main");
    if (_phase != LoginChallenge) return;
    if (![_domain isEqualToString:rp] || !challenge.length) {
        [self finish:BasisPasskeyError];
        return;
    }
    CounterController *host = _host;
    if (!host.viewIfLoaded.window) {
        [self finish:BasisPasskeyUnavailable];
        return;
    }
    ASAuthorizationPlatformPublicKeyCredentialProvider *provider =
        [[ASAuthorizationPlatformPublicKeyCredentialProvider alloc] initWithRelyingPartyIdentifier:_domain];
    _picker = [host passkeyController:[provider createCredentialAssertionRequestWithChallenge:challenge]];
    _picker.delegate = self;
    _picker.presentationContextProvider = self;
    _phase = LoginPicker;
    [_picker performRequests];
}

- (void)start:(CounterController *)host domain:(NSString *)domain service:(id<BasisPasskeyService>)service
   completion:(BasisPasskeyCompletion)completion {
    _host = host;
    _domain = [domain copy];
    _service = service;
    _completion = [completion copy];
    _request = [NSUUID UUID];
    _phase = LoginChallenge;
    __weak PasskeyLogin *target = self;
    [service begin:_request reply:^(NSString *rp, NSData *challenge) {
        [target receivedDomain:rp challenge:challenge];
    }];
}

- (void)authorizationController:(ASAuthorizationController *)controller didCompleteWithError:(NSError *)error {
    if (_phase != LoginPicker || controller != _picker) return;
    BasisPasskeyResult result = BasisPasskeyError;
    if ([error.domain isEqualToString:ASAuthorizationErrorDomain]) {
        if (error.code == ASAuthorizationErrorCanceled) result = BasisPasskeyCancelled;
        if (error.code == ASAuthorizationErrorNotHandled || error.code == ASAuthorizationErrorNotInteractive)
            result = BasisPasskeyUnavailable;
    }
    [self finish:result];
}

- (void)authorizationController:(ASAuthorizationController *)controller
  didCompleteWithAuthorization:(ASAuthorization *)authorization {
    if (_phase != LoginPicker || controller != _picker) return;
    id<ASAuthorizationPublicKeyCredentialAssertion> assertion = (id)authorization.credential;
    if (![assertion conformsToProtocol:@protocol(ASAuthorizationPublicKeyCredentialAssertion)] ||
        !assertion.credentialID.length || !assertion.rawClientDataJSON.length ||
        !assertion.rawAuthenticatorData.length || !assertion.signature.length) {
        [self finish:BasisPasskeyError];
        return;
    }
    _phase = LoginVerification;
    _picker.delegate = nil;
    _picker.presentationContextProvider = nil;
    _picker = nil;
    __weak PasskeyLogin *target = self;
    [_service verify:_request assertion:assertion reply:^(NSNumber *accepted) {
        NSCAssert(NSThread.isMainThread, @"Passkey service must reply on main");
        PasskeyLogin *login = target;
        if (login && login->_phase == LoginVerification)
            [login finish:[accepted isEqual:@YES] ? BasisPasskeySuccess : BasisPasskeyError];
    }];
}
@end
