#import <XCTest/XCTest.h>
#import "Counter.h"

// Cold simulator launches can enter XCTest before scene connection. Resolve
// the scene on every poll and use that same ready window throughout a case.
static inline UIWindow *awaitWindow(XCTestCase *test) {
    __block UIWindow *window;
    NSPredicate *ready = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindow *candidate = ((UIWindowScene *)scene).keyWindow;
            CounterController *owner = (CounterController *)candidate.rootViewController;
            if (candidate.isKeyWindow && !candidate.hidden && [owner isKindOfClass:CounterController.class] &&
                owner.viewIfLoaded.window == candidate && owner.commits) {
                window = candidate;
                return YES;
            }
        }
        return NO;
    }];
    if ([ready evaluateWithObject:UIApplication.sharedApplication]) return window;
    [test expectationForPredicate:ready evaluatedWithObject:UIApplication.sharedApplication handler:nil];
    [test waitForExpectationsWithTimeout:10 handler:nil];
    return window;
}
