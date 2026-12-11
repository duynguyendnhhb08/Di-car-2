#import "CDTrollStoreConfig.h"

NSString *const CDTrollSettingsDidChangeNotification = @"CDTrollSettingsDidChangeNotification";

@implementation CDTrollStoreConfig

+ (instancetype)sharedConfig {
    static CDTrollStoreConfig *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDTrollStoreConfig alloc] init];
    });
    return instance;
}

- (NSUserDefaults *)ud {
    return [NSUserDefaults standardUserDefaults];
}

- (NSDictionary *)defaults {
    return @{
        @"welcomeEnabled": @YES,
        @"welcomeMessage": @"Chào mừng Di đến với xe của bạn",
        @"vehicleSubtitle": @"Suzuki XL7 · CarDeck 10\" (TrollStore)",
        @"welcomeDuration": @(4.5),

        @"telexEnabled": @YES,
        @"oneTapToneBarEnabled": @YES,
        @"youtubeSuggestionsEnabled": @YES,
        @"skipYouTubeAdsHelper": @YES,
        @"youtubePresets": @[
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

        @"nightModeActive": @NO,
        @"nightModeAutoSchedule": @YES,
        @"nightModeDimLevel": @(0.35),
        @"nightModeWarmth": @(0.28),

        @"webApps": @[
            @{@"name": @"YouTube",       @"url": @"https://m.youtube.com",        @"icon": @"▶", @"color": @"#DB1F26"},
            @{@"name": @"YouTube Music", @"url": @"https://music.youtube.com",    @"icon": @"🎵", @"color": @"#FF2D55"},
            @{@"name": @"Zing MP3",      @"url": @"https://zingmp3.vn",           @"icon": @"🎧", @"color": @"#7C3AED"},
            @{@"name": @"VTV Go",        @"url": @"https://vtvgo.vn",             @"icon": @"📺", @"color": @"#0284C7"},
            @{@"name": @"TikTok",        @"url": @"https://www.tiktok.com",       @"icon": @"🎬", @"color": @"#18181B"},
            @{@"name": @"Bản Đồ",        @"url": @"https://maps.google.com",      @"icon": @"🗺", @"color": @"#16A34A"},
            @{@"name": @"VnExpress",     @"url": @"https://vnexpress.net",        @"icon": @"📰", @"color": @"#991B1B"},
            @{@"name": @"Google",        @"url": @"https://www.google.com",       @"icon": @"🌐", @"color": @"#2563EB"}
        ]
    };
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [[self ud] registerDefaults:[self defaults]];
    }
    return self;
}

- (void)notifyChange {
    [[self ud] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:CDTrollSettingsDidChangeNotification object:nil];
}

- (void)resetToDefaults {
    NSDictionary *defs = [self defaults];
    for (NSString *k in defs) {
        [[self ud] removeObjectForKey:k];
    }
    [[self ud] registerDefaults:defs];
    [self notifyChange];
}

- (BOOL)isNightModeEffectiveNow {
    if (self.nightModeActive) return YES;
    if (self.nightModeAutoSchedule) {
        NSInteger hour = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:[NSDate date]];
        return (hour >= 18 || hour < 6);
    }
    return NO;
}

#pragma mark - Accessors

- (BOOL)welcomeEnabled { return [[self ud] boolForKey:@"welcomeEnabled"]; }
- (void)setWelcomeEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"welcomeEnabled"]; [self notifyChange]; }

- (NSString *)welcomeMessage {
    NSString *s = [[self ud] stringForKey:@"welcomeMessage"];
    return s.length > 0 ? s : @"Chào mừng Di đến với xe của bạn";
}
- (void)setWelcomeMessage:(NSString *)v { [[self ud] setObject:v forKey:@"welcomeMessage"]; [self notifyChange]; }

- (NSString *)vehicleSubtitle {
    NSString *s = [[self ud] stringForKey:@"vehicleSubtitle"];
    return s.length > 0 ? s : @"Suzuki XL7 · CarDeck 10\" (TrollStore)";
}
- (void)setVehicleSubtitle:(NSString *)v { [[self ud] setObject:v forKey:@"vehicleSubtitle"]; [self notifyChange]; }

