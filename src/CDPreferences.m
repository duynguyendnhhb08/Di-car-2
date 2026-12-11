#import "CDPreferences.h"
#import <CoreFoundation/CoreFoundation.h>
#import <sys/stat.h>

NSString *const CDPreferencesDomain = @"com.di.cardeck";
NSString *const CDPreferencesChangedNotification = @"com.di.cardeck/prefsChanged";
NSString *const CDLaunchAppDarwinNotification = @"com.di.cardeck/launchApp";
NSString *const CDToggleKeyboardDarwinNotification = @"com.di.cardeck/toggleKeyboard";
NSString *const CDYouTubeSearchDarwinNotification = @"com.di.cardeck/youtubeSearch";
NSString *const CDPreviewWelcomeDarwinNotification = @"com.di.cardeck/previewWelcome";
NSString *const CDPreviewKeyboardDarwinNotification = @"com.di.cardeck/previewKeyboard";
NSString *const CDActiveSearchQueryKey = @"query";

static void CDPrefsDarwinCallback(CFNotificationCenterRef center,
                                  void *observer,
                                  CFStringRef name,
                                  const void *object,
                                  CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CDPreferences sharedPreferences] reload];
        [[NSNotificationCenter defaultCenter] postNotificationName:CDPreferencesChangedNotification object:nil];
    });
}

@interface CDPreferences ()
@property (nonatomic, strong) NSMutableDictionary *values;
@end

@implementation CDPreferences

+ (instancetype)sharedPreferences {
    static CDPreferences *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDPreferences alloc] init];
    });
    return instance;
}

+ (NSString *)sharedPrefsFilePath {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *rootlessPath = @"/var/jb/var/mobile/Library/Preferences/com.di.cardeck.plist";
    NSString *standardPath = @"/var/mobile/Library/Preferences/com.di.cardeck.plist";
    if ([fm fileExistsAtPath:@"/var/jb"]) {
        return rootlessPath;
    }
    return standardPath;
}

+ (NSString *)sharedIPCFilePath {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:@"/var/jb/tmp"]) {
        return @"/var/jb/tmp/com.di.cardeck.ipc.plist";
    }
    return @"/tmp/com.di.cardeck.ipc.plist";
}

+ (void)writeIPCCommand:(NSDictionary *)payload darwinNotification:(NSString *)notifName {
    if (!payload) return;
    NSString *path = [self sharedIPCFilePath];
    [payload writeToFile:path atomically:YES];
    chmod(path.UTF8String, 0666);
    if (notifName.length > 0) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)notifName,
                                             NULL,
                                             NULL,
                                             true);
    }
}

+ (NSDictionary *)readIPCCommand {
    NSString *path = [self sharedIPCFilePath];
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : nil;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _values = [NSMutableDictionary dictionary];
        [self reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge const void *)self,
                                        CDPrefsDarwinCallback,
                                        (__bridge CFStringRef)CDPreferencesChangedNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    }
    return self;
}

- (NSDictionary *)defaultValues {
    return @{
        @"enabled": @YES,
        @"bridgeAllApps": @YES,
        @"enableYouTubeOptimization": @YES,
        @"bridgedBundleIDs": @[
            @"com.google.ios.youtube",
            @"com.google.ios.youtubemusic",
            @"com.apple.mobilesafari",
            @"com.google.Maps",
            @"vn.com.vng.zingmp3",
            @"com.spotify.client",
            @"vn.com.vng.zalo",
            @"com.zhiliaoapp.musically",
            @"com.netflix.Netflix"
        ],
        @"welcomeEnabled": @YES,
        @"welcomeMessage": @"Chào mừng Di đến với xe của bạn",
        @"vehicleSubtitle": @"Suzuki XL7 · Màn hình CarPlay 10 inch",
        @"welcomeDuration": @(4.5),

        @"keyboardEnabled": @YES,
        @"telexEnabled": @YES,
        @"oneTapToneBarEnabled": @YES,
        @"youtubeSuggestionsEnabled": @YES,
        @"keyboardScale": @(1.15),
        @"youtubePresetSuggestions": @[
            @"Nhạc Remix Lái Xe",
            @"Bolero Không Quảng Cáo",
            @"Nhạc Trẻ Hay Nhất 2026",
            @"Lofi Chill Lái Xe Đêm",
            @"Tin Tức Thời Sự Hôm Nay",
            @"Nonstop Vinahouse",
            @"Nhạc Trịnh Công Sơn",
            @"Hoạt Hình Thiếu Nhi",
            @"Podcast Kiến Thức",
            @"Karaoke Nhạc Sống"
        ],

        @"quickMenuEnabled": @YES,
        @"quickMenuOnLeft": @YES,
        @"quickMenuOpacity": @(0.92),
        @"showMediaControls": @YES,
        @"showAppSwitcher": @YES,
        @"showNightModeButton": @YES,
        @"pinnedQuickAppIDs": @[
            @"com.google.ios.youtube",
            @"com.google.Maps",
            @"com.spotify.client",
            @"vn.com.vng.zingmp3",
            @"com.apple.mobilesafari"
        ],

        @"nightModeActive": @NO,
        @"nightModeAutoSchedule": @YES,
        @"nightModeDimLevel": @(0.35),
        @"nightModeWarmth": @(0.28),

        @"xl7DisplayScale": @(1.08),
        @"forceLandscapeOnCarPlay": @YES
    };
}

