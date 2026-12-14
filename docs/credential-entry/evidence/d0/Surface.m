#import "Counter.h"
#import <AuthenticationServices/AuthenticationServices.h>
void surface(CounterController *host, NSString *rp, NSData *challenge, ASAuthorizationPlatformPublicKeyCredentialAssertion *reply) {
    host.editors.orderedFields.firstObject.textContentType = UITextContentTypeOneTimeCode;
    ASAuthorizationPlatformPublicKeyCredentialProvider *p = [[ASAuthorizationPlatformPublicKeyCredentialProvider alloc] initWithRelyingPartyIdentifier:rp];
    ASAuthorizationController *a = [[ASAuthorizationController alloc] initWithAuthorizationRequests:@[[p createCredentialAssertionRequestWithChallenge:challenge]]];
    [a performRequests];
    [a cancel];
    (void)@[reply.credentialID,reply.rawClientDataJSON,reply.rawAuthenticatorData,reply.signature,reply.userID];
}