- (NSTimeInterval)welcomeDuration {
    double d = [[self ud] doubleForKey:@"welcomeDuration"];
    return (d >= 2.0 && d <= 12.0) ? d : 4.5;
}
- (void)setWelcomeDuration:(NSTimeInterval)v { [[self ud] setDouble:v forKey:@"welcomeDuration"]; [self notifyChange]; }

- (BOOL)telexEnabled { return [[self ud] boolForKey:@"telexEnabled"]; }
- (void)setTelexEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"telexEnabled"]; [self notifyChange]; }

- (BOOL)oneTapToneBarEnabled { return [[self ud] boolForKey:@"oneTapToneBarEnabled"]; }
- (void)setOneTapToneBarEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"oneTapToneBarEnabled"]; [self notifyChange]; }

- (BOOL)youtubeSuggestionsEnabled { return [[self ud] boolForKey:@"youtubeSuggestionsEnabled"]; }
- (void)setYoutubeSuggestionsEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"youtubeSuggestionsEnabled"]; [self notifyChange]; }

- (BOOL)skipYouTubeAdsHelper { return [[self ud] boolForKey:@"skipYouTubeAdsHelper"]; }
- (void)setSkipYouTubeAdsHelper:(BOOL)v { [[self ud] setBool:v forKey:@"skipYouTubeAdsHelper"]; [self notifyChange]; }

- (NSArray<NSString *> *)youtubePresets {
    NSArray *arr = [[self ud] arrayForKey:@"youtubePresets"];
    return [arr isKindOfClass:[NSArray class]] ? arr : [self defaults][@"youtubePresets"];
}
- (void)setYoutubePresets:(NSArray<NSString *> *)v { [[self ud] setObject:v forKey:@"youtubePresets"]; [self notifyChange]; }

- (BOOL)quickMenuEnabled { return [[self ud] boolForKey:@"quickMenuEnabled"]; }
- (void)setQuickMenuEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"quickMenuEnabled"]; [self notifyChange]; }

- (BOOL)quickMenuOnLeft { return [[self ud] boolForKey:@"quickMenuOnLeft"]; }
- (void)setQuickMenuOnLeft:(BOOL)v { [[self ud] setBool:v forKey:@"quickMenuOnLeft"]; [self notifyChange]; }

- (BOOL)nightModeActive { return [[self ud] boolForKey:@"nightModeActive"]; }
- (void)setNightModeActive:(BOOL)v { [[self ud] setBool:v forKey:@"nightModeActive"]; [self notifyChange]; }

- (BOOL)nightModeAutoSchedule { return [[self ud] boolForKey:@"nightModeAutoSchedule"]; }
- (void)setNightModeAutoSchedule:(BOOL)v { [[self ud] setBool:v forKey:@"nightModeAutoSchedule"]; [self notifyChange]; }

- (CGFloat)nightModeDimLevel { return (CGFloat)[[self ud] doubleForKey:@"nightModeDimLevel"]; }
- (void)setNightModeDimLevel:(CGFloat)v { [[self ud] setDouble:v forKey:@"nightModeDimLevel"]; [self notifyChange]; }

- (CGFloat)nightModeWarmth { return (CGFloat)[[self ud] doubleForKey:@"nightModeWarmth"]; }
- (void)setNightModeWarmth:(CGFloat)v { [[self ud] setDouble:v forKey:@"nightModeWarmth"]; [self notifyChange]; }

- (NSArray<NSDictionary<NSString *, NSString *> *> *)webApps {
    NSArray *arr = [[self ud] arrayForKey:@"webApps"];
    return [arr isKindOfClass:[NSArray class]] ? arr : [self defaults][@"webApps"];
}
- (void)setWebApps:(NSArray<NSDictionary<NSString *, NSString *> *> *)v { [[self ud] setObject:v forKey:@"webApps"]; [self notifyChange]; }

@end
