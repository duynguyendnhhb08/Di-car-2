#import "CDQuickMenuView.h"
#import "CDPreferences.h"
#import "CDNightModeOverlay.h"
#import <dlfcn.h>

// MediaRemote command constants (iOS 15-16)
typedef uint32_t CDMRCommand;
static const CDMRCommand kCDMRTogglePlayPause = 2;
static const CDMRCommand kCDMRNextTrack = 4;
static const CDMRCommand kCDMRPreviousTrack = 5;

typedef Boolean (*CDMRSendCommandFn)(CDMRCommand command, CFDictionaryRef options);
typedef void (*CDMRGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^completion)(CFDictionaryRef information));

static CDMRSendCommandFn gMRSendCommand = NULL;
static CDMRGetNowPlayingInfoFn gMRGetNowPlayingInfo = NULL;

static void CDLoadMediaRemoteIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        void *handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
        if (handle) {
            gMRSendCommand = (CDMRSendCommandFn)dlsym(handle, "MRMediaRemoteSendCommand");
            gMRGetNowPlayingInfo = (CDMRGetNowPlayingInfoFn)dlsym(handle, "MRMediaRemoteGetNowPlayingInfo");
        }
    });
}

@interface CDQuickMenuWindow : UIWindow
@property (nonatomic, weak) UIView *interactiveContainer;
@end

@implementation CDQuickMenuWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (!hit || hit == self || hit == self.rootViewController.view) {
        return nil; // Pass through touches outside the Quick Menu dock!
    }
    return hit;
}
@end

@interface CDQuickMenuView ()
@property (nonatomic, strong) CDQuickMenuWindow *menuWindow;
@property (nonatomic, strong) UIView *dockContainer;
@property (nonatomic, strong) UIButton *fabButton;
@property (nonatomic, strong) UIView *expandedPanel;
@property (nonatomic, strong) UILabel *nowPlayingLabel;
@property (nonatomic, strong) UIButton *nightButton;
@property (nonatomic, strong) NSTimer *nowPlayingTimer;
@property (nonatomic, assign) BOOL isExpanded;
@property (nonatomic, assign) BOOL isAttached;
@end

@implementation CDQuickMenuView

+ (instancetype)sharedMenu {
    static CDQuickMenuView *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDQuickMenuView alloc] init];
    });
    return instance;
}

- (void)attachToWindowScene:(UIWindowScene *)windowScene {
    if (![CDPreferences sharedPreferences].enabled || ![CDPreferences sharedPreferences].quickMenuEnabled) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!windowScene) return;
        [self detach];
        CDQuickMenuWindow *win = [[CDQuickMenuWindow alloc] initWithWindowScene:windowScene];
        [self setupMenuInWindow:win];
    });
}

- (void)attachToScreen:(UIScreen *)screen {
    if (![CDPreferences sharedPreferences].enabled || ![CDPreferences sharedPreferences].quickMenuEnabled) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!screen) return;
        [self detach];
        CDQuickMenuWindow *win = [[CDQuickMenuWindow alloc] initWithFrame:screen.bounds];
        if ([win respondsToSelector:@selector(setScreen:)]) {
            win.screen = screen;
        }
        [self setupMenuInWindow:win];
    });
}

