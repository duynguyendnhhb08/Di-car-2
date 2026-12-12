#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import "CDPreferences.h"
#import "CDCarPlayManager.h"
#import "CDCarPlaySceneHost.h"
#import "CDVietnameseKeyboard.h"

#pragma mark - Private Class Declarations (iOS 15-16 CarPlay.app / DashBoard / CarKit / SpringBoard)

@interface CRCarPlayAppDeclaration : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *bundlePath;
@property (nonatomic, assign, getter=isSystemApp) BOOL systemApp;
@property (nonatomic, assign) BOOL requiresGeoSupport;
@property (nonatomic, assign) BOOL launchUsingSiri;
@property (nonatomic, assign) BOOL launchNotificationsUsingSiri;
@property (nonatomic, assign) BOOL supportsPlayMediaIntent;
@property (nonatomic, assign) BOOL supportsAudio;
@property (nonatomic, assign) BOOL supportsMaps;
@property (nonatomic, assign) BOOL supportsCalling;
@property (nonatomic, assign) BOOL supportsMessaging;
@property (nonatomic, assign) BOOL supportsTemplates;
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
@property (nonatomic, assign) BOOL showsNotifications;
@property (nonatomic, assign) BOOL launchUsingTemplateUI;
@property (nonatomic, assign) BOOL badgesAppIcon;
@end

@interface CRCarPlayAppPolicyEvaluator : NSObject
- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration;
- (CRCarPlayAppPolicy *)effectivePolicyForAppDeclaration:(CRCarPlayAppDeclaration *)declaration inVehicleWithCertificateSerial:(NSData *)serial;
@end

@interface FBSApplicationLibraryConfiguration : NSObject
@property (nonatomic, strong) Class applicationInfoClass;
@property (nonatomic, strong) Class applicationPlaceholderClass;
@property (nonatomic, assign) BOOL allowConcurrentLoading;
@property (nonatomic, copy) BOOL (^installedApplicationFilter)(id appProxy, NSSet *tags);
@end

@interface FBSApplicationLibrary : NSObject
- (instancetype)initWithConfiguration:(FBSApplicationLibraryConfiguration *)configuration;
- (NSArray *)allInstalledApplications;
- (id)applicationInfoForBundleIdentifier:(NSString *)bundleIdentifier;
- (void)addApplicationProxy:(id)proxy withOverrideURL:(NSURL *)url;
@end

@interface CARApplication : NSObject
+ (id)_newApplicationLibrary;
@end

@interface CARApplicationInfo : NSObject
- (NSString *)bundleIdentifier;
- (NSURL *)bundleURL;
- (NSString *)bundleType;
- (NSArray *)tags;
- (CRCarPlayAppDeclaration *)carPlayDeclaration;
@end

@interface CARApplicationLaunchInfo : NSObject
+ (id)launchInfoForApplication:(id)application withActivationSettings:(id)settings;
@end

@interface _CARDashboardHomeViewController : NSObject
- (id)library;
- (void)_handleAppLibraryRefresh;
@end

@interface DBApplicationInfo : NSObject
- (NSString *)bundleIdentifier;
- (NSURL *)bundleURL;
- (NSString *)bundleType;
- (NSArray *)tags;
- (CRCarPlayAppDeclaration *)carPlayDeclaration;
- (BOOL)presentsFullScreen;
- (BOOL)isHidden;
- (BOOL)isPlaceholder;
@end

@interface DBApplicationLaunchInfo : NSObject
+ (id)launchInfoForApplication:(id)application withActivationSettings:(id)settings;
@end

@interface _DBDashboardHomeViewController : NSObject
- (id)library;
- (void)_handleAppLibraryRefresh;
@end

@interface SBApplicationInfo : NSObject
- (NSString *)bundleIdentifier;
- (BOOL)supportsCarPlay;
@end

@interface CARSessionStatus : NSObject
- (void)_notifyDidConnectSession:(id)session;
@end

@interface SBSuspendedUnderLockManager : NSObject
- (BOOL)_shouldBeBackgroundUnderLockForScene:(id)scene withSettings:(id)settings;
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
        id bid = ((id (*)(id, SEL))objc_msgSend)(obj, @selector(bundleIdentifier));
        if ([bid isKindOfClass:[NSString class]] && ((NSString *)bid).length > 0) return bid;
    }
    SEL appIdSel = NSSelectorFromString(@"applicationIdentifier");
    if ([obj respondsToSelector:appIdSel]) {
        id aid = ((id (*)(id, SEL))objc_msgSend)(obj, appIdSel);
        if ([aid isKindOfClass:[NSString class]] && ((NSString *)aid).length > 0) return aid;
    }
    return nil;
}

