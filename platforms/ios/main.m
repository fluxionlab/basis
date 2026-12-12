#import "Counter.h"

// A scene can be disconnected without its session being discarded.
static NSMutableDictionary<NSString *, CounterController *> *parked;

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)options {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = parked[session.persistentIdentifier] ?: [CounterController new];
    [parked removeObjectForKey:session.persistentIdentifier];
    [self.window makeKeyAndVisible];
}
- (void)sceneDidDisconnect:(UIScene *)scene {
    CounterController *old = (CounterController *)self.window.rootViewController;
    CounterController *next = [CounterController new];
    if (old.generation && [next inheritSession:old]) {
        if (!parked) parked = [NSMutableDictionary dictionary];
        parked[scene.session.persistentIdentifier] = next;
    } else {
        [old close];
    }
    self.window = nil;
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
- (void)application:(UIApplication *)application didDiscardSceneSessions:(NSSet<UISceneSession *> *)sessions {
    for (UISceneSession *session in sessions) {
        [parked[session.persistentIdentifier] close];
        [parked removeObjectForKey:session.persistentIdentifier];
    }
}
- (UISceneConfiguration *)application:(UIApplication *)application
    configurationForConnectingSceneSession:(UISceneSession *)session
    options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config = [[UISceneConfiguration alloc] initWithName:@"Counter" sessionRole:session.role];
    config.delegateClass = SceneDelegate.class;
    return config;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
    }
}