- (void)reload {
    NSMutableDictionary *merged = [[self defaultValues] mutableCopy];

    // 1. Read from rootless / standard file mirror (reliable across sandboxes)
    NSArray<NSString *> *paths = @[
        @"/var/mobile/Library/Preferences/com.di.cardeck.plist",
        @"/var/jb/var/mobile/Library/Preferences/com.di.cardeck.plist"
    ];
    for (NSString *path in paths) {
        NSDictionary *diskDict = [NSDictionary dictionaryWithContentsOfFile:path];
        if ([diskDict isKindOfClass:[NSDictionary class]]) {
            [merged addEntriesFromDictionary:diskDict];
        }
    }

    // 2. Overlay live CFPreferences (written by Preferences.app / PSListController)
    CFArrayRef keyList = CFPreferencesCopyKeyList((__bridge CFStringRef)CDPreferencesDomain,
                                                  kCFPreferencesCurrentUser,
                                                  kCFPreferencesAnyHost);
    if (keyList) {
        CFDictionaryRef cfDict = CFPreferencesCopyMultiple(keyList,
                                                           (__bridge CFStringRef)CDPreferencesDomain,
                                                           kCFPreferencesCurrentUser,
                                                           kCFPreferencesAnyHost);
        if (cfDict) {
            NSDictionary *nsDict = (__bridge_transfer NSDictionary *)cfDict;
            [merged addEntriesFromDictionary:nsDict];
        }
        CFRelease(keyList);
    }

    @synchronized (self) {
        self.values = merged;
    }
}

- (id)objectForKey:(NSString *)key {
    @synchronized (self) {
        return self.values[key];
    }
}

- (BOOL)boolForKey:(NSString *)key defaultValue:(BOOL)fallback {
    id val = [self objectForKey:key];
    if ([val respondsToSelector:@selector(boolValue)]) {
        return [val boolValue];
    }
    return fallback;
}

- (double)doubleForKey:(NSString *)key defaultValue:(double)fallback {
    id val = [self objectForKey:key];
    if ([val respondsToSelector:@selector(doubleValue)]) {
        return [val doubleValue];
    }
    return fallback;
}

- (NSString *)stringForKey:(NSString *)key defaultValue:(NSString *)fallback {
    id val = [self objectForKey:key];
    if ([val isKindOfClass:[NSString class]] && ((NSString *)val).length > 0) {
        return val;
    }
    return fallback;
}

- (NSArray<NSString *> *)arrayForKey:(NSString *)key defaultValue:(NSArray<NSString *> *)fallback {
    id val = [self objectForKey:key];
    if ([val isKindOfClass:[NSArray class]]) {
        return val;
    }
    return fallback;
}

- (void)setPreferenceValue:(id)value forKey:(NSString *)key {
    if (!key) return;
    @synchronized (self) {
        if (value) {
            self.values[key] = value;
        } else {
            [self.values removeObjectForKey:key];
        }
    }
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)CDPreferencesDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)CDPreferencesDomain);

    NSString *mirrorPath = [[self class] sharedPrefsFilePath];
    NSString *dir = [mirrorPath stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    @synchronized (self) {
        [self.values writeToFile:mirrorPath atomically:YES];
    }
    chmod(mirrorPath.UTF8String, 0644);

    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)CDPreferencesChangedNotification,
                                         NULL,
                                         NULL,
                                         true);
}

- (void)setNightModeActiveRuntime:(BOOL)active {
    [self setPreferenceValue:@(active) forKey:@"nightModeActive"];
}

- (void)resetToDefaults {
    NSDictionary *defaults = [self defaultValues];
    for (NSString *key in defaults) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)defaults[key],
                                 (__bridge CFStringRef)CDPreferencesDomain);
    }
    CFPreferencesAppSynchronize((__bridge CFStringRef)CDPreferencesDomain);

    NSString *mirrorPath = [[self class] sharedPrefsFilePath];
    [defaults writeToFile:mirrorPath atomically:YES];
    chmod(mirrorPath.UTF8String, 0644);

    [self reload];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)CDPreferencesChangedNotification,
                                         NULL,
                                         NULL,
                                         true);
}

