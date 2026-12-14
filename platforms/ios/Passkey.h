#import <AuthenticationServices/AuthenticationServices.h>

typedef NS_ENUM(NSInteger, BasisPasskeyResult) {
    BasisPasskeySuccess, BasisPasskeyCancelled, BasisPasskeyUnavailable, BasisPasskeyError
};
typedef void (^BasisPasskeyCompletion)(BasisPasskeyResult result);

// The app owns the server connection. Use the same request ID for both
// exchanges. All operations and replies run on the main thread. A nil
// challenge or a nil verification verdict means the exchange failed.
@protocol BasisPasskeyService <NSObject>
// Local configuration only. Check association, signing and account readiness.
- (BOOL)availableForDomain:(NSString *)domain application:(NSString *)bundleID;
- (void)begin:(NSUUID *)request reply:(void (^)(NSString *rp, NSData *challenge))reply;
- (void)verify:(NSUUID *)request assertion:(id<ASAuthorizationPublicKeyCredentialAssertion>)assertion
         reply:(void (^)(NSNumber *accepted))reply;
- (void)cancel:(NSUUID *)request;
@end
