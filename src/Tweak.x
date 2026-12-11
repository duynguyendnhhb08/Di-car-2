#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import "CDPreferences.h"
#import "CDCarPlayManager.h"
#import "CDVietnameseKeyboard.h"

#pragma mark - Private Class Declarations (iOS 15-16 CarKit / DashBoard / SpringBoard)

@interface CRCarPlayAppDeclaration : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign, getter=isSystemApp) BOOL systemApp;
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
+ (instancetype)declarationForAppRecord:(id)record;
+ (instancetype)declarationForAppProxy:(id)proxy;
+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID entitlements:(id)entitlements;
+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID entitlements:(id)entitlements infoPlistProxy:(id)proxy;
+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID infoPropertyList:(id)plist entitlements:(id)entitlements;
+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID infoPropertyList:(id)plist entitlements:(id)entitlements isInternal:(BOOL)isInternal;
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
- (BOOL)isPlaceholder;
@end

@interface SBApplicationInfo : NSObject
- (NSString *)bundleIdentifier;
- (BOOL)supportsCarPlay;
@end

@interface CARSessionStatus : NSObject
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

static NSString *CDExtractBundleIDFromObject(id obj) {
    if (!obj) return nil;
    if ([obj isKindOfClass:[NSString class]]) return (NSString *)obj;
    if ([obj respondsToSelector:@selector(bundleIdentifier)]) {
        id bid = [obj performSelector:@selector(bundleIdentifier)];
        if ([bid isKindOfClass:[NSString class]] && ((NSString *)bid).length > 0) return bid;
    }
    if ([obj respondsToSelector:@selector(applicationIdentifier)]) {
        id aid = [obj performSelector:@selector(applicationIdentifier)];
        if ([aid isKindOfClass:[NSString class]] && ((NSString *)aid).length > 0) return aid;
    }
    return nil;
}

static CRCarPlayAppDeclaration *CDSynthesizeCarPlayDeclaration(Class declClass, NSString *bundleID, CRCarPlayAppDeclaration *existing) {
    if (bundleID.length == 0) return existing;
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (!prefs.enabled || ![prefs isBundleIDBridged:bundleID]) {
        return existing;
    }

    CRCarPlayAppDeclaration *decl = existing;
    if (!decl && declClass) {
        decl = [[declClass alloc] init];
    }
    if (!decl) return nil;

    if ([decl respondsToSelector:@selector(setBundleIdentifier:)]) {
        decl.bundleIdentifier = bundleID;
    }
    if ([decl respondsToSelector:@selector(setRequiresGeoSupport:)]) {
        decl.requiresGeoSupport = NO;
    }
    if ([decl respondsToSelector:@selector(setSupportsAudio:)]) {
        decl.supportsAudio = YES;
    }
    if ([decl respondsToSelector:@selector(setSupportsTemplates:)]) {
        // Non-template apps (YouTube, Safari, TikTok, etc.) must NOT be forced into template-only mode
        if (!existing) {
            decl.supportsTemplates = NO;
        }
    }
    return decl;
}

static CRCarPlayAppPolicy *CDApplyBridgedCarPlayPolicy(CRCarPlayAppPolicy *policy, CRCarPlayAppDeclaration *decl) {
    if (!decl) return policy;
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (!prefs.enabled) return policy;

    NSString *bid = [decl respondsToSelector:@selector(bundleIdentifier)] ? decl.bundleIdentifier : nil;
    if (![prefs isBundleIDBridged:bid]) return policy;

    CRCarPlayAppPolicy *outPolicy = policy;
    if (!outPolicy) {
        Class policyClass = objc_getClass("CRCarPlayAppPolicy");
        if (policyClass) {
            outPolicy = [[policyClass alloc] init];
        }
    }
    if (!outPolicy) return nil;

    if ([outPolicy respondsToSelector:@selector(setCarPlaySupported:)]) {
        outPolicy.carPlaySupported = YES;
    }
    if ([outPolicy respondsToSelector:@selector(setCanDisplayOnCarScreen:)]) {
        outPolicy.canDisplayOnCarScreen = YES;
    }
    if ([outPolicy respondsToSelector:@selector(setShowsNotifications:)]) {
        outPolicy.showsNotifications = YES;
    }
    if ([outPolicy respondsToSelector:@selector(setBadgesAppIcon:)]) {
        outPolicy.badgesAppIcon = YES;
    }
    if ([outPolicy respondsToSelector:@selector(setLaunchUsingTemplateUI:)]) {
        // Render full UI scene on CarPlay 10-inch screen instead of blocking non-template apps
        outPolicy.launchUsingTemplateUI = NO;
    }
    return outPolicy;
}

