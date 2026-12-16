#import <UIKit/UIKit.h>

#import "BasisUIHost.h"

@interface BasisUISceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong, nullable) UIWindow *window;
@end

@implementation BasisUISceneDelegate

- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)options {
    (void)session;
    (void)options;
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];
    self.window.rootViewController = [[BasisUIHostViewController alloc] init];
    [self.window makeKeyAndVisible];
}

- (void)sceneDidDisconnect:(UIScene *)scene {
    (void)scene;
    UIViewController *root = self.window.rootViewController;
    if ([root isKindOfClass:[BasisUIHostViewController class]]) {
        (void)[(BasisUIHostViewController *)root closeHost];
    }
    self.window = nil;
}

@end

@interface BasisUIAppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation BasisUIAppDelegate

- (UISceneConfiguration *)application:(UIApplication *)application
    configurationForConnectingSceneSession:(UISceneSession *)session
                                   options:(UISceneConnectionOptions *)options {
    (void)application;
    (void)options;
    UISceneConfiguration *config =
        [[UISceneConfiguration alloc] initWithName:@"BasisUIScene" sessionRole:session.role];
    config.delegateClass = BasisUISceneDelegate.class;
    return config;
}

@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(BasisUIAppDelegate.class));
    }
}