- (void)setupMenuInWindow:(CDQuickMenuWindow *)win {
    CDLoadMediaRemoteIfNeeded();
    CDPreferences *prefs = [CDPreferences sharedPreferences];

    win.windowLevel = UIWindowLevelAlert + 40.0;
    win.backgroundColor = [UIColor clearColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor clearColor];
    win.rootViewController = vc;

    self.menuWindow = win;
    self.isAttached = YES;
    self.isExpanded = NO;

    // Floating CarDeck trigger pill (draggable vertically along edge)
    UIButton *fab = [UIButton buttonWithType:UIButtonTypeSystem];
    fab.translatesAutoresizingMaskIntoConstraints = NO;
    [fab setTitle:@"⚡ Menu" forState:UIControlStateNormal];
    fab.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightHeavy];
    fab.tintColor = [UIColor whiteColor];
    fab.backgroundColor = [UIColor colorWithRed:0.08 green:0.12 blue:0.20 alpha:prefs.quickMenuOpacity];
    fab.layer.cornerRadius = 24.0;
    fab.layer.borderWidth = 1.6;
    fab.layer.borderColor = [UIColor colorWithRed:0.25 green:0.70 blue:1.0 alpha:0.80].CGColor;
    fab.layer.shadowColor = [UIColor blackColor].CGColor;
    fab.layer.shadowOpacity = 0.45;
    fab.layer.shadowRadius = 8.0;
    fab.layer.shadowOffset = CGSizeMake(0, 3);
    [fab addTarget:self action:@selector(toggleExpanded) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleFabPan:)];
    [fab addGestureRecognizer:pan];
    [vc.view addSubview:fab];
    self.fabButton = fab;

    // Expanded Quick Menu Panel (Media + App Switcher + Telex Keyboard + Night Mode)
    UIView *panel = [[UIView alloc] init];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    panel.backgroundColor = [UIColor colorWithRed:0.07 green:0.09 blue:0.14 alpha:prefs.quickMenuOpacity];
    panel.layer.cornerRadius = 22.0;
    panel.layer.borderWidth = 1.4;
    panel.layer.borderColor = [UIColor colorWithRed:0.25 green:0.65 blue:1.0 alpha:0.45].CGColor;
    panel.hidden = YES;
    panel.alpha = 0.0;
    [vc.view addSubview:panel];
    self.expandedPanel = panel;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10.0;
    [panel addSubview:stack];

    // Header row
    UIStackView *hdr = [[UIStackView alloc] init];
    hdr.axis = UILayoutConstraintAxisHorizontal;
    hdr.alignment = UIStackViewAlignmentCenter;

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = @"CarDeck · Menu Nhanh XL7";
    titleLbl.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightHeavy];
    titleLbl.textColor = [UIColor colorWithRed:0.45 green:0.82 blue:1.0 alpha:1.0];
    [hdr addArrangedSubview:titleLbl];

    UIButton *hideBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [hideBtn setTitle:@"Thu gọn" forState:UIControlStateNormal];
    hideBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    hideBtn.tintColor = [UIColor colorWithWhite:0.80 alpha:1.0];
    [hideBtn addTarget:self action:@selector(toggleExpanded) forControlEvents:UIControlEventTouchUpInside];
    [hdr addArrangedSubview:hideBtn];
    [stack addArrangedSubview:hdr];

    // Section 1: Media Controls
    if (prefs.showMediaControls) {
        UILabel *np = [[UILabel alloc] init];
        np.text = @"♪ Chưa phát nhạc / video";
        np.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
        np.textColor = [UIColor colorWithWhite:0.88 alpha:1.0];
        np.lineBreakMode = NSLineBreakByTruncatingTail;
        self.nowPlayingLabel = np;
        [stack addArrangedSubview:np];

        UIStackView *mediaRow = [[UIStackView alloc] init];
        mediaRow.axis = UILayoutConstraintAxisHorizontal;
        mediaRow.spacing = 8.0;
        mediaRow.distribution = UIStackViewDistributionFillEqually;
        [mediaRow.heightAnchor constraintEqualToConstant:46.0].active = YES;

        UIButton *prevBtn = [self makeDockButton:@"⏮ Trước" bg:[UIColor colorWithWhite:1.0 alpha:0.12]];
        [prevBtn addTarget:self action:@selector(handleMediaPrev) forControlEvents:UIControlEventTouchUpInside];
        [mediaRow addArrangedSubview:prevBtn];

        UIButton *playBtn = [self makeDockButton:@"⏯ Phát / Dừng" bg:[UIColor colorWithRed:0.12 green:0.48 blue:0.90 alpha:0.95]];
        [playBtn addTarget:self action:@selector(handleMediaPlayPause) forControlEvents:UIControlEventTouchUpInside];
        [mediaRow addArrangedSubview:playBtn];

        UIButton *nextBtn = [self makeDockButton:@"Tiếp ⏭" bg:[UIColor colorWithWhite:1.0 alpha:0.12]];
        [nextBtn addTarget:self action:@selector(handleMediaNext) forControlEvents:UIControlEventTouchUpInside];
        [mediaRow addArrangedSubview:nextBtn];

        [stack addArrangedSubview:mediaRow];
    }

    // Section 2: Quick App Switcher (YouTube, Maps, Music, All Apps Portal)
    if (prefs.showAppSwitcher) {
        UIStackView *appRow = [[UIStackView alloc] init];
        appRow.axis = UILayoutConstraintAxisHorizontal;
        appRow.spacing = 8.0;
        appRow.distribution = UIStackViewDistributionFillEqually;
        [appRow.heightAnchor constraintEqualToConstant:48.0].active = YES;

        UIButton *ytBtn = [self makeDockButton:@"▶ YouTube" bg:[UIColor colorWithRed:0.84 green:0.12 blue:0.15 alpha:0.96]];
        ytBtn.accessibilityHint = @"com.google.ios.youtube";
        [ytBtn addTarget:self action:@selector(handleAppShortcut:) forControlEvents:UIControlEventTouchUpInside];
        [appRow addArrangedSubview:ytBtn];

        UIButton *mapsBtn = [self makeDockButton:@"🗺 Bản Đồ" bg:[UIColor colorWithRed:0.12 green:0.56 blue:0.32 alpha:0.95]];
        mapsBtn.accessibilityHint = @"com.google.Maps";
        [mapsBtn addTarget:self action:@selector(handleAppShortcut:) forControlEvents:UIControlEventTouchUpInside];
        [appRow addArrangedSubview:mapsBtn];

        UIButton *portalBtn = [self makeDockButton:@"⊞ Mọi App" bg:[UIColor colorWithRed:0.42 green:0.26 blue:0.78 alpha:0.95]];
        [portalBtn addTarget:self action:@selector(handleOpenPortal) forControlEvents:UIControlEventTouchUpInside];
        [appRow addArrangedSubview:portalBtn];

        [stack addArrangedSubview:appRow];
    }

    // Section 3: Telex Vietnamese Keyboard + Night Driving Mode + CarPlay Home
    UIStackView *utilRow = [[UIStackView alloc] init];
    utilRow.axis = UILayoutConstraintAxisHorizontal;
    utilRow.spacing = 8.0;
    utilRow.distribution = UIStackViewDistributionFillEqually;
    [utilRow.heightAnchor constraintEqualToConstant:46.0].active = YES;

    UIButton *kbBtn = [self makeDockButton:@"⌨ Phím Việt" bg:[UIColor colorWithRed:0.16 green:0.40 blue:0.65 alpha:0.95]];
    [kbBtn addTarget:self action:@selector(handleOpenKeyboard) forControlEvents:UIControlEventTouchUpInside];
    [utilRow addArrangedSubview:kbBtn];

    if (prefs.showNightModeButton) {
        UIButton *nightBtn = [self makeDockButton:@"🌙 Lái Đêm" bg:[UIColor colorWithWhite:1.0 alpha:0.14]];
        [nightBtn addTarget:self action:@selector(handleToggleNightMode) forControlEvents:UIControlEventTouchUpInside];
        self.nightButton = nightBtn;
        [utilRow addArrangedSubview:nightBtn];
    }

    UIButton *homeBtn = [self makeDockButton:@"⌂ Home" bg:[UIColor colorWithWhite:1.0 alpha:0.14]];
    [homeBtn addTarget:self action:@selector(handleHome) forControlEvents:UIControlEventTouchUpInside];
    [utilRow addArrangedSubview:homeBtn];

    [stack addArrangedSubview:utilRow];

    NSLayoutConstraint *fabSide = prefs.quickMenuOnLeft
        ? [fab.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor constant:14.0]
        : [fab.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-14.0];

    NSLayoutConstraint *panelSide = prefs.quickMenuOnLeft
        ? [panel.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor constant:14.0]
        : [panel.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-14.0];

    [NSLayoutConstraint activateConstraints:@[
        fabSide,
        [fab.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor constant:-20.0],
        [fab.widthAnchor constraintEqualToConstant:94.0],
        [fab.heightAnchor constraintEqualToConstant:48.0],

        panelSide,
        [panel.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [panel.widthAnchor constraintEqualToConstant:430.0],

        [stack.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:14.0],
        [stack.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14.0],
        [stack.topAnchor constraintEqualToAnchor:panel.topAnchor constant:12.0],
        [stack.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-12.0]
    ]];

    win.hidden = NO;
    [self updateNightButtonState];
    [self refreshNowPlaying];

    self.nowPlayingTimer = [NSTimer scheduledTimerWithTimeInterval:3.5
                                                            target:self
                                                          selector:@selector(refreshNowPlaying)
                                                          userInfo:nil
                                                           repeats:YES];
}

