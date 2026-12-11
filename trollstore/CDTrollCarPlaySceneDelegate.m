#import "CDTrollCarPlaySceneDelegate.h"
#import "CDCarDeckWorkspaceVC.h"

@interface CDTrollCarPlaySceneDelegate ()
@property (nonatomic, strong) CDCarDeckWorkspaceVC *workspaceVC;
@end

@implementation CDTrollCarPlaySceneDelegate

- (void)templateApplicationScene:(CPTemplateApplicationScene *)templateApplicationScene
   didConnectInterfaceController:(CPInterfaceController *)interfaceController
                        toWindow:(CPWindow *)window {
    self.interfaceController = interfaceController;
    self.carWindow = window;

    CDCarDeckWorkspaceVC *vc = [[CDCarDeckWorkspaceVC alloc] init];
    vc.isCarPlayMode = YES;
    self.workspaceVC = vc;

    window.rootViewController = vc;
    [window makeKeyAndVisible];

    // Configure CPMapTemplate so CarPlay routes fullscreen view + touch events to carWindow (CarTube architecture)
    CPMapTemplate *mapTemplate = [[CPMapTemplate alloc] init];
    mapTemplate.automaticallyHidesNavigationBar = YES;
    mapTemplate.hidesButtonsWithNavigationBar = YES;

    __weak typeof(self) weakSelf = self;
    CPBarButton *ytBtn = [[CPBarButton alloc] initWithTitle:@"▶ YouTube" handler:^(CPBarButton *b) {
        [weakSelf.workspaceVC loadURLString:@"https://m.youtube.com"];
    }];
    CPBarButton *kbBtn = [[CPBarButton alloc] initWithTitle:@"⌨ Phím Việt" handler:^(CPBarButton *b) {
        [weakSelf.workspaceVC toggleVietnameseKeyboard];
    }];
    CPBarButton *portalBtn = [[CPBarButton alloc] initWithTitle:@"⊞ Apps" handler:^(CPBarButton *b) {
        [weakSelf.workspaceVC togglePortalOverlay];
    }];
    CPBarButton *nightBtn = [[CPBarButton alloc] initWithTitle:@"🌙 Đêm" handler:^(CPBarButton *b) {
        [weakSelf.workspaceVC toggleNightMode];
    }];

    mapTemplate.leadingNavigationBarButtons = @[ytBtn, kbBtn];
    mapTemplate.trailingNavigationBarButtons = @[portalBtn, nightBtn];

    [interfaceController setRootTemplate:mapTemplate animated:NO completion:nil];
}

- (void)templateApplicationScene:(CPTemplateApplicationScene *)templateApplicationScene
didDisconnectInterfaceController:(CPInterfaceController *)interfaceController
                      fromWindow:(CPWindow *)window {
    self.workspaceVC = nil;
    self.interfaceController = nil;
    self.carWindow = nil;
}

@end
