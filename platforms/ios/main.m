#import "Counter.h"
#if BASIS_BENCHMARK
#import "ButtonBenchmark.h"
#if BASIS_ROOT == 5
#import "CanvasBenchmark.h"
#elif BASIS_ARTICLE
#import "ArticleBenchmark.h"
#endif
#endif

#if BASIS_EDITOR_REPLAY
#include "editor_replay.h"
// The first ordinary open initializes the one linked MoonBit runtime.
// Switch the test application to a large list only for XCUITest launches.
@interface GestureLaunch : CounterController
@end
@implementation GestureLaunch
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = self.view.window;
        if ([self close] && basis_editor_fixture(0, 1000))
            window.rootViewController = [CounterController new];
    });
}
@end
#endif

// A scene can be disconnected without its session being discarded.
static NSMutableDictionary<NSString *, CounterController *> *parked;

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)options {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
#if BASIS_BENCHMARK
#if BASIS_ROOT == 5
    self.window.rootViewController = [CanvasBenchmark new];
#elif BASIS_ARTICLE
    self.window.rootViewController = [ArticleBenchmark new];
#else
    self.window.rootViewController = [ButtonBenchmark new];
#endif
    [self.window makeKeyAndVisible];
    return;
#endif
    self.window.rootViewController = parked[session.persistentIdentifier] ?: [CounterController new];
#if BASIS_EDITOR_REPLAY
    if ([NSProcessInfo.processInfo.arguments containsObject:@"-BasisWindowGesture"])
        self.window.rootViewController = [GestureLaunch new];
#endif
    [parked removeObjectForKey:session.persistentIdentifier];
    [self.window makeKeyAndVisible];
}
- (void)sceneDidDisconnect:(UIScene *)scene {
#if BASIS_BENCHMARK
    self.window = nil;
    return;
#endif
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
#if BASIS_BENCHMARK
    benchmarkMain = uptime();
#endif
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
    }
}