- (UIButton *)makeDockButton:(NSString *)title bg:(UIColor *)bg {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.75;
    b.tintColor = [UIColor whiteColor];
    b.backgroundColor = bg;
    b.layer.cornerRadius = 12.0;
    return b;
}

- (void)updateNightButtonState {
    if (!self.nightButton) return;
    BOOL nightOn = [CDNightModeOverlay sharedOverlay].isActive;
    [self.nightButton setTitle:(nightOn ? @"🌙 Đêm: BẬT" : @"🌙 Lái Đêm") forState:UIControlStateNormal];
    self.nightButton.backgroundColor = nightOn
        ? [UIColor colorWithRed:0.85 green:0.48 blue:0.10 alpha:0.95]
        : [UIColor colorWithWhite:1.0 alpha:0.14];
}

- (void)refreshNowPlaying {
    if (!self.nowPlayingLabel || !gMRGetNowPlayingInfo) return;
    gMRGetNowPlayingInfo(dispatch_get_main_queue(), ^(CFDictionaryRef info) {
        if (!info) return;
        NSDictionary *dict = (__bridge NSDictionary *)info;
        NSString *title = dict[@"kMRMediaRemoteNowPlayingInfoTitle"];
        NSString *artist = dict[@"kMRMediaRemoteNowPlayingInfoArtist"];
        if (title.length > 0) {
            self.nowPlayingLabel.text = artist.length > 0
                ? [NSString stringWithFormat:@"♪ %@ — %@", title, artist]
                : [NSString stringWithFormat:@"♪ %@", title];
        } else {
            self.nowPlayingLabel.text = @"♪ Chưa phát nhạc / video";
        }
    });
}