- (BOOL)isBundleIDBridged:(NSString *)bundleID {
    if (bundleID.length == 0) return NO;
    if (!self.enabled) return NO;
    if (self.bridgeAllApps) {
        // Expose YouTube & all user apps, while keeping core hidden system daemons out
        if ([bundleID isEqualToString:@"com.google.ios.youtube"] ||
            [bundleID isEqualToString:@"com.google.ios.youtubemusic"]) {
            return YES;
        }
        NSArray<NSString *> *list = self.bridgedBundleIDs;
        if ([list containsObject:bundleID]) {
            return YES;
        }
        // Allow non-Apple third-party apps and Safari automatically when bridgeAllApps is enabled
        if (![bundleID hasPrefix:@"com.apple."] ||
            [bundleID isEqualToString:@"com.apple.mobilesafari"] ||
            [bundleID isEqualToString:@"com.apple.tv"] ||
            [bundleID isEqualToString:@"com.apple.Music"] ||
            [bundleID isEqualToString:@"com.apple.Maps"]) {
            return YES;
        }
        return NO;
    }
    return [self.bridgedBundleIDs containsObject:bundleID];
}

#pragma mark - Typed Getters

- (BOOL)enabled { return [self boolForKey:@"enabled" defaultValue:YES]; }
- (BOOL)bridgeAllApps { return [self boolForKey:@"bridgeAllApps" defaultValue:YES]; }
- (BOOL)enableYouTubeOptimization { return [self boolForKey:@"enableYouTubeOptimization" defaultValue:YES]; }
- (NSArray<NSString *> *)bridgedBundleIDs { return [self arrayForKey:@"bridgedBundleIDs" defaultValue:@[@"com.google.ios.youtube"]]; }

- (BOOL)welcomeEnabled { return [self boolForKey:@"welcomeEnabled" defaultValue:YES]; }
- (NSString *)welcomeMessage { return [self stringForKey:@"welcomeMessage" defaultValue:@"Chào mừng Di đến với xe của bạn"]; }
- (NSString *)vehicleSubtitle { return [self stringForKey:@"vehicleSubtitle" defaultValue:@"Suzuki XL7 · Màn hình CarPlay 10 inch"]; }
- (NSTimeInterval)welcomeDuration { return [self doubleForKey:@"welcomeDuration" defaultValue:4.5]; }

- (BOOL)keyboardEnabled { return [self boolForKey:@"keyboardEnabled" defaultValue:YES]; }
- (BOOL)telexEnabled { return [self boolForKey:@"telexEnabled" defaultValue:YES]; }
- (BOOL)oneTapToneBarEnabled { return [self boolForKey:@"oneTapToneBarEnabled" defaultValue:YES]; }
- (BOOL)youtubeSuggestionsEnabled { return [self boolForKey:@"youtubeSuggestionsEnabled" defaultValue:YES]; }
- (CGFloat)keyboardScale { return (CGFloat)[self doubleForKey:@"keyboardScale" defaultValue:1.15]; }
- (NSArray<NSString *> *)youtubePresetSuggestions {
    return [self arrayForKey:@"youtubePresetSuggestions" defaultValue:@[
        @"Nhạc Remix Lái Xe",
        @"Bolero Không Quảng Cáo",
        @"Nhạc Trẻ Hay Nhất 2026",
        @"Lofi Chill Lái Xe Đêm",
        @"Tin Tức Thời Sự Hôm Nay"
    ]];
}

- (BOOL)quickMenuEnabled { return [self boolForKey:@"quickMenuEnabled" defaultValue:YES]; }
- (BOOL)quickMenuOnLeft { return [self boolForKey:@"quickMenuOnLeft" defaultValue:YES]; }
- (CGFloat)quickMenuOpacity { return (CGFloat)[self doubleForKey:@"quickMenuOpacity" defaultValue:0.92]; }
- (BOOL)showMediaControls { return [self boolForKey:@"showMediaControls" defaultValue:YES]; }
- (BOOL)showAppSwitcher { return [self boolForKey:@"showAppSwitcher" defaultValue:YES]; }
- (BOOL)showNightModeButton { return [self boolForKey:@"showNightModeButton" defaultValue:YES]; }
- (NSArray<NSString *> *)pinnedQuickAppIDs {
    return [self arrayForKey:@"pinnedQuickAppIDs" defaultValue:@[
        @"com.google.ios.youtube",
        @"com.google.Maps",
        @"com.spotify.client",
        @"vn.com.vng.zingmp3",
        @"com.apple.mobilesafari"
    ]];
}

- (BOOL)nightModeActive { return [self boolForKey:@"nightModeActive" defaultValue:NO]; }
- (BOOL)nightModeAutoSchedule { return [self boolForKey:@"nightModeAutoSchedule" defaultValue:YES]; }
- (CGFloat)nightModeDimLevel { return (CGFloat)[self doubleForKey:@"nightModeDimLevel" defaultValue:0.35]; }
- (CGFloat)nightModeWarmth { return (CGFloat)[self doubleForKey:@"nightModeWarmth" defaultValue:0.28]; }

- (CGFloat)xl7DisplayScale { return (CGFloat)[self doubleForKey:@"xl7DisplayScale" defaultValue:1.08]; }
- (BOOL)forceLandscapeOnCarPlay { return [self boolForKey:@"forceLandscapeOnCarPlay" defaultValue:YES]; }

@end
