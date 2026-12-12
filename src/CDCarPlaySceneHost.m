#import "CDCarPlaySceneHost.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

@interface CDCarPlaySceneHost ()
@property (nonatomic, strong) UIWindow *hostWindow;
@property (nonatomic, strong) id appViewController;
@property (nonatomic, copy) NSString *hostedBundleID;
@end

@implementation CDCarPlaySceneHost

+ (instancetype)sharedHost {
    static CDCarPlaySceneHost *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDCarPlaySceneHost alloc] init];
    });
    return instance;
}

- (BOOL)isBundleIDHosted:(NSString *)bundleID {
    return (self.hostedBundleID.length > 0 && [self.hostedBundleID isEqualToString:bundleID]);
}

- (id)findCarPlayCADisplay {
    @try {
        Class avDevCls = objc_getClass("AVExternalDevice");
        if (!avDevCls) return nil;
        SEL curSel = NSSelectorFromString(@"currentCarPlayExternalDevice");
        if (![avDevCls respondsToSelector:curSel]) return nil;
        id dev = ((id (*)(id, SEL))objc_msgSend)(avDevCls, curSel);
        if (!dev) return nil;

        SEL screenIDsSel = NSSelectorFromString(@"screenIDs");
        if (![dev respondsToSelector:screenIDsSel]) return nil;
        NSArray *ids = ((id (*)(id, SEL))objc_msgSend)(dev, screenIDsSel);
        NSString *targetID = (ids.count > 0) ? ids[0] : nil;
        if (targetID.length == 0) return nil;

        Class caDispCls = objc_getClass("CADisplay");
        if (!caDispCls) return nil;
        NSArray *displays = ((id (*)(id, SEL))objc_msgSend)(caDispCls, NSSelectorFromString(@"displays"));
        for (id disp in displays) {
            NSString *uid = [disp respondsToSelector:NSSelectorFromString(@"uniqueId")]
                ? ((id (*)(id, SEL))objc_msgSend)(disp, NSSelectorFromString(@"uniqueId"))
                : nil;
            if ([targetID isEqualToString:uid]) {
                return disp;
            }
        }
    } @catch (NSException *ex) {
        NSLog(@"[CarDeck] findCarPlayCADisplay exception: %@", ex);
    }
    return nil;
}

