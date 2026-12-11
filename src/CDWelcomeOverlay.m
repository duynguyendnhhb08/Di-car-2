#import "CDWelcomeOverlay.h"
#import "CDPreferences.h"
#import <QuartzCore/QuartzCore.h>

@interface CDWelcomeOverlay ()
@property (nonatomic, strong) UIWindow *overlayWindow;
@property (nonatomic, strong) NSTimer *dismissTimer;
@property (nonatomic, assign) BOOL isShowing;
@end

@implementation CDWelcomeOverlay

+ (instancetype)sharedOverlay {
    static CDWelcomeOverlay *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDWelcomeOverlay alloc] init];
    });
    return instance;
}

- (void)showOnWindowScene:(UIWindowScene *)windowScene {
    if (![CDPreferences sharedPreferences].enabled || ![CDPreferences sharedPreferences].welcomeEnabled) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!windowScene) return;
        [self dismissAnimated:NO];
        UIWindow *win = [[UIWindow alloc] initWithWindowScene:windowScene];
        [self presentInWindow:win];
    });
}

- (void)showOnScreen:(UIScreen *)screen {
    if (![CDPreferences sharedPreferences].enabled || ![CDPreferences sharedPreferences].welcomeEnabled) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!screen) return;
        [self dismissAnimated:NO];
        UIWindow *win = [[UIWindow alloc] initWithFrame:screen.bounds];
        if ([win respondsToSelector:@selector(setScreen:)]) {
            win.screen = screen;
        }
        [self presentInWindow:win];
    });
}

