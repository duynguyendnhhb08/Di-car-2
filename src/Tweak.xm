#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CDPreferences.h"
#import "CDCarPlayManager.h"
#import "CDVietnameseKeyboard.h"

#pragma mark - Private Class Declarations (iOS 15-16 CarPlay / DashBoard / CarPlayServices)

@interface CRCarPlayAppDeclaration : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign) BOOL systemApp;
@property (nonatomic, assign) BOOL requiresGeoSupport;
@property (nonatomic, assign) BOOL launchUsingSiri;
@property (nonatomic, assign) BOOL launchNotificationsUsingSiri;
@property (nonatomic, assign) BOOL supportsPlayMediaIntent;
@property (nonatomic, assign) BOOL supportsAudio;
@property (nonatomic, assign) BOOL supportsCalling;
@property (nonatomic, assign) BOOL supportsMessaging;
@property (nonatomic, assign) BOOL supportsTemplates;
@property (nonatomic, assign) BOOL supportsCharging;
@property (nonatomic, assign) BOOL supportsParking;
@property (nonatomic, assign) BOOL supportsQuickOrdering;
@property (nonatomic, assign) BOOL supportsPublicSafety;
@property (nonatomic, assign) BOOL supportsFueling;
@property (nonatomic, assign) BOOL supportsDrivingTask;
@end

@interface CRCarPlayAppPolicy : NSObject
@property (nonatomic, assign, getter=isCarPlaySupported) BOOL carPlaySupported;
@property (nonatomic, assign) BOOL canDisplayOnCarScreen;
@property (nonatomic, assign) BOOL launchUsingSiri;
@property (nonatomic, assign) BOOL launchNotificationsUsingSiri;
@property (nonatomic, assign) BOOL showsNotifications;
@property (nonatomic, assign) BOOL handlesCarIntents;
@property (nonatomic, assign) BOOL launchUsingTemplateUI;
@property (nonatomic, assign) BOOL badgesAppIcon;
@end

@interface CRCarPlayAppPolicyEvaluator : NSObject
- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration;
- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration inVehicleWithCertificateSerial:(NSData *)serial;
@end

@interface DBApplicationInfo : NSObject
- (NSString *)bundleIdentifier;
- (BOOL)presentsFullScreen;
- (BOOL)supportsDashboardNavigation;
- (BOOL)isHidden;
@end

@interface SBApplicationInfo : NSObject
- (NSString *)bundleIdentifier;
- (BOOL)supportsCarPlay;
@end

@interface DBDashboard : NSObject
- (void)sessionDidConnect:(id)session;
@end

@interface CARSessionStatus : NSObject
- (void)_notifyStartedConnectionAttemptOnTransport:(NSUInteger)transport;
- (void)_notifyDidConnectSession:(id)session;
@end

#pragma mark - Helpers

static BOOL CDIsOnCarPlayExternalDisplay(UIView *view) {
    UIWindow *win = view.window;
    if (!win) return NO;
    if (win.screen && win.screen != [UIScreen mainScreen]) {
        return YES;
    }
    NSString *role = win.windowScene.session.role ?: @"";
    if ([role containsString:@"CarPlay"] || [role containsString:@"CPTemplate"]) {
        return YES;
    }
    return NO;
}

static void CDApplyBridgedCarPlayPolicy(CRCarPlayAppPolicy *policy, CRCarPlayAppDeclaration *decl) {
    if (!policy || !decl) return;
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (!prefs.enabled) return;

    NSString *bid = [decl respondsToSelector:@selector(bundleIdentifier)] ? decl.bundleIdentifier : nil;
    if (![prefs isBundleIDBridged:bid]) return;

    if ([policy respondsToSelector:@selector(setCarPlaySupported:)]) {
        policy.carPlaySupported = YES;
    }
    if ([policy respondsToSelector:@selector(setCanDisplayOnCarScreen:)]) {
        policy.canDisplayOnCarScreen = YES;
    }
    if ([policy respondsToSelector:@selector(setShowsNotifications:)]) {
        policy.showsNotifications = YES;
    }
    if ([policy respondsToSelector:@selector(setLaunchUsingTemplateUI:)]) {
        // Non-template apps (YouTube, Safari, TikTok, etc.) render full-screen instead of template-only
        policy.launchUsingTemplateUI = NO;
    }
}

#pragma mark - Group 1: CarPlay Policy Evaluator (Exposes YouTube & All Selected Apps on CarPlay)

%group CDCarPlayPolicyHooks

%hook CRCarPlayAppPolicyEvaluator

- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration {
    CRCarPlayAppPolicy *policy = %orig;
    CDApplyBridgedCarPlayPolicy(policy, declaration);
    return policy;
}

- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration
                          inVehicleWithCertificateSerial:(NSData *)serial {
    CRCarPlayAppPolicy *policy = %orig;
    CDApplyBridgedCarPlayPolicy(policy, declaration);
    return policy;
}

%end

%end

#pragma mark - Group 2: DashBoard / SpringBoard CarPlay Hosting (iOS 15-16)

%group CDDashBoardAppInfoHooks

%hook DBApplicationInfo