- (void)launchHostedAppWithBundleID:(NSString *)bundleID {
    if (bundleID.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self dismissHostedApp];

        @try {
            Class sbAppCtrlCls = objc_getClass("SBApplicationController");
            if (!sbAppCtrlCls) return;
            id appCtrl = ((id (*)(id, SEL))objc_msgSend)(sbAppCtrlCls, NSSelectorFromString(@"sharedInstance"));
            id sbApp = ((id (*)(id, SEL, id))objc_msgSend)(appCtrl, NSSelectorFromString(@"applicationWithBundleIdentifier:"), bundleID);
            if (!sbApp) return;

            // Locate CarPlay external display via CADisplay + FBSDisplayConfiguration
            id carDisplay = [self findCarPlayCADisplay];
            UIWindow *win = nil;
            if (carDisplay && objc_getClass("FBSDisplayConfiguration") && objc_getClass("UIRootSceneWindow")) {
                id dispCfg = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(
                    [objc_getClass("FBSDisplayConfiguration") alloc],
                    NSSelectorFromString(@"initWithCADisplay:isMainDisplay:"),
                    carDisplay,
                    NO);
                if (dispCfg) {
                    win = ((id (*)(id, SEL, id))objc_msgSend)(
                        [objc_getClass("UIRootSceneWindow") alloc],
                        NSSelectorFromString(@"initWithDisplayConfiguration:"),
                        dispCfg);
                }
            }

            if (!win) {
                for (UIScreen *scr in [UIScreen screens]) {
                    if (scr != [UIScreen mainScreen]) {
                        win = [[UIWindow alloc] initWithFrame:scr.bounds];
                        if ([win respondsToSelector:@selector(setScreen:)]) {
                            win.screen = scr;
                        }
                        break;
                    }
                }
            }
            if (!win) return;

            // Obtain mainDisplaySceneManager & SBDeviceApplicationSceneHandle
            Class coordCls = objc_getClass("SBSceneManagerCoordinator");
            if (!coordCls) return;
            id sceneMgr = ((id (*)(id, SEL))objc_msgSend)(coordCls, NSSelectorFromString(@"mainDisplaySceneManager"));
            if (!sceneMgr) return;

            id dispIdentity = ((id (*)(id, SEL))objc_msgSend)(sceneMgr, NSSelectorFromString(@"displayIdentity"));
            id sceneIdentity = nil;
            SEL idSel = NSSelectorFromString(@"_sceneIdentityForApplication:createPrimaryIfRequired:");
            SEL idSelAlt = NSSelectorFromString(@"newSceneIdentityForApplication:");
            if ([sceneMgr respondsToSelector:idSel]) {
                sceneIdentity = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(sceneMgr, idSel, sbApp, YES);
            } else if ([sceneMgr respondsToSelector:idSelAlt]) {
                sceneIdentity = ((id (*)(id, SEL, id))objc_msgSend)(sceneMgr, idSelAlt, sbApp);
            }
            if (!sceneIdentity || !dispIdentity) return;

            Class reqCls = objc_getClass("SBApplicationSceneHandleRequest");
            id req = ((id (*)(id, SEL, id, id, id))objc_msgSend)(
                reqCls,
                NSSelectorFromString(@"defaultRequestForApplication:sceneIdentity:displayIdentity:"),
                sbApp,
                sceneIdentity,
                dispIdentity);
            if (!req) return;

            id sceneHandle = ((id (*)(id, SEL, id))objc_msgSend)(
                sceneMgr,
                NSSelectorFromString(@"fetchOrCreateApplicationSceneHandleForRequest:"),
                req);
            if (!sceneHandle) return;

            Class entityCls = objc_getClass("SBDeviceApplicationSceneEntity");
            id entity = ((id (*)(id, SEL, id))objc_msgSend)(
                [entityCls alloc],
                NSSelectorFromString(@"initWithApplicationSceneHandle:"),
                sceneHandle);
            if (!entity) return;

            Class appVCCls = objc_getClass("SBAppViewController");
            if (!appVCCls) return;
            id appVC = ((id (*)(id, SEL, id, id))objc_msgSend)(
                [appVCCls alloc],
                NSSelectorFromString(@"initWithIdentifier:andApplicationSceneEntity:"),
                bundleID,
                entity);
            if (!appVC) return;

            if ([appVC respondsToSelector:NSSelectorFromString(@"setIgnoresOcclusions:")]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(appVC, NSSelectorFromString(@"setIgnoresOcclusions:"), NO);
            }
            if ([appVC respondsToSelector:NSSelectorFromString(@"setRequestedMode:")]) {
                ((void (*)(id, SEL, NSInteger))objc_msgSend)(appVC, NSSelectorFromString(@"setRequestedMode:"), 2);
            }

            SEL createTxSel = NSSelectorFromString(@"_createSceneUpdateTransactionForApplicationSceneEntity:deliveringActions:");
            if ([appVC respondsToSelector:createTxSel]) {
                id tx = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(appVC, createTxSel, entity, YES);
                if (tx && [tx respondsToSelector:NSSelectorFromString(@"begin")]) {
                    ((void (*)(id, SEL))objc_msgSend)(tx, NSSelectorFromString(@"begin"));
                }
            }
            if ([appVC respondsToSelector:NSSelectorFromString(@"_createSceneViewController")]) {
                ((void (*)(id, SEL))objc_msgSend)(appVC, NSSelectorFromString(@"_createSceneViewController"));
            }

            UIView *appView = ((UIView *(*)(id, SEL))objc_msgSend)(appVC, NSSelectorFromString(@"view"));
            if (!appView) return;

            // Leave slim 48px CarPlay left strip with native Home button so user can always return to CarPlay Home
            CGRect bounds = win.bounds;
            CGFloat stripW = 54.0;
            win.backgroundColor = [UIColor blackColor];
            win.windowLevel = UIWindowLevelAlert + 5.0;

            UIView *container = [[UIView alloc] initWithFrame:CGRectMake(stripW, 0, bounds.size.width - stripW, bounds.size.height)];
            container.clipsToBounds = YES;
            appView.frame = container.bounds;
            appView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [container addSubview:appView];
            [win addSubview:container];

            // CarPlay native-style left rail Home button
            UIView *rail = [[UIView alloc] initWithFrame:CGRectMake(0, 0, stripW, bounds.size.height)];
            rail.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.94];
            UIButton *homeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            homeBtn.frame = CGRectMake(6, bounds.size.height - 54, 42, 42);
            [homeBtn setTitle:@"⊞" forState:UIControlStateNormal];
            homeBtn.titleLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold];
            homeBtn.tintColor = [UIColor whiteColor];
            homeBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
            homeBtn.layer.cornerRadius = 12.0;
            [homeBtn addTarget:self action:@selector(dismissHostedApp) forControlEvents:UIControlEventTouchUpInside];
            [rail addSubview:homeBtn];
            [win addSubview:rail];

            self.hostWindow = win;
            self.appViewController = appVC;
            self.hostedBundleID = bundleID;

            win.hidden = NO;
            win.alpha = 0.0;
            [UIView animateWithDuration:0.25 animations:^{
                win.alpha = 1.0;
            }];
        } @catch (NSException *ex) {
            NSLog(@"[CarDeck] launchHostedAppWithBundleID failed: %@", ex);
        }
    });
}

- (void)dismissHostedApp {
    if (!self.hostWindow) {
        self.hostedBundleID = nil;
        self.appViewController = nil;
        return;
    }
    UIWindow *win = self.hostWindow;
    self.hostWindow = nil;
    self.appViewController = nil;
    self.hostedBundleID = nil;

    [UIView animateWithDuration:0.20 animations:^{
        win.alpha = 0.0;
    } completion:^(BOOL finished) {
        win.hidden = YES;
        for (UIView *v in win.subviews) {
            [v removeFromSuperview];
        }
    }];
}

@end
