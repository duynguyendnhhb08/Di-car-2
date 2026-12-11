#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *const CDPreferencesDomain;
FOUNDATION_EXPORT NSString *const CDPreferencesChangedNotification;
FOUNDATION_EXPORT NSString *const CDLaunchAppDarwinNotification;
FOUNDATION_EXPORT NSString *const CDToggleKeyboardDarwinNotification;
FOUNDATION_EXPORT NSString *const CDYouTubeSearchDarwinNotification;
FOUNDATION_EXPORT NSString *const CDPreviewWelcomeDarwinNotification;
FOUNDATION_EXPORT NSString *const CDPreviewKeyboardDarwinNotification;
FOUNDATION_EXPORT NSString *const CDActiveSearchQueryKey;

@interface CDPreferences : NSObject

@property (nonatomic, assign, readonly) BOOL enabled;
@property (nonatomic, assign, readonly) BOOL bridgeAllApps;
@property (nonatomic, assign, readonly) BOOL enableYouTubeOptimization;
@property (nonatomic, copy, readonly) NSArray<NSString *> *bridgedBundleIDs;

// Welcome screen (Màn hình chào mừng)
@property (nonatomic, assign, readonly) BOOL welcomeEnabled;
@property (nonatomic, copy, readonly) NSString *welcomeMessage;
@property (nonatomic, copy, readonly) NSString *vehicleSubtitle;
@property (nonatomic, assign, readonly) NSTimeInterval welcomeDuration;

// Vietnamese Telex Keyboard (Bàn phím Tiếng Việt Telex 10")
@property (nonatomic, assign, readonly) BOOL keyboardEnabled;
@property (nonatomic, assign, readonly) BOOL telexEnabled;
@property (nonatomic, assign, readonly) BOOL oneTapToneBarEnabled;
@property (nonatomic, assign, readonly) BOOL youtubeSuggestionsEnabled;
@property (nonatomic, assign, readonly) CGFloat keyboardScale;
@property (nonatomic, copy, readonly) NSArray<NSString *> *youtubePresetSuggestions;

// Quick Menu (Menu Nhanh)
@property (nonatomic, assign, readonly) BOOL quickMenuEnabled;
@property (nonatomic, assign, readonly) BOOL quickMenuOnLeft;
@property (nonatomic, assign, readonly) CGFloat quickMenuOpacity;
@property (nonatomic, assign, readonly) BOOL showMediaControls;
@property (nonatomic, assign, readonly) BOOL showAppSwitcher;
@property (nonatomic, assign, readonly) BOOL showNightModeButton;
@property (nonatomic, copy, readonly) NSArray<NSString *> *pinnedQuickAppIDs;

// Night Driving Mode (Chế độ lái đêm)
@property (nonatomic, assign, readonly) BOOL nightModeActive;
@property (nonatomic, assign, readonly) BOOL nightModeAutoSchedule;
@property (nonatomic, assign, readonly) CGFloat nightModeDimLevel;
@property (nonatomic, assign, readonly) CGFloat nightModeWarmth;

// 10-inch Suzuki XL7 display scaling
@property (nonatomic, assign, readonly) CGFloat xl7DisplayScale;
@property (nonatomic, assign, readonly) BOOL forceLandscapeOnCarPlay;

+ (instancetype)sharedPreferences;
- (void)reload;
- (BOOL)isBundleIDBridged:(NSString *)bundleID;
- (void)setNightModeActiveRuntime:(BOOL)active;
- (void)setPreferenceValue:(id)value forKey:(NSString *)key;
- (void)resetToDefaults;

+ (NSString *)sharedPrefsFilePath;
+ (NSString *)sharedIPCFilePath;
+ (void)writeIPCCommand:(NSDictionary *)payload darwinNotification:(NSString *)notifName;
+ (NSDictionary *)readIPCCommand;

@end
