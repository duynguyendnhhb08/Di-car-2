#import "CDCarPlayManager.h"
#import "CDPreferences.h"
#import "CDWelcomeOverlay.h"
#import "CDNightModeOverlay.h"
#import "CDQuickMenuView.h"
#import "CDVietnameseKeyboard.h"
#import "CDCarPlayPortal.h"
#import <CoreFoundation/CoreFoundation.h>

static void CDPreviewWelcomeCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CDPreferences sharedPreferences] reload];
        CDCarPlayManager *mgr = [CDCarPlayManager sharedManager];
        if (mgr.activeCarPlayScene) {
            [[CDWelcomeOverlay sharedOverlay] showOnWindowScene:mgr.activeCarPlayScene];
        } else if (mgr.activeCarPlayScreen) {
            [[CDWelcomeOverlay sharedOverlay] showOnScreen:mgr.activeCarPlayScreen];
        } else {
            [[CDWelcomeOverlay sharedOverlay] showOnScreen:[UIScreen mainScreen]];
        }
    });
}

static void CDPreviewKeyboardCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CDPreferences sharedPreferences] reload];
        CDCarPlayManager *mgr = [CDCarPlayManager sharedManager];
        if (mgr.activeCarPlayScene) {
            [[CDVietnameseKeyboard sharedKeyboard] showOnWindowScene:mgr.activeCarPlayScene targetInput:nil];
        } else if (mgr.activeCarPlayScreen) {
            [[CDVietnameseKeyboard sharedKeyboard] showOnScreen:mgr.activeCarPlayScreen targetInput:nil];
        } else {
            [[CDVietnameseKeyboard sharedKeyboard] showOnScreen:[UIScreen mainScreen] targetInput:nil];
        }
    });
}

@interface CDCarPlayManager () <CDQuickMenuDelegate, CDVietnameseKeyboardDelegate, CDCarPlayPortalDelegate>
@property (nonatomic, weak) UIWindowScene *activeCarPlayScene;
@property (nonatomic, weak) UIScreen *activeCarPlayScreen;
@property (nonatomic, assign) BOOL isCarPlayConnected;
@property (nonatomic, assign) BOOL hasShownWelcomeThisSession;
@end

@implementation CDCarPlayManager

+ (instancetype)sharedManager {
    static CDCarPlayManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDCarPlayManager alloc] init];
    });
    return instance;
}

- (void)startMonitoring {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(onScreenDidConnect:) name:UIScreenDidConnectNotification object:nil];
    [nc addObserver:self selector:@selector(onScreenDidDisconnect:) name:UIScreenDidDisconnectNotification object:nil];
    [nc addObserver:self selector:@selector(onSceneWillConnect:) name:UISceneWillConnectNotification object:nil];
    [nc addObserver:self selector:@selector(onSceneDidDisconnect:) name:UISceneDidDisconnectNotification object:nil];
    [nc addObserver:self selector:@selector(onPrefsChanged:) name:CDPreferencesChangedNotification object:nil];

    [CDQuickMenuView sharedMenu].delegate = self;
    [CDVietnameseKeyboard sharedKeyboard].delegate = self;
    [CDCarPlayPortal sharedPortal].delegate = self;

    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)self,
                                    CDPreviewWelcomeCallback,
                                    (__bridge CFStringRef)CDPreviewWelcomeDarwinNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)self,
                                    CDPreviewKeyboardCallback,
                                    (__bridge CFStringRef)CDPreviewKeyboardDarwinNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    // Check if CarPlay external screen is already attached at launch / after respring
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self scanExistingCarPlayDisplays];
    });
}

- (BOOL)isCarPlayScene:(UIScene *)scene {
    if (![scene isKindOfClass:[UIWindowScene class]]) return NO;
    UIWindowScene *ws = (UIWindowScene *)scene;
    NSString *role = ws.session.role ?: @"";
    if ([role containsString:@"CarPlay"] || [role containsString:@"CPTemplate"]) {
        return YES;
    }
    if (ws.screen && ws.screen != [UIScreen mainScreen]) {
        return YES;
    }
    return NO;
}

- (void)scanExistingCarPlayDisplays {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([self isCarPlayScene:scene]) {
            [self handleCarPlayConnectedWithWindowScene:(UIWindowScene *)scene];
            return;
        }
    }
    for (UIScreen *scr in [UIScreen screens]) {
        if (scr != [UIScreen mainScreen]) {
            [self handleCarPlayConnectedWithScreen:scr];
            return;
        }
    }
}

- (void)onSceneWillConnect:(NSNotification *)note {
    UIScene *scene = note.object;
    if ([self isCarPlayScene:scene]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self handleCarPlayConnectedWithWindowScene:(UIWindowScene *)scene];
        });
    }
}

- (void)onSceneDidDisconnect:(NSNotification *)note {
    UIScene *scene = note.object;
    if (scene == self.activeCarPlayScene) {
        [self handleCarPlayDisconnected];
    }
}

- (void)onScreenDidConnect:(NSNotification *)note {
    UIScreen *scr = note.object;
    if ([scr isKindOfClass:[UIScreen class]] && scr != [UIScreen mainScreen]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self handleCarPlayConnectedWithScreen:scr];
        });
    }
}

- (void)onScreenDidDisconnect:(NSNotification *)note {
    UIScreen *scr = note.object;
    if (scr == self.activeCarPlayScreen) {
        [self handleCarPlayDisconnected];
    }
}

- (void)onPrefsChanged:(NSNotification *)note {
    [[CDNightModeOverlay sharedOverlay] refreshAppearance];
    [[CDQuickMenuView sharedMenu] refreshConfiguration];
}

