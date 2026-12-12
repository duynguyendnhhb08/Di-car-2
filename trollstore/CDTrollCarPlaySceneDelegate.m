#import "CDTrollCarPlaySceneDelegate.h"
#import "CDCarDeckWorkspaceVC.h"

@implementation CDTrollCarPlaySceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *windowScene = (UIWindowScene *)scene;

    UIWindow *win = [[UIWindow alloc] initWithWindowScene:windowScene];
    CDCarDeckWorkspaceVC *vc = [[CDCarDeckWorkspaceVC alloc] init];
    vc.isCarPlayMode = YES;

    win.rootViewController = vc;
    self.window = win;
    [win makeKeyAndVisible];
}

- (void)sceneDidDisconnect:(UIScene *)scene {
    self.window = nil;
}

@end
