#import "CDTrollPhoneSceneDelegate.h"
#import "CDTrollSettingsVC.h"

@implementation CDTrollPhoneSceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *ws = (UIWindowScene *)scene;
    UIWindow *win = [[UIWindow alloc] initWithWindowScene:ws];

    CDTrollSettingsVC *settings = [[CDTrollSettingsVC alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:settings];
    nav.navigationBar.prefersLargeTitles = YES;

    win.rootViewController = nav;
    self.window = win;
    [win makeKeyAndVisible];
}

@end