static id CDGetIvarObj(id obj, const char *ivarName) {
    if (!obj || !ivarName) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), ivarName);
    if (!iv) return nil;
    return object_getIvar(obj, iv);
}

static void CDSetIvarObj(id obj, const char *ivarName, id value) {
    if (!obj || !ivarName) return;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), ivarName);
    if (!iv) return;
    object_setIvar(obj, iv, value);
}

static CRCarPlayAppDeclaration *CDSynthesizeCarPlayDeclaration(Class declClass, NSString *bundleID, id bundleURLOrPath, CRCarPlayAppDeclaration *existing) {
    if (bundleID.length == 0) return existing;
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (!prefs.enabled || ![prefs isBundleIDBridged:bundleID]) {
        return existing;
    }

    CRCarPlayAppDeclaration *decl = existing;
    if (!decl) {
        Class cls = declClass ?: objc_getClass("CRCarPlayAppDeclaration");
        if (cls) {
            decl = [[cls alloc] init];
        }
    }
    if (!decl) return nil;

    if ([decl respondsToSelector:@selector(setBundleIdentifier:)]) {
        decl.bundleIdentifier = bundleID;
    }
    if (bundleURLOrPath && [decl respondsToSelector:@selector(setBundlePath:)]) {
        if ([bundleURLOrPath isKindOfClass:[NSURL class]]) {
            decl.bundlePath = ((NSURL *)bundleURLOrPath).path;
        } else if ([bundleURLOrPath isKindOfClass:[NSString class]]) {
            decl.bundlePath = bundleURLOrPath;
        }
    }
    if ([decl respondsToSelector:@selector(setRequiresGeoSupport:)]) {
        decl.requiresGeoSupport = NO;
    }
    if (!existing) {
        // Non-template apps (YouTube, Safari, TikTok...) MUST set supportsTemplates = NO
        // and supportsMaps = YES so CarPlay puts their icon on the Home Screen without spinning up a template host
        if ([decl respondsToSelector:@selector(setSupportsTemplates:)]) {
            decl.supportsTemplates = NO;
        }
        if ([decl respondsToSelector:@selector(setSupportsMaps:)]) {
            decl.supportsMaps = YES;
        }
        if ([decl respondsToSelector:@selector(setSupportsAudio:)]) {
            decl.supportsAudio = YES;
        }
    }
    return decl;
}

static void CDInjectDeclarationsIntoAppLibrary(id appLibrary) {
    if (!appLibrary) return;
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (!prefs.enabled) return;
    if (![appLibrary respondsToSelector:@selector(allInstalledApplications)]) return;

    @try {
        NSArray *apps = [appLibrary allInstalledApplications];
        for (id appInfo in apps) {
            NSString *bid = CDExtractBundleIDFromObject(appInfo);
            if (bid.length == 0 || ![prefs isBundleIDBridged:bid]) continue;

            // Skip stock hidden apple daemons
            if ([bid hasPrefix:@"com.apple."] &&
                ![bid isEqualToString:@"com.apple.mobilesafari"] &&
                ![bid isEqualToString:@"com.apple.Maps"] &&
                ![bid isEqualToString:@"com.apple.Music"] &&
                ![bid isEqualToString:@"com.apple.tv"]) {
                continue;
            }

            id existingDecl = CDGetIvarObj(appInfo, "_carPlayDeclaration");
            if (!existingDecl && [appInfo respondsToSelector:@selector(carPlayDeclaration)]) {
                existingDecl = [appInfo carPlayDeclaration];
            }

            if (!existingDecl) {
                id bURL = [appInfo respondsToSelector:@selector(bundleURL)] ? [appInfo bundleURL] : nil;
                CRCarPlayAppDeclaration *decl = CDSynthesizeCarPlayDeclaration(nil, bid, bURL, nil);
                if (decl) {
                    CDSetIvarObj(appInfo, "_carPlayDeclaration", decl);
                    NSArray *oldTags = CDGetIvarObj(appInfo, "_tags");
                    NSMutableArray *newTags = [NSMutableArray arrayWithObject:@"CarDeckBridged"];
                    if ([oldTags isKindOfClass:[NSArray class]]) {
                        [newTags addObjectsFromArray:oldTags];
                    }
                    CDSetIvarObj(appInfo, "_tags", [newTags copy]);
                }
            }
        }
    } @catch (NSException *ex) {
        NSLog(@"[CarDeck] CDInjectDeclarationsIntoAppLibrary exception: %@", ex);
    }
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
        outPolicy.launchUsingTemplateUI = NO;
    }
    return outPolicy;
}