- (void)toggleExpanded {
    self.isExpanded = !self.isExpanded;
    [self updateNightButtonState];
    [self refreshNowPlaying];

    if (self.isExpanded) {
        self.expandedPanel.hidden = NO;
        self.expandedPanel.transform = CGAffineTransformMakeScale(0.92, 0.92);
        [UIView animateWithDuration:0.22 animations:^{
            self.expandedPanel.alpha = 1.0;
            self.expandedPanel.transform = CGAffineTransformIdentity;
            self.fabButton.alpha = 0.0;
        } completion:^(BOOL finished) {
            self.fabButton.hidden = YES;
        }];
    } else {
        self.fabButton.hidden = NO;
        [UIView animateWithDuration:0.20 animations:^{
            self.expandedPanel.alpha = 0.0;
            self.fabButton.alpha = 1.0;
        } completion:^(BOOL finished) {
            self.expandedPanel.hidden = YES;
        }];
    }
}

- (void)handleFabPan:(UIPanGestureRecognizer *)pan {
    UIView *view = pan.view;
    UIView *parent = view.superview;
    if (!view || !parent) return;
    CGPoint t = [pan translationInView:parent];
    CGPoint center = view.center;
    center.y = MAX(44.0, MIN(parent.bounds.size.height - 44.0, center.y + t.y));
    view.center = center;
    [pan setTranslation:CGPointZero inView:parent];
}

- (void)handleMediaPrev {
    if (gMRSendCommand) gMRSendCommand(kCDMRPreviousTrack, NULL);
}

- (void)handleMediaPlayPause {
    if (gMRSendCommand) gMRSendCommand(kCDMRTogglePlayPause, NULL);
}

- (void)handleMediaNext {
    if (gMRSendCommand) gMRSendCommand(kCDMRNextTrack, NULL);
}

- (void)handleAppShortcut:(UIButton *)sender {
    NSString *bid = sender.accessibilityHint;
    if (self.isExpanded) [self toggleExpanded];
    if ([self.delegate respondsToSelector:@selector(quickMenuDidRequestAppLaunch:)]) {
        [self.delegate quickMenuDidRequestAppLaunch:bid];
    }
}

- (void)handleOpenPortal {
    if (self.isExpanded) [self toggleExpanded];
    if ([self.delegate respondsToSelector:@selector(quickMenuDidRequestPortal)]) {
        [self.delegate quickMenuDidRequestPortal];
    }
}

- (void)handleOpenKeyboard {
    if (self.isExpanded) [self toggleExpanded];
    if ([self.delegate respondsToSelector:@selector(quickMenuDidRequestKeyboard)]) {
        [self.delegate quickMenuDidRequestKeyboard];
    }
}

- (void)handleToggleNightMode {
    if ([self.delegate respondsToSelector:@selector(quickMenuDidToggleNightMode)]) {
        [self.delegate quickMenuDidToggleNightMode];
    } else {
        [[CDNightModeOverlay sharedOverlay] toggleNightMode];
    }
    [self updateNightButtonState];
}

- (void)handleHome {
    if (self.isExpanded) [self toggleExpanded];
    if ([self.delegate respondsToSelector:@selector(quickMenuDidRequestHome)]) {
        [self.delegate quickMenuDidRequestHome];
    }
}

- (void)refreshConfiguration {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateNightButtonState];
        if (!self.menuWindow) return;
        CDPreferences *prefs = [CDPreferences sharedPreferences];
        self.menuWindow.hidden = !(prefs.enabled && prefs.quickMenuEnabled);
    });
}

- (void)detach {
    [self.nowPlayingTimer invalidate];
    self.nowPlayingTimer = nil;
    if (self.menuWindow) {
        self.menuWindow.hidden = YES;
        self.menuWindow.rootViewController = nil;
        self.menuWindow = nil;
    }
    self.fabButton = nil;
    self.expandedPanel = nil;
    self.nowPlayingLabel = nil;
    self.nightButton = nil;
    self.isAttached = NO;
    self.isExpanded = NO;
}

@end