#pragma mark - Group 1: CarKit App Declaration & Policy Hooks (Exposes YouTube & All Bridged Apps on CarPlay Home Screen & Settings)

%group CDCarPlayDeclarationHooks

%hook CRCarPlayAppDeclaration

+ (instancetype)declarationForAppRecord:(id)record {
    CRCarPlayAppDeclaration *orig = %orig;
    NSString *bid = CDExtractBundleIDFromObject(record);
    return CDSynthesizeCarPlayDeclaration(self, bid, orig);
}

+ (instancetype)declarationForAppProxy:(id)proxy {
    CRCarPlayAppDeclaration *orig = %orig;
    NSString *bid = CDExtractBundleIDFromObject(proxy);
    return CDSynthesizeCarPlayDeclaration(self, bid, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID entitlements:(id)entitlements {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID entitlements:(id)entitlements infoPlistProxy:(id)proxy {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID infoPropertyList:(id)plist entitlements:(id)entitlements {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID infoPropertyList:(id)plist entitlements:(id)entitlements isInternal:(BOOL)isInternal {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, orig);
}

%end

%end

%group CDCarPlayPolicyHooks

%hook CRCarPlayAppPolicyEvaluator

- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration {
    CRCarPlayAppPolicy *policy = %orig;
    return CDApplyBridgedCarPlayPolicy(policy, declaration);
}

- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration
                          inVehicleWithCertificateSerial:(NSData *)serial {
    CRCarPlayAppPolicy *policy = %orig;
    return CDApplyBridgedCarPlayPolicy(policy, declaration);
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

- (BOOL)isPlaceholder {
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
        NSString *procName = [NSProcessInfo processInfo].processName ?: @"";

        CDPreferences *prefs = [CDPreferences sharedPreferences];
        if (!prefs.enabled) {
            return;
        }

        BOOL isCarPlayHost = ([bundleID isEqualToString:@"com.apple.springboard"] ||
                              [bundleID isEqualToString:@"com.apple.CarPlayApp"] ||
                              [bundleID isEqualToString:@"com.apple.CarPlayTemplateUIHost"] ||
                              [procName isEqualToString:@"SpringBoard"] ||
                              [procName isEqualToString:@"carplayd"] ||
                              [procName isEqualToString:@"carkitd"]);
        BOOL isPreferences = [bundleID isEqualToString:@"com.apple.Preferences"];

        // Eagerly load CarKit & DashBoard frameworks in CarPlay hosts and Preferences
        // so CRCarPlayAppDeclaration / CRCarPlayAppPolicyEvaluator / DBApplicationInfo are guaranteed present before %init!
        if (isCarPlayHost || isPreferences) {
            dlopen("/System/Library/PrivateFrameworks/CarKit.framework/CarKit", RTLD_NOW);
            if (isCarPlayHost) {
                dlopen("/System/Library/PrivateFrameworks/DashBoard.framework/DashBoard", RTLD_NOW);
            }
        }

        if (objc_getClass("CRCarPlayAppDeclaration") != Nil) {
            %init(CDCarPlayDeclarationHooks);
        }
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

        if (isCarPlayHost && ([procName isEqualToString:@"SpringBoard"] || [bundleID isEqualToString:@"com.apple.CarPlayApp"])) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [[CDCarPlayManager sharedManager] startMonitoring];
            });
        }

        // Do not hook UIKit text fields inside Settings.app itself
        if (isPreferences) {
            return;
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