- (BOOL)presentsFullScreen {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (prefs.enabled) {
        NSString *bid = [self respondsToSelector:@selector(bundleIdentifier)] ? [self bundleIdentifier] : nil;
        if ([prefs isBundleIDBridged:bid]) {
            return YES;
        }
    }
    return %orig;
}

- (BOOL)isHidden {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (prefs.enabled) {
        NSString *bid = [self respondsToSelector:@selector(bundleIdentifier)] ? [self bundleIdentifier] : nil;
        if ([prefs isBundleIDBridged:bid]) {
            return NO;
        }
    }
    return %orig;
}

%end

%end

%group CDSBApplicationInfoHooks

%hook SBApplicationInfo

- (BOOL)supportsCarPlay {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (prefs.enabled) {
        NSString *bid = [self respondsToSelector:@selector(bundleIdentifier)] ? [self bundleIdentifier] : nil;
        if ([prefs isBundleIDBridged:bid]) {
            return YES;
        }
    }
    return %orig;
}

%end

%end

%group CDCarSessionHooks

%hook CARSessionStatus

- (void)_notifyDidConnectSession:(id)session {
    %orig;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CDCarPlayManager sharedManager] startMonitoring];
    });
}

%end

%end

#pragma mark - Group 3: Client App Bridge & 10-inch Suzuki XL7 Telex Keyboard Hooks

%group CDClientAppHooks

%hook UITextField

- (BOOL)becomeFirstResponder {
    BOOL became = %orig;
    if (became && [CDPreferences sharedPreferences].enabled && [CDPreferences sharedPreferences].keyboardEnabled) {
        if (CDIsOnCarPlayExternalDisplay(self)) {
            [[CDCarPlayManager sharedManager] presentKeyboardForTextInput:self onWindow:self.window];
        }
    }
    return became;
}

%end

%hook UITextView

- (BOOL)becomeFirstResponder {
    BOOL became = %orig;
    if (became && [CDPreferences sharedPreferences].enabled && [CDPreferences sharedPreferences].keyboardEnabled) {
        if (CDIsOnCarPlayExternalDisplay(self)) {
            [[CDCarPlayManager sharedManager] presentKeyboardForTextInput:self onWindow:self.window];
        }
    }
    return became;
}

%end

%hook UIViewController

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (prefs.enabled && prefs.forceLandscapeOnCarPlay && self.isViewLoaded && CDIsOnCarPlayExternalDisplay(self.view)) {
        return UIInterfaceOrientationMaskLandscape;
    }
    return %orig;
}

%end

%end

#pragma mark - YouTube In-App Search IPC Listener

static void CDYouTubeSearchIPCCallback(CFNotificationCenterRef center,
                                       void *observer,
                                       CFStringRef name,
                                       const void *object,
                                       CFDictionaryRef userInfo) {
    NSDictionary *payload = [CDPreferences readIPCCommand];
    NSString *query = payload[CDActiveSearchQueryKey];
    if (query.length == 0) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"youtube://results?search_query=%@", encoded ?: @""]];
        if (url) {
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        }
    });
}

#pragma mark - Constructor

%ctor {
    @autoreleasepool {
        NSString *bundleID = [NSBundle mainBundle].bundleIdentifier ?: @"";

        // Never hook Preferences.app itself (keep Settings UI clean & responsive)
        if ([bundleID isEqualToString:@"com.apple.Preferences"]) {
            return;
        }

        // Load preferences upfront
        CDPreferences *prefs = [CDPreferences sharedPreferences];
        if (!prefs.enabled) {
            return;
        }

        // Initialize CarPlay Policy & DashBoard hooks safely only when classes exist
        if (objc_getClass("CRCarPlayAppPolicyEvaluator") != Nil) {
            %init(CDCarPlayPolicyHooks);
        }
        if (objc_getClass("DBApplicationInfo") != Nil) {
            %init(CDDashBoardAppInfoHooks);
        }
        if (objc_getClass("SBApplicationInfo") != Nil) {
            %init(CDSBApplicationInfoHooks);
        }
        if (objc_getClass("CARSessionStatus") != Nil) {
            %init(CDCarSessionHooks);
        }

        BOOL isCarPlayHost = ([bundleID isEqualToString:@"com.apple.springboard"] ||
                              [bundleID isEqualToString:@"com.apple.CarPlayApp"] ||
                              [bundleID isEqualToString:@"com.apple.CarPlayTemplateUIHost"]);

        if (isCarPlayHost) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [[CDCarPlayManager sharedManager] startMonitoring];
            });
        }

        // Initialize UIKit / Telex Keyboard / XL7 10" landscape bridge hooks in GUI apps
        if ([bundleID length] > 0 && ![bundleID hasSuffix:@".extension"] && objc_getClass("UIApplication") != Nil) {
            %init(CDClientAppHooks);

            if ([bundleID isEqualToString:@"com.google.ios.youtube"]) {
                CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                                NULL,
                                                CDYouTubeSearchIPCCallback,
                                                (__bridge CFStringRef)CDYouTubeSearchDarwinNotification,
                                                NULL,
                                                CFNotificationSuspensionBehaviorDeliverImmediately);
            }
        }
    }
}
