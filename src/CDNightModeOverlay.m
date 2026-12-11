#import "CDNightModeOverlay.h"
#import "CDPreferences.h"

@interface CDPassthroughWindow : UIWindow
@end

@implementation CDPassthroughWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil; // Pass 100% of touches straight through to CarPlay / apps
}
@end

@interface CDNightModeOverlay ()
@property (nonatomic, strong) CDPassthroughWindow *dimWindow;
@property (nonatomic, strong) UIView *warmFilterView;
@property (nonatomic, strong) UIView *darkDimView;
@property (nonatomic, assign) BOOL isActive;
@end

@implementation CDNightModeOverlay

+ (instancetype)sharedOverlay {
    static CDNightModeOverlay *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDNightModeOverlay alloc] init];
    });
    return instance;
}

- (BOOL)isWithinNightSchedule {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSInteger hour = [cal component:NSCalendarUnitHour fromDate:[NSDate date]];
    return (hour >= 18 || hour < 6);
}

- (BOOL)shouldBeEnabled {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    if (!prefs.enabled) return NO;
    if (prefs.nightModeActive) return YES;
    if (prefs.nightModeAutoSchedule && [self isWithinNightSchedule]) return YES;
    return NO;
}

- (void)attachToWindowScene:(UIWindowScene *)windowScene {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!windowScene) return;
        [self detach];
        CDPassthroughWindow *win = [[CDPassthroughWindow alloc] initWithWindowScene:windowScene];
        [self setupWindow:win];
    });
}

- (void)attachToScreen:(UIScreen *)screen {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!screen) return;
        [self detach];
        CDPassthroughWindow *win = [[CDPassthroughWindow alloc] initWithFrame:screen.bounds];
        if ([win respondsToSelector:@selector(setScreen:)]) {
            win.screen = screen;
        }
        [self setupWindow:win];
    });
}

- (void)setupWindow:(CDPassthroughWindow *)win {
    win.windowLevel = UIWindowLevelAlert + 20.0;
    win.userInteractionEnabled = NO;
    win.backgroundColor = [UIColor clearColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor clearColor];
    vc.view.userInteractionEnabled = NO;

    UIView *warm = [[UIView alloc] initWithFrame:vc.view.bounds];
    warm.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    warm.userInteractionEnabled = NO;
    [vc.view addSubview:warm];

    UIView *dark = [[UIView alloc] initWithFrame:vc.view.bounds];
    dark.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dark.userInteractionEnabled = NO;
    [vc.view addSubview:dark];

    win.rootViewController = vc;
    self.dimWindow = win;
    self.warmFilterView = warm;
    self.darkDimView = dark;

    [self refreshAppearance];
}

- (void)refreshAppearance {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.dimWindow) return;
        CDPreferences *prefs = [CDPreferences sharedPreferences];
        BOOL active = [self shouldBeEnabled];
        self.isActive = active;

        if (!active) {
            [UIView animateWithDuration:0.25 animations:^{
                self.dimWindow.alpha = 0.0;
            } completion:^(BOOL finished) {
                if (!self.isActive) {
                    self.dimWindow.hidden = YES;
                }
            }];
            return;
        }

        CGFloat dim = MAX(0.05, MIN(0.70, prefs.nightModeDimLevel));
        CGFloat warmth = MAX(0.0, MIN(0.55, prefs.nightModeWarmth));

        // Warm amber filter cuts harsh blue light on the 10-inch Suzuki XL7 display
        self.warmFilterView.backgroundColor = [UIColor colorWithRed:1.0 green:0.52 blue:0.08 alpha:warmth];
        self.darkDimView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:dim];

        self.dimWindow.hidden = NO;
        [UIView animateWithDuration:0.25 animations:^{
            self.dimWindow.alpha = 1.0;
        }];
    });
}

- (void)toggleNightMode {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    BOOL next = !self.isActive;
    // If auto-schedule forced it on and user taps off, disable auto-schedule for this session or toggle pref
    if (!next && prefs.nightModeAutoSchedule && [self isWithinNightSchedule]) {
        [prefs setPreferenceValue:@NO forKey:@"nightModeAutoSchedule"];
    }
    [prefs setNightModeActiveRuntime:next];
    [self refreshAppearance];
}

- (void)detach {
    if (self.dimWindow) {
        self.dimWindow.hidden = YES;
        self.dimWindow.rootViewController = nil;
        self.dimWindow = nil;
    }
    self.warmFilterView = nil;
    self.darkDimView = nil;
    self.isActive = NO;
}

@end
