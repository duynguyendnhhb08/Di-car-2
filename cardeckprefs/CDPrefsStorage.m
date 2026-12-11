#import "CDPrefsStorage.h"
#import <CoreFoundation/CoreFoundation.h>
#import <sys/stat.h>

static NSString *const kCDDomain = @"com.di.cardeck";
static NSString *const kCDPrefsChangedNotif = @"com.di.cardeck/prefsChanged";

@implementation CDPrefsStorage

+ (NSDictionary *)defaults {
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
        @"nightModeActive": @NO,
        @"nightModeAutoSchedule": @YES,
        @"nightModeDimLevel": @(0.35),
        @"nightModeWarmth": @(0.28),
        @"xl7DisplayScale": @(1.08),
        @"forceLandscapeOnCarPlay": @YES
    };
}

+ (NSString *)mirrorPath {
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb"]) {
        return @"/var/jb/var/mobile/Library/Preferences/com.di.cardeck.plist";
    }
    return @"/var/mobile/Library/Preferences/com.di.cardeck.plist";
}

+ (NSDictionary *)loadAll {
    NSMutableDictionary *merged = [[self defaults] mutableCopy];
    NSDictionary *disk = [NSDictionary dictionaryWithContentsOfFile:[self mirrorPath]];
    if ([disk isKindOfClass:[NSDictionary class]]) {
        [merged addEntriesFromDictionary:disk];
    }
    CFArrayRef keys = CFPreferencesCopyKeyList((__bridge CFStringRef)kCDDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (keys) {
        CFDictionaryRef cfDict = CFPreferencesCopyMultiple(keys, (__bridge CFStringRef)kCDDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (cfDict) {
            NSDictionary *nsDict = (__bridge_transfer NSDictionary *)cfDict;
            [merged addEntriesFromDictionary:nsDict];
        }
        CFRelease(keys);
    }
    return merged;
}

+ (id)valueForKey:(NSString *)key defaultValue:(id)fallback {
    NSDictionary *all = [self loadAll];
    return all[key] ?: fallback;
}

+ (void)setValue:(id)value forKey:(NSString *)key {
    if (key.length == 0) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, (__bridge CFStringRef)kCDDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCDDomain);

    NSMutableDictionary *all = [[self loadAll] mutableCopy];
    if (value) all[key] = value;
    else [all removeObjectForKey:key];

    NSArray<NSString *> *paths = @[
        @"/var/mobile/Library/Preferences/com.di.cardeck.plist",
        @"/var/jb/var/mobile/Library/Preferences/com.di.cardeck.plist"
    ];
    for (NSString *path in paths) {
        [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
        [all writeToFile:path atomically:YES];
        chmod(path.UTF8String, 0644);
    }

    [self postDarwinNotification:kCDPrefsChangedNotif];
}

+ (void)resetToDefaults {
    NSDictionary *defs = [self defaults];
    for (NSString *k in defs) {
        CFPreferencesSetAppValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)defs[k], (__bridge CFStringRef)kCDDomain);
    }
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCDDomain);

    NSString *path = [self mirrorPath];
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [defs writeToFile:path atomically:YES];
    chmod(path.UTF8String, 0644);

    [self postDarwinNotification:kCDPrefsChangedNotif];
}

+ (void)postDarwinNotification:(NSString *)name {
    if (name.length == 0) return;
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)name,
                                         NULL,
                                         NULL,
                                         true);
}

@end