static BOOL CDIsCarDeckBridgedAppInfo(id appInfo) {
    if (!appInfo) return NO;
    id tags = [appInfo respondsToSelector:@selector(tags)] ? [appInfo tags] : CDGetIvarObj(appInfo, "_tags");
    return ([tags isKindOfClass:[NSArray class]] && [tags containsObject:@"CarDeckBridged"]);
}

static void CDSendLaunchToSpringBoard(NSString *bundleID) {
    if (bundleID.length == 0) return;
    [CDPreferences writeIPCCommand:@{@"bundleID": bundleID}
                darwinNotification:CDLaunchAppDarwinNotification];
}

#pragma mark - Group 1: FBSApplicationLibrary & CarPlay App Loader (THE KEY FOR SHOWING YOUTUBE ON CARPLAY HOME SCREEN!)

%group CDFBSAppLibraryHooks

%hook FBSApplicationLibraryConfiguration

- (void)setInstalledApplicationFilter:(BOOL (^)(id appProxy, NSSet *tags))filter {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (!prefs.enabled || !filter) {
        %orig;
        return;
    }
    BOOL (^wrapped)(id, NSSet *) = ^BOOL(id appProxy, NSSet *tags) {
        if (filter(appProxy, tags)) {
            return YES;
        }
        NSString *bid = CDExtractBundleIDFromObject(appProxy);
        if (bid.length > 0 && [prefs isBundleIDBridged:bid]) {
            // Skip Apple internal daemons
            if ([bid hasPrefix:@"com.apple."] &&
                ![bid isEqualToString:@"com.apple.mobilesafari"] &&
                ![bid isEqualToString:@"com.apple.Maps"] &&
                ![bid isEqualToString:@"com.apple.Music"] &&
                ![bid isEqualToString:@"com.apple.tv"]) {
                return NO;
            }
            return YES;
        }
        return NO;
    };
    %orig(wrapped);
}

%end

%hook FBSApplicationLibrary

