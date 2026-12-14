#import "Passkey.h"

@class CounterController;

@interface PasskeyLogin : NSObject <ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding>
- (void)start:(CounterController *)host domain:(NSString *)domain service:(id<BasisPasskeyService>)service
   completion:(BasisPasskeyCompletion)completion;
- (void)cancel;
@end