- (void)presentInWindow:(UIWindow *)win {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    self.overlayWindow = win;
    self.isShowing = YES;

    win.windowLevel = UIWindowLevelAlert + 80.0;
    win.backgroundColor = [UIColor clearColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor colorWithRed:0.04 green:0.06 blue:0.10 alpha:0.96];
    win.rootViewController = vc;

    CGRect bounds = win.bounds;
    if (CGRectIsEmpty(bounds)) {
        bounds = CGRectMake(0, 0, 1280, 720);
    }

    // Automotive radial/linear gradient backdrop
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = bounds;
    grad.colors = @[
        (id)[UIColor colorWithRed:0.04 green:0.08 blue:0.16 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.02 green:0.04 blue:0.08 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.08 green:0.03 blue:0.06 alpha:1.0].CGColor
    ];
    grad.startPoint = CGPointMake(0.0, 0.0);
    grad.endPoint = CGPointMake(1.0, 1.0);
    [vc.view.layer insertSublayer:grad atIndex:0];

    // Center hero card optimized for 10-inch horizontal Suzuki XL7 screen
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    card.layer.cornerRadius = 28.0;
    card.layer.borderWidth = 1.5;
    card.layer.borderColor = [UIColor colorWithRed:0.25 green:0.65 blue:1.0 alpha:0.35].CGColor;
    [vc.view addSubview:card];

    // Top badge pill: SUZUKI XL7 · CARDECK
    UILabel *badge = [[UILabel alloc] init];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.text = @"  SUZUKI XL7  ·  CARDECK 10\"  ";
    badge.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    badge.textColor = [UIColor colorWithRed:0.45 green:0.82 blue:1.0 alpha:1.0];
    badge.backgroundColor = [UIColor colorWithRed:0.12 green:0.32 blue:0.55 alpha:0.45];
    badge.layer.cornerRadius = 14.0;
    badge.clipsToBounds = YES;
    badge.textAlignment = NSTextAlignmentCenter;
    [card addSubview:badge];

    // Main greeting: "Chào mừng Di đến với xe của bạn"
    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.text = prefs.welcomeMessage;
    titleLabel.font = [UIFont systemFontOfSize:34.0 weight:UIFontWeightHeavy];
    titleLabel.textColor = [UIColor whiteColor];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.numberOfLines = 2;
    titleLabel.adjustsFontSizeToFitWidth = YES;
    titleLabel.minimumScaleFactor = 0.65;
    [card addSubview:titleLabel];

    // Subtitle + live Vietnamese clock
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.locale = [NSLocale localeWithLocaleIdentifier:@"vi_VN"];
    df.dateFormat = @"HH:mm  ·  EEEE, dd/MM/yyyy";
    NSString *clockStr = [[df stringFromDate:[NSDate date]] capitalizedString];

    UILabel *subLabel = [[UILabel alloc] init];
    subLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subLabel.text = [NSString stringWithFormat:@"%@\n%@", prefs.vehicleSubtitle, clockStr];
    subLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightMedium];
    subLabel.textColor = [UIColor colorWithWhite:0.82 alpha:1.0];
    subLabel.textAlignment = NSTextAlignmentCenter;
    subLabel.numberOfLines = 2;
    [card addSubview:subLabel];

    // Animated progress bar
    UIView *barTrack = [[UIView alloc] init];
    barTrack.translatesAutoresizingMaskIntoConstraints = NO;
    barTrack.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    barTrack.layer.cornerRadius = 3.0;
    barTrack.clipsToBounds = YES;
    [card addSubview:barTrack];

    UIView *barFill = [[UIView alloc] init];
    barFill.translatesAutoresizingMaskIntoConstraints = NO;
    barFill.backgroundColor = [UIColor colorWithRed:0.20 green:0.75 blue:1.0 alpha:1.0];
    barFill.layer.cornerRadius = 3.0;
    [barTrack addSubview:barFill];

    UILabel *hintLabel = [[UILabel alloc] init];
    hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
    hintLabel.text = @"Chúc bạn lái xe an toàn · Chạm màn hình để bắt đầu ngay";
    hintLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightRegular];
    hintLabel.textColor = [UIColor colorWithWhite:0.60 alpha:1.0];
    hintLabel.textAlignment = NSTextAlignmentCenter;
    [card addSubview:hintLabel];

    NSLayoutConstraint *fillWidth = [barFill.widthAnchor constraintEqualToConstant:0.0];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [card.widthAnchor constraintLessThanOrEqualToAnchor:vc.view.widthAnchor multiplier:0.86],
        [card.widthAnchor constraintGreaterThanOrEqualToConstant:460.0],

        [badge.topAnchor constraintEqualToAnchor:card.topAnchor constant:26.0],
        [badge.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [badge.heightAnchor constraintEqualToConstant:30.0],

        [titleLabel.topAnchor constraintEqualToAnchor:badge.bottomAnchor constant:20.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:32.0],
        [titleLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-32.0],

        [subLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:14.0],
        [subLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:28.0],
        [subLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-28.0],

        [barTrack.topAnchor constraintEqualToAnchor:subLabel.bottomAnchor constant:22.0],
        [barTrack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:48.0],
        [barTrack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-48.0],
        [barTrack.heightAnchor constraintEqualToConstant:6.0],

        [barFill.leadingAnchor constraintEqualToAnchor:barTrack.leadingAnchor],
        [barFill.topAnchor constraintEqualToAnchor:barTrack.topAnchor],
        [barFill.bottomAnchor constraintEqualToAnchor:barTrack.bottomAnchor],
        fillWidth,

        [hintLabel.topAnchor constraintEqualToAnchor:barTrack.bottomAnchor constant:16.0],
        [hintLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:24.0],
        [hintLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-24.0],
        [hintLabel.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-24.0]
    ]];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTapDismiss)];
    [vc.view addGestureRecognizer:tap];

    win.alpha = 0.0;
    card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    win.hidden = NO;
    [win makeKeyAndVisible];
    [vc.view layoutIfNeeded];

    NSTimeInterval duration = MAX(2.0, MIN(12.0, prefs.welcomeDuration));

    [UIView animateWithDuration:0.45
                          delay:0.0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.4
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        win.alpha = 1.0;
        card.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        CGFloat fullWidth = barTrack.bounds.size.width;
        fillWidth.constant = fullWidth;
        [UIView animateWithDuration:(duration - 0.5) delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
            [barTrack layoutIfNeeded];
        } completion:nil];
    }];

    self.dismissTimer = [NSTimer scheduledTimerWithTimeInterval:duration
                                                         target:self
                                                       selector:@selector(handleTimerDismiss)
                                                       userInfo:nil
                                                        repeats:NO];
}

- (void)handleTapDismiss {
    [self dismissAnimated:YES];
}

- (void)handleTimerDismiss {
    [self dismissAnimated:YES];
}

- (void)dismissAnimated:(BOOL)animated {
    [self.dismissTimer invalidate];
    self.dismissTimer = nil;

    if (!self.overlayWindow) {
        self.isShowing = NO;
        return;
    }

    UIWindow *win = self.overlayWindow;
    self.overlayWindow = nil;
    self.isShowing = NO;

    if (!animated) {
        win.hidden = YES;
        win.rootViewController = nil;
        return;
    }

    [UIView animateWithDuration:0.35 animations:^{
        win.alpha = 0.0;
    } completion:^(BOOL finished) {
        win.hidden = YES;
        win.rootViewController = nil;
    }];
}

@end