- (instancetype)initWithConfiguration:(FBSApplicationLibraryConfiguration *)configuration {
    id lib = %orig;
    if (lib && configuration) {
        NSString *clsName = NSStringFromClass(configuration.applicationInfoClass) ?: @"";
        if ([clsName containsString:@"CARApplicationInfo"] ||
            [clsName containsString:@"DBApplicationInfo"] ||
            [[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.CarPlayApp"]) {
            CDInjectDeclarationsIntoAppLibrary(lib);
        }
    }
    return lib;
}

%end

%end

#pragma mark - Group 2: iOS 15 CARApplication / CARApplicationInfo / CARApplicationLaunchInfo

%group CDCARApplicationHooks

%hook CARApplication

+ (id)_newApplicationLibrary {
    id lib = %orig;
    CDInjectDeclarationsIntoAppLibrary(lib);
    return lib;
}

%end

%end

%group CDCARApplicationInfoHooks

%hook CARApplicationInfo

- (CRCarPlayAppDeclaration *)carPlayDeclaration {
    CRCarPlayAppDeclaration *decl = %orig;
    if (!decl) {
        NSString *bid = [self respondsToSelector:@selector(bundleIdentifier)] ? [self bundleIdentifier] : nil;
        id bURL = [self respondsToSelector:@selector(bundleURL)] ? [self bundleURL] : nil;
        decl = CDSynthesizeCarPlayDeclaration(nil, bid, bURL, nil);
        if (decl) {
            CDSetIvarObj(self, "_carPlayDeclaration", decl);
        }
    }
    return decl;
}

%end

%end

%group CDCARLaunchHooks

%hook CARApplicationLaunchInfo

+ (id)launchInfoForApplication:(id)application withActivationSettings:(id)settings {
    if (CDIsCarDeckBridgedAppInfo(application)) {
        NSString *bid = CDExtractBundleIDFromObject(application);
        CDSendLaunchToSpringBoard(bid);
        return nil;
    }
    return %orig;
}

%end

%end

%group CDCARDashboardHomeHooks

%hook _CARDashboardHomeViewController

- (void)_handleAppLibraryRefresh {
    if ([self respondsToSelector:@selector(library)]) {
        CDInjectDeclarationsIntoAppLibrary([self library]);
    }
    %orig;
}

%end

%end

#pragma mark - Group 3: iOS 16 DashBoard (DBApplicationInfo / DBApplicationLaunchInfo / _DBDashboardHomeViewController)

%group CDDashBoardAppInfoHooks

%hook DBApplicationInfo

- (CRCarPlayAppDeclaration *)carPlayDeclaration {
    CRCarPlayAppDeclaration *decl = %orig;
    if (!decl) {
        NSString *bid = [self respondsToSelector:@selector(bundleIdentifier)] ? [self bundleIdentifier] : nil;
        id bURL = [self respondsToSelector:@selector(bundleURL)] ? [self bundleURL] : nil;
        decl = CDSynthesizeCarPlayDeclaration(nil, bid, bURL, nil);
        if (decl) {
            CDSetIvarObj(self, "_carPlayDeclaration", decl);
        }
    }
    return decl;
}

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

%group CDDBLaunchHooks

%hook DBApplicationLaunchInfo

+ (id)launchInfoForApplication:(id)application withActivationSettings:(id)settings {
    if (CDIsCarDeckBridgedAppInfo(application)) {
        NSString *bid = CDExtractBundleIDFromObject(application);
        CDSendLaunchToSpringBoard(bid);
        return nil;
    }
    return %orig;
}

%end

%end

%group CDDBDashboardHomeHooks

%hook _DBDashboardHomeViewController

- (void)_handleAppLibraryRefresh {
    if ([self respondsToSelector:@selector(library)]) {
        CDInjectDeclarationsIntoAppLibrary([self library]);
    }
    %orig;
}

%end

%end

#pragma mark - Group 4: CarKit Declaration & Policy Evaluator (CarPlay.app, SpringBoard, Preferences)

%group CDCarPlayDeclarationHooks

%hook CRCarPlayAppDeclaration

+ (instancetype)declarationForAppRecord:(id)record {
    CRCarPlayAppDeclaration *orig = %orig;
    NSString *bid = CDExtractBundleIDFromObject(record);
    return CDSynthesizeCarPlayDeclaration(self, bid, nil, orig);
}

+ (instancetype)declarationForAppProxy:(id)proxy {
    CRCarPlayAppDeclaration *orig = %orig;
    NSString *bid = CDExtractBundleIDFromObject(proxy);
    return CDSynthesizeCarPlayDeclaration(self, bid, nil, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID entitlements:(id)entitlements {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, nil, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID entitlements:(id)entitlements infoPlistProxy:(id)proxy {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, nil, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID infoPropertyList:(id)plist entitlements:(id)entitlements {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, nil, orig);
}

+ (instancetype)declarationForBundleIdentifier:(NSString *)bundleID infoPropertyList:(id)plist entitlements:(id)entitlements isInternal:(BOOL)isInternal {
    CRCarPlayAppDeclaration *orig = %orig;
    return CDSynthesizeCarPlayDeclaration(self, bundleID, nil, orig);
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

#pragma mark - Group 5: SpringBoard Lock Persistence & Support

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

%group CDSBLockHooks

%hook SBSuspendedUnderLockManager

- (BOOL)_shouldBeBackgroundUnderLockForScene:(id)scene withSettings:(id)settings {
    BOOL shouldBg = %orig;
    if (shouldBg && scene) {
        @try {
            id client = [scene respondsToSelector:NSSelectorFromString(@"client")]
                ? ((id (*)(id, SEL))objc_msgSend)(scene, NSSelectorFromString(@"client"))
                : nil;
            id proc = (client && [client respondsToSelector:NSSelectorFromString(@"process")])
                ? ((id (*)(id, SEL))objc_msgSend)(client, NSSelectorFromString(@"process"))
                : nil;
            NSString *bid = CDExtractBundleIDFromObject(proc);
            if ([[CDCarPlaySceneHost sharedHost] isBundleIDHosted:bid]) {
                return NO;
            }
        } @catch (NSException *ex) {}
    }
    return shouldBg;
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

#pragma mark - Group 6: Client App Bridge & 10-inch Suzuki XL7 Telex Keyboard Hooks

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

#pragma mark - Darwin IPC Callbacks

static void CDLaunchAppIPCCallback(CFNotificationCenterRef center,
                                   void *observer,
                                   CFStringRef name,
                                   const void *object,
                                   CFDictionaryRef userInfo) {
    NSDictionary *payload = [CDPreferences readIPCCommand];
    NSString *bid = payload[@"bundleID"];
    if (bid.length > 0) {
        [[CDCarPlaySceneHost sharedHost] launchHostedAppWithBundleID:bid];
    }
}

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

        BOOL isSpringBoard = ([bundleID isEqualToString:@"com.apple.springboard"] || [procName isEqualToString:@"SpringBoard"]);
        BOOL isCarPlayApp = ([bundleID isEqualToString:@"com.apple.CarPlayApp"] || [procName isEqualToString:@"CarPlay"]);
        BOOL isCarDaemon = ([bundleID isEqualToString:@"com.apple.CarPlayTemplateUIHost"] ||
                            [procName isEqualToString:@"carplayd"] ||
                            [procName isEqualToString:@"carkitd"]);
        BOOL isPreferences = [bundleID isEqualToString:@"com.apple.Preferences"];

        // Eagerly load CarKit & DashBoard frameworks so runtime classes exist before %init
        if (isSpringBoard || isCarPlayApp || isCarDaemon || isPreferences) {
            dlopen("/System/Library/PrivateFrameworks/CarKit.framework/CarKit", RTLD_NOW);
            if (isSpringBoard || isCarPlayApp || isCarDaemon) {
                dlopen("/System/Library/PrivateFrameworks/DashBoard.framework/DashBoard", RTLD_NOW);
            }
        }

        // 1. FBSApplicationLibrary hooks in CarPlayApp & SpringBoard (critical for populating YouTube icon on CarPlay Home!)
        if ((isCarPlayApp || isSpringBoard) && objc_getClass("FBSApplicationLibraryConfiguration") != Nil && objc_getClass("FBSApplicationLibrary") != Nil) {
            %init(CDFBSAppLibraryHooks);
        }

        // 2. iOS 15 CAR* hooks (CarPlay.app)
        if (objc_getClass("CARApplication") != Nil) {
            %init(CDCARApplicationHooks);
        }
        if (objc_getClass("CARApplicationInfo") != Nil) {
            %init(CDCARApplicationInfoHooks);
        }
        if (objc_getClass("CARApplicationLaunchInfo") != Nil) {
            %init(CDCARLaunchHooks);
        }
        if (objc_getClass("_CARDashboardHomeViewController") != Nil) {
            %init(CDCARDashboardHomeHooks);
        }

        // 3. iOS 16 DashBoard DB* hooks
        if (objc_getClass("DBApplicationInfo") != Nil) {
            %init(CDDashBoardAppInfoHooks);
        }
        if (objc_getClass("DBApplicationLaunchInfo") != Nil) {
            %init(CDDBLaunchHooks);
        }
        if (objc_getClass("_DBDashboardHomeViewController") != Nil) {
            %init(CDDBDashboardHomeHooks);
        }

        // 4. CarKit Declaration & Policy hooks (CarPlayApp, SpringBoard, carplayd, carkitd, Preferences)
        if (objc_getClass("CRCarPlayAppDeclaration") != Nil) {
            %init(CDCarPlayDeclarationHooks);
        }
        if (objc_getClass("CRCarPlayAppPolicyEvaluator") != Nil) {
            %init(CDCarPlayPolicyHooks);
        }

        // 5. SpringBoard hooks & live scene host listener
        if (isSpringBoard) {
            if (objc_getClass("SBApplicationInfo") != Nil) {
                %init(CDSBApplicationInfoHooks);
            }
            if (objc_getClass("SBSuspendedUnderLockManager") != Nil) {
                %init(CDSBLockHooks);
            }
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            CDLaunchAppIPCCallback,
                                            (__bridge CFStringRef)CDLaunchAppDarwinNotification,
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);
        }

        if (objc_getClass("CARSessionStatus") != Nil) {
            %init(CDCarSessionHooks);
        }

        if (isSpringBoard || isCarPlayApp) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [[CDCarPlayManager sharedManager] startMonitoring];
            });
        }

        // Never hook UIKit text fields inside Preferences.app
        if (isPreferences) {
            return;
        }

        // 6. Client app hooks (Telex Keyboard + 10-inch XL7 landscape)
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