- (void)handleCarPlayConnectedWithWindowScene:(UIWindowScene *)windowScene {
    if (!windowScene) return;
    if (![CDPreferences sharedPreferences].enabled) return;

    self.activeCarPlayScene = windowScene;
    self.activeCarPlayScreen = windowScene.screen;
    self.isCarPlayConnected = YES;

    [[CDNightModeOverlay sharedOverlay] attachToWindowScene:windowScene];
    [[CDQuickMenuView sharedMenu] attachToWindowScene:windowScene];

    if (!self.hasShownWelcomeThisSession) {
        self.hasShownWelcomeThisSession = YES;
        [[CDWelcomeOverlay sharedOverlay] showOnWindowScene:windowScene];
    }
}

- (void)handleCarPlayConnectedWithScreen:(UIScreen *)screen {
    if (!screen) return;
    if (![CDPreferences sharedPreferences].enabled) return;

    self.activeCarPlayScreen = screen;
    self.isCarPlayConnected = YES;

    [[CDNightModeOverlay sharedOverlay] attachToScreen:screen];
    [[CDQuickMenuView sharedMenu] attachToScreen:screen];

    if (!self.hasShownWelcomeThisSession) {
        self.hasShownWelcomeThisSession = YES;
        [[CDWelcomeOverlay sharedOverlay] showOnScreen:screen];
    }
}

- (void)handleCarPlayDisconnected {
    self.isCarPlayConnected = NO;
    self.hasShownWelcomeThisSession = NO;
    self.activeCarPlayScene = nil;
    self.activeCarPlayScreen = nil;

    [[CDWelcomeOverlay sharedOverlay] dismissAnimated:NO];
    [[CDVietnameseKeyboard sharedKeyboard] dismissAnimated:NO];
    [[CDCarPlayPortal sharedPortal] dismissAnimated:NO];
    [[CDQuickMenuView sharedMenu] detach];
    [[CDNightModeOverlay sharedOverlay] detach];
}

- (void)presentKeyboardForTextInput:(id<UITextInput>)textInput onWindow:(UIWindow *)hostWindow {
    if (![CDPreferences sharedPreferences].enabled || ![CDPreferences sharedPreferences].keyboardEnabled) {
        return;
    }
    if (hostWindow.windowScene) {
        [[CDVietnameseKeyboard sharedKeyboard] showOnWindowScene:hostWindow.windowScene targetInput:textInput];
    } else if (self.activeCarPlayScene) {
        [[CDVietnameseKeyboard sharedKeyboard] showOnWindowScene:self.activeCarPlayScene targetInput:textInput];
    } else if (self.activeCarPlayScreen) {
        [[CDVietnameseKeyboard sharedKeyboard] showOnScreen:self.activeCarPlayScreen targetInput:textInput];
    } else {
        [[CDVietnameseKeyboard sharedKeyboard] showInCurrentHostWindowWithTargetInput:textInput];
    }
}

- (void)launchBridgedApp:(NSString *)bundleID {
    if (bundleID.length == 0) return;
    [CDCarPlayPortal launchApplicationWithBundleID:bundleID];
}

- (void)openYouTubeSearch:(NSString *)query {
    if (query.length == 0) return;
    NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSURL *ytURL = [NSURL URLWithString:[NSString stringWithFormat:@"youtube://results?search_query=%@", encoded ?: @""]];
    NSURL *webURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://m.youtube.com/results?search_query=%@", encoded ?: @""]];

    // Broadcast query via IPC for YouTube in-app hook if YouTube is active
    [CDPreferences writeIPCCommand:@{CDActiveSearchQueryKey: query}
                darwinNotification:CDYouTubeSearchDarwinNotification];

    if (![CDCarPlayPortal openURLInSystem:ytURL]) {
        [CDCarPlayPortal openURLInSystem:webURL];
    }
}

#pragma mark - CDQuickMenuDelegate

- (void)quickMenuDidRequestAppLaunch:(NSString *)bundleID {
    [self launchBridgedApp:bundleID];
}

- (void)quickMenuDidRequestPortal {
    if (self.activeCarPlayScene) {
        [[CDCarPlayPortal sharedPortal] showOnWindowScene:self.activeCarPlayScene];
    } else if (self.activeCarPlayScreen) {
        [[CDCarPlayPortal sharedPortal] showOnScreen:self.activeCarPlayScreen];
    }
}

- (void)quickMenuDidRequestHome {
    [[CDCarPlayPortal sharedPortal] dismissAnimated:YES];
    [[CDVietnameseKeyboard sharedKeyboard] dismissAnimated:YES];
    // Return to CarPlay dashboard
    [CDCarPlayPortal launchApplicationWithBundleID:@"com.apple.CarPlayApp"];
}

- (void)quickMenuDidRequestKeyboard {
    if (self.activeCarPlayScene) {
        [[CDVietnameseKeyboard sharedKeyboard] toggleOnWindowScene:self.activeCarPlayScene];
    } else if (self.activeCarPlayScreen) {
        [[CDVietnameseKeyboard sharedKeyboard] showOnScreen:self.activeCarPlayScreen targetInput:nil];
    } else {
        [[CDVietnameseKeyboard sharedKeyboard] showInCurrentHostWindowWithTargetInput:nil];
    }
}

- (void)quickMenuDidToggleNightMode {
    [[CDNightModeOverlay sharedOverlay] toggleNightMode];
}

#pragma mark - CDVietnameseKeyboardDelegate

- (void)vietnameseKeyboard:(id)keyboard didSubmitYouTubeQuery:(NSString *)query {
    [self openYouTubeSearch:query];
}

#pragma mark - CDCarPlayPortalDelegate

- (void)portalDidSelectAppBundleID:(NSString *)bundleID {
    [self launchBridgedApp:bundleID];
}

- (void)portalDidRequestYouTubeKeyboard {
    [self quickMenuDidRequestKeyboard];
}

@end
