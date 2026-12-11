#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *const CDTrollSettingsDidChangeNotification;

@interface CDTrollStoreConfig : NSObject

@property (nonatomic, assign) BOOL welcomeEnabled;
@property (nonatomic, copy) NSString *welcomeMessage;
@property (nonatomic, copy) NSString *vehicleSubtitle;
@property (nonatomic, assign) NSTimeInterval welcomeDuration;

@property (nonatomic, assign) BOOL telexEnabled;
@property (nonatomic, assign) BOOL oneTapToneBarEnabled;
@property (nonatomic, assign) BOOL youtubeSuggestionsEnabled;
@property (nonatomic, assign) BOOL skipYouTubeAdsHelper;
@property (nonatomic, copy) NSArray<NSString *> *youtubePresets;

@property (nonatomic, assign) BOOL quickMenuEnabled;
@property (nonatomic, assign) BOOL quickMenuOnLeft;

@property (nonatomic, assign) BOOL nightModeActive;
@property (nonatomic, assign) BOOL nightModeAutoSchedule;
@property (nonatomic, assign) CGFloat nightModeDimLevel;
@property (nonatomic, assign) CGFloat nightModeWarmth;

@property (nonatomic, copy) NSArray<NSDictionary<NSString *, NSString *> *> *webApps;

+ (instancetype)sharedConfig;
- (BOOL)isNightModeEffectiveNow;
- (void)resetToDefaults;

@end
