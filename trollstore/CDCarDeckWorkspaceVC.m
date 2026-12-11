#import "CDCarDeckWorkspaceVC.h"
#import "CDTrollStoreConfig.h"
#import "../src/CDTelexEngine.h"
#import <WebKit/WebKit.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

static UIColor *CDColorFromHex(NSString *hex) {
    NSString *clean = [[hex stringByReplacingOccurrencesOfString:@"#" withString:@""] uppercaseString];
    unsigned int val = 0;
    [[NSScanner scannerWithString:clean] scanHexInt:&val];
    if (clean.length == 6) {
        return [UIColor colorWithRed:((val >> 16) & 0xFF) / 255.0
                               green:((val >> 8) & 0xFF) / 255.0
                                blue:(val & 0xFF) / 255.0
                               alpha:1.0];
    }
    return [UIColor colorWithRed:0.15 green:0.45 blue:0.85 alpha:1.0];
}

@interface CDCarDeckWorkspaceVC () <WKNavigationDelegate, WKUIDelegate>
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIProgressView *loadingBar;

// Night mode passthrough overlay
@property (nonatomic, strong) UIView *nightOverlay;
@property (nonatomic, strong) UIView *nightWarmView;
@property (nonatomic, strong) UIView *nightDimView;

// Quick Menu
@property (nonatomic, strong) UIButton *fabButton;
@property (nonatomic, strong) UIView *quickPanel;
@property (nonatomic, strong) UIButton *nightToggleBtn;
@property (nonatomic, assign) BOOL quickExpanded;

// Portal overlay
@property (nonatomic, strong) UIView *portalOverlay;

// Welcome overlay
@property (nonatomic, strong) UIView *welcomeOverlay;
@property (nonatomic, strong) NSTimer *welcomeTimer;

// 10-inch Vietnamese Telex Keyboard
@property (nonatomic, strong) UIView *keyboardOverlay;
@property (nonatomic, strong) UITextField *kbPreviewField;
@property (nonatomic, strong) UIStackView *kbSuggestionStack;
@property (nonatomic, strong) UIStackView *kbKeysContainer;
@property (nonatomic, assign) BOOL kbUppercase;
@property (nonatomic, assign) BOOL kbNumeric;
@property (nonatomic, assign) BOOL kbTelexOn;
@property (nonatomic, strong) NSTimer *suggestDebounce;
@property (nonatomic, strong) NSURLSessionDataTask *suggestTask;

@property (nonatomic, assign) BOOL hasShownWelcome;
@end

@implementation CDCarDeckWorkspaceVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.04 green:0.06 blue:0.10 alpha:1.0];
    self.kbTelexOn = [CDTrollStoreConfig sharedConfig].telexEnabled;

    [self configureAudioSession];
    [self setupWebView];
    [self setupNightOverlay];
    [self setupQuickMenu];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(onSettingsChanged)
                                                 name:CDTrollSettingsDidChangeNotification
                                               object:nil];

    [self loadURLString:@"https://m.youtube.com"];
    [self refreshNightMode];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.hasShownWelcome) {
        self.hasShownWelcome = YES;
        [self showWelcomeScreenForced:NO];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self.welcomeTimer invalidate];
    [self.suggestDebounce invalidate];
    [self.suggestTask cancel];
}

- (void)configureAudioSession {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *err = nil;
    [session setCategory:AVAudioSessionCategoryPlayback
                    mode:AVAudioSessionModeMoviePlayback
                 options:AVAudioSessionCategoryOptionAllowAirPlay | AVAudioSessionCategoryOptionAllowBluetoothA2DP
                   error:&err];
    [session setActive:YES error:&err];
}

#pragma mark - WebView (YouTube & Web Apps Player)

- (void)setupWebView {
    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.allowsInlineMediaPlayback = YES;
    cfg.allowsPictureInPictureMediaPlayback = YES;
    cfg.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;

    // Helper script for YouTube on 10-inch Suzuki XL7 CarPlay screen
    NSString *js = @"(function(){"
        "if (window.__cdInjected) return; window.__cdInjected = true;"
        "var style = document.createElement('style');"
        "style.innerHTML = 'body { -webkit-tap-highlight-color: rgba(0,180,255,0.25); }';"
        "document.head && document.head.appendChild(style);"
        "setInterval(function(){"
        "  var skip = document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button');"
        "  if (skip) { skip.click(); }"
        "  var closeAd = document.querySelector('.ytp-ad-overlay-close-button');"
        "  if (closeAd) { closeAd.click(); }"
        "}, 1200);"
        "})();";
    WKUserScript *script = [[WKUserScript alloc] initWithSource:js
                                                  injectionTime:WKUserScriptInjectionTimeAtDocumentEnd
                                               forMainFrameOnly:NO];
    [cfg.userContentController addUserScript:script];

    WKWebView *wv = [[WKWebView alloc] initWithFrame:CGRectZero configuration:cfg];
    wv.translatesAutoresizingMaskIntoConstraints = NO;
    wv.navigationDelegate = self;
    wv.UIDelegate = self;
    wv.opaque = NO;
    wv.backgroundColor = [UIColor blackColor];
    wv.scrollView.backgroundColor = [UIColor blackColor];
    wv.customUserAgent = @"Mozilla/5.0 (iPhone; CPU iPhone OS 16_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.5 Mobile/15E148 Safari/604.1";
    [self.view addSubview:wv];
    self.webView = wv;

    UIProgressView *bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.progressTintColor = [UIColor colorWithRed:0.20 green:0.75 blue:1.0 alpha:1.0];
    bar.trackTintColor = [UIColor clearColor];
    bar.hidden = YES;
    [self.view addSubview:bar];
    self.loadingBar = bar;

    [NSLayoutConstraint activateConstraints:@[
        [wv.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [wv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [wv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [wv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [bar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.heightAnchor constraintEqualToConstant:3.0]
    ]];

    // Close preview button only when running in iPhone preview mode
    if (!self.isCarPlayMode) {
        UIButton *exitBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        exitBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [exitBtn setTitle:@"  ✕ Đóng Xem Thử  " forState:UIControlStateNormal];
        exitBtn.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold];
        exitBtn.tintColor = [UIColor whiteColor];
        exitBtn.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.18 alpha:0.88];
        exitBtn.layer.cornerRadius = 14.0;
        [exitBtn addTarget:self action:@selector(dismissPreviewSelf) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:exitBtn];
        [NSLayoutConstraint activateConstraints:@[
            [exitBtn.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8.0],
            [exitBtn.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-12.0],
            [exitBtn.heightAnchor constraintEqualToConstant:32.0]
        ]];
    }
}

- (void)dismissPreviewSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)loadURLString:(NSString *)urlString {
    if (urlString.length == 0) return;
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return;
    [self.webView loadRequest:[NSURLRequest requestWithURL:url]];
}

- (void)searchYouTubeQuery:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    NSString *encoded = [trimmed stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *urlStr = [NSString stringWithFormat:@"https://m.youtube.com/results?search_query=%@", encoded ?: @""];
    [self loadURLString:urlStr];
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    self.loadingBar.hidden = NO;
    [self.loadingBar setProgress:0.35 animated:YES];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [self.loadingBar setProgress:1.0 animated:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.loadingBar.hidden = YES;
        self.loadingBar.progress = 0.0;
    });
}

#pragma mark - Media Controls

- (void)toggleMediaPlayPause {
    [self.webView evaluateJavaScript:
        @"(function(){ var v=document.querySelector('video,audio'); if(v){ if(v.paused) v.play(); else v.pause(); } })();"
                   completionHandler:nil];
}

- (void)mediaNextTrack {
    [self.webView evaluateJavaScript:
        @"(function(){ var n=document.querySelector('.ytp-next-button, a[aria-label*=\"Next\"], button[aria-label*=\"Tiếp\"]'); if(n){ n.click(); } else { var v=document.querySelector('video'); if(v) v.currentTime += 15; } })();"
                   completionHandler:nil];
}

- (void)mediaPreviousTrack {
    [self.webView evaluateJavaScript:
        @"(function(){ var v=document.querySelector('video'); if(v && v.currentTime > 5){ v.currentTime = 0; } else { history.back(); } })();"
                   completionHandler:nil];
}

- (void)toggleVideoFullscreen {
    [self.webView evaluateJavaScript:
        @"(function(){ var v=document.querySelector('video'); if(v){ if(v.webkitEnterFullscreen) v.webkitEnterFullscreen(); } })();"
                   completionHandler:nil];
}

#pragma mark - Night Driving Mode (Chế độ lái đêm)

- (void)setupNightOverlay {
    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.userInteractionEnabled = NO;
    container.hidden = YES;
    container.alpha = 0.0;
    [self.view addSubview:container];

    UIView *warm = [[UIView alloc] init];
    warm.translatesAutoresizingMaskIntoConstraints = NO;
    warm.userInteractionEnabled = NO;
    [container addSubview:warm];

    UIView *dim = [[UIView alloc] init];
    dim.translatesAutoresizingMaskIntoConstraints = NO;
    dim.userInteractionEnabled = NO;
    [container addSubview:dim];

    [NSLayoutConstraint activateConstraints:@[
        [container.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [container.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [container.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [container.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [warm.topAnchor constraintEqualToAnchor:container.topAnchor],
        [warm.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [warm.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [warm.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],

        [dim.topAnchor constraintEqualToAnchor:container.topAnchor],
        [dim.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [dim.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [dim.bottomAnchor constraintEqualToAnchor:container.bottomAnchor]
    ]];

    self.nightOverlay = container;
    self.nightWarmView = warm;
    self.nightDimView = dim;
}

- (void)refreshNightMode {
    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];
    BOOL active = [cfg isNightModeEffectiveNow];
    if (!active) {
        [UIView animateWithDuration:0.25 animations:^{
            self.nightOverlay.alpha = 0.0;
        } completion:^(BOOL finished) {
            if (![cfg isNightModeEffectiveNow]) self.nightOverlay.hidden = YES;
        }];
    } else {
        CGFloat dim = MAX(0.05, MIN(0.70, cfg.nightModeDimLevel));
        CGFloat warmth = MAX(0.0, MIN(0.55, cfg.nightModeWarmth));
        self.nightWarmView.backgroundColor = [UIColor colorWithRed:1.0 green:0.52 blue:0.08 alpha:warmth];
        self.nightDimView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:dim];
        self.nightOverlay.hidden = NO;
        [self.view bringSubviewToFront:self.nightOverlay];
        [UIView animateWithDuration:0.25 animations:^{
            self.nightOverlay.alpha = 1.0;
        }];
    }
    [self updateNightButtonTitle];
}

- (void)toggleNightMode {
    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];
    BOOL next = ![cfg isNightModeEffectiveNow];
    if (!next && cfg.nightModeAutoSchedule) {
        cfg.nightModeAutoSchedule = NO;
    }
    cfg.nightModeActive = next;
    [self refreshNightMode];
}

- (void)updateNightButtonTitle {
    if (!self.nightToggleBtn) return;
    BOOL on = [[CDTrollStoreConfig sharedConfig] isNightModeEffectiveNow];
    [self.nightToggleBtn setTitle:(on ? @"🌙 Đêm: BẬT" : @"🌙 Lái Đêm") forState:UIControlStateNormal];
    self.nightToggleBtn.backgroundColor = on
        ? [UIColor colorWithRed:0.86 green:0.48 blue:0.10 alpha:0.95]
        : [UIColor colorWithWhite:1.0 alpha:0.14];
}

#pragma mark - Quick Menu (Menu Nhanh nổi)

- (void)setupQuickMenu {
    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];

    UIButton *fab = [UIButton buttonWithType:UIButtonTypeSystem];
    fab.translatesAutoresizingMaskIntoConstraints = NO;
    [fab setTitle:@"⚡ Menu" forState:UIControlStateNormal];
    fab.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightHeavy];
    fab.tintColor = [UIColor whiteColor];
    fab.backgroundColor = [UIColor colorWithRed:0.07 green:0.11 blue:0.19 alpha:0.92];
    fab.layer.cornerRadius = 23.0;
    fab.layer.borderWidth = 1.6;
    fab.layer.borderColor = [UIColor colorWithRed:0.25 green:0.72 blue:1.0 alpha:0.85].CGColor;
    [fab addTarget:self action:@selector(toggleQuickPanel) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleFabPan:)];
    [fab addGestureRecognizer:pan];
    [self.view addSubview:fab];
    self.fabButton = fab;

    UIView *panel = [[UIView alloc] init];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    panel.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.14 alpha:0.95];
    panel.layer.cornerRadius = 22.0;
    panel.layer.borderWidth = 1.4;
    panel.layer.borderColor = [UIColor colorWithRed:0.25 green:0.65 blue:1.0 alpha:0.45].CGColor;
    panel.hidden = YES;
    panel.alpha = 0.0;
    [self.view addSubview:panel];
    self.quickPanel = panel;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 9.0;
    [panel addSubview:stack];

    // Header
    UIStackView *hdr = [[UIStackView alloc] init];
    hdr.axis = UILayoutConstraintAxisHorizontal;
    UILabel *lbl = [[UILabel alloc] init];
    lbl.text = @"CarDeck · Menu Nhanh XL7";
    lbl.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightHeavy];
    lbl.textColor = [UIColor colorWithRed:0.45 green:0.82 blue:1.0 alpha:1.0];
    [hdr addArrangedSubview:lbl];

    UIButton *minBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [minBtn setTitle:@"Thu gọn" forState:UIControlStateNormal];
    minBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    minBtn.tintColor = [UIColor colorWithWhite:0.80 alpha:1.0];
    [minBtn addTarget:self action:@selector(toggleQuickPanel) forControlEvents:UIControlEventTouchUpInside];
    [hdr addArrangedSubview:minBtn];
    [stack addArrangedSubview:hdr];

    // Row 1: Media Controls
    UIStackView *mediaRow = [[UIStackView alloc] init];
    mediaRow.axis = UILayoutConstraintAxisHorizontal;
    mediaRow.spacing = 7.0;
    mediaRow.distribution = UIStackViewDistributionFillEqually;
    [mediaRow.heightAnchor constraintEqualToConstant:44.0].active = YES;

    UIButton *prevB = [self makeDockBtn:@"⏮ Lùi" bg:[UIColor colorWithWhite:1.0 alpha:0.13]];
    [prevB addTarget:self action:@selector(mediaPreviousTrack) forControlEvents:UIControlEventTouchUpInside];
    [mediaRow addArrangedSubview:prevB];

    UIButton *playB = [self makeDockBtn:@"⏯ Phát/Dừng" bg:[UIColor colorWithRed:0.12 green:0.48 blue:0.90 alpha:0.95]];
    [playB addTarget:self action:@selector(toggleMediaPlayPause) forControlEvents:UIControlEventTouchUpInside];
    [mediaRow addArrangedSubview:playB];

    UIButton *nextB = [self makeDockBtn:@"Tiếp ⏭" bg:[UIColor colorWithWhite:1.0 alpha:0.13]];
    [nextB addTarget:self action:@selector(mediaNextTrack) forControlEvents:UIControlEventTouchUpInside];
    [mediaRow addArrangedSubview:nextB];

    UIButton *fsB = [self makeDockBtn:@"⛶ Full" bg:[UIColor colorWithWhite:1.0 alpha:0.13]];
    [fsB addTarget:self action:@selector(toggleVideoFullscreen) forControlEvents:UIControlEventTouchUpInside];
    [mediaRow addArrangedSubview:fsB];
    [stack addArrangedSubview:mediaRow];

    // Row 2: Quick App Switcher
    UIStackView *appRow = [[UIStackView alloc] init];
    appRow.axis = UILayoutConstraintAxisHorizontal;
    appRow.spacing = 7.0;
    appRow.distribution = UIStackViewDistributionFillEqually;
    [appRow.heightAnchor constraintEqualToConstant:46.0].active = YES;

    UIButton *ytB = [self makeDockBtn:@"▶ YouTube" bg:[UIColor colorWithRed:0.86 green:0.12 blue:0.15 alpha:0.96]];
    [ytB addTarget:self action:@selector(openYouTubeHome) forControlEvents:UIControlEventTouchUpInside];
    [appRow addArrangedSubview:ytB];

    UIButton *zingB = [self makeDockBtn:@"🎧 Zing MP3" bg:[UIColor colorWithRed:0.46 green:0.22 blue:0.84 alpha:0.95]];
    [zingB addTarget:self action:@selector(openZingMP3) forControlEvents:UIControlEventTouchUpInside];
    [appRow addArrangedSubview:zingB];

    UIButton *portalB = [self makeDockBtn:@"⊞ Mọi App" bg:[UIColor colorWithRed:0.14 green:0.55 blue:0.35 alpha:0.95]];
    [portalB addTarget:self action:@selector(togglePortalOverlay) forControlEvents:UIControlEventTouchUpInside];
    [appRow addArrangedSubview:portalB];
    [stack addArrangedSubview:appRow];

    // Row 3: Telex Keyboard + Night Mode + Reload
    UIStackView *utilRow = [[UIStackView alloc] init];
    utilRow.axis = UILayoutConstraintAxisHorizontal;
    utilRow.spacing = 7.0;
    utilRow.distribution = UIStackViewDistributionFillEqually;
    [utilRow.heightAnchor constraintEqualToConstant:44.0].active = YES;

    UIButton *kbB = [self makeDockBtn:@"⌨ Phím Việt" bg:[UIColor colorWithRed:0.15 green:0.40 blue:0.70 alpha:0.95]];
    [kbB addTarget:self action:@selector(handleQuickKeyboard) forControlEvents:UIControlEventTouchUpInside];
    [utilRow addArrangedSubview:kbB];

    UIButton *nightB = [self makeDockBtn:@"🌙 Lái Đêm" bg:[UIColor colorWithWhite:1.0 alpha:0.14]];
    [nightB addTarget:self action:@selector(toggleNightMode) forControlEvents:UIControlEventTouchUpInside];
    self.nightToggleBtn = nightB;
    [utilRow addArrangedSubview:nightB];

    UIButton *reloadB = [self makeDockBtn:@"↻ Tải lại" bg:[UIColor colorWithWhite:1.0 alpha:0.14]];
    [reloadB addTarget:self action:@selector(reloadCurrentPage) forControlEvents:UIControlEventTouchUpInside];
    [utilRow addArrangedSubview:reloadB];
    [stack addArrangedSubview:utilRow];

    NSLayoutConstraint *fabSide = cfg.quickMenuOnLeft
        ? [fab.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:12.0]
        : [fab.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-12.0];
    NSLayoutConstraint *panelSide = cfg.quickMenuOnLeft
        ? [panel.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:12.0]
        : [panel.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-12.0];

    [NSLayoutConstraint activateConstraints:@[
        fabSide,
        [fab.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-16.0],
        [fab.widthAnchor constraintEqualToConstant:92.0],
        [fab.heightAnchor constraintEqualToConstant:46.0],

        panelSide,
        [panel.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [panel.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor multiplier:0.90],
        [panel.widthAnchor constraintEqualToConstant:410.0],

        [stack.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:12.0],
        [stack.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-12.0],
        [stack.topAnchor constraintEqualToAnchor:panel.topAnchor constant:12.0],
        [stack.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-12.0]
    ]];

    fab.hidden = !cfg.quickMenuEnabled;
    [self updateNightButtonTitle];
}

- (UIButton *)makeDockBtn:(NSString *)title bg:(UIColor *)bg {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.72;
    b.tintColor = [UIColor whiteColor];
    b.backgroundColor = bg;
    b.layer.cornerRadius = 11.0;
    return b;
}

- (void)toggleQuickPanel {
    self.quickExpanded = !self.quickExpanded;
    [self updateNightButtonTitle];
    if (self.quickExpanded) {
        self.quickPanel.hidden = NO;
        [self.view bringSubviewToFront:self.quickPanel];
        [UIView animateWithDuration:0.20 animations:^{
            self.quickPanel.alpha = 1.0;
            self.fabButton.alpha = 0.0;
        } completion:^(BOOL finished) {
            self.fabButton.hidden = YES;
        }];
    } else {
        self.fabButton.hidden = NO;
        [UIView animateWithDuration:0.18 animations:^{
            self.quickPanel.alpha = 0.0;
            self.fabButton.alpha = 1.0;
        } completion:^(BOOL finished) {
            self.quickPanel.hidden = YES;
        }];
    }
}

- (void)handleFabPan:(UIPanGestureRecognizer *)pan {
    UIView *v = pan.view;
    if (!v) return;
    CGPoint t = [pan translationInView:self.view];
    CGPoint c = v.center;
    c.y = MAX(48.0, MIN(self.view.bounds.size.height - 48.0, c.y + t.y));
    v.center = c;
    [pan setTranslation:CGPointZero inView:self.view];
}

- (void)openYouTubeHome {
    if (self.quickExpanded) [self toggleQuickPanel];
    [self loadURLString:@"https://m.youtube.com"];
}

- (void)openZingMP3 {
    if (self.quickExpanded) [self toggleQuickPanel];
    [self loadURLString:@"https://zingmp3.vn"];
}

- (void)reloadCurrentPage {
    if (self.quickExpanded) [self toggleQuickPanel];
    [self.webView reload];
}

- (void)handleQuickKeyboard {
    if (self.quickExpanded) [self toggleQuickPanel];
    [self toggleVietnameseKeyboard];
}

#pragma mark - Web App Portal Overlay

- (void)togglePortalOverlay {
    if (self.quickExpanded) [self toggleQuickPanel];
    if (self.portalOverlay) {
        [self dismissPortalOverlay];
        return;
    }

    UIView *overlay = [[UIView alloc] init];
    overlay.translatesAutoresizingMaskIntoConstraints = NO;
    overlay.backgroundColor = [UIColor colorWithRed:0.04 green:0.06 blue:0.10 alpha:0.96];
    [self.view addSubview:overlay];
    self.portalOverlay = overlay;

    [NSLayoutConstraint activateConstraints:@[
        [overlay.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [overlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [overlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [overlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    UILabel *hdr = [[UILabel alloc] init];
    hdr.translatesAutoresizingMaskIntoConstraints = NO;
    hdr.text = @"CarDeck Portal · Suzuki XL7 10\"";
    hdr.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightHeavy];
    hdr.textColor = [UIColor whiteColor];
    [overlay addSubview:hdr];

    UIButton *closeBtn = [self makeDockBtn:@"✕ Đóng" bg:[UIColor colorWithWhite:1.0 alpha:0.16]];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn addTarget:self action:@selector(dismissPortalOverlay) forControlEvents:UIControlEventTouchUpInside];
    [overlay addSubview:closeBtn];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [overlay addSubview:scroll];

    UIStackView *vStack = [[UIStackView alloc] init];
    vStack.translatesAutoresizingMaskIntoConstraints = NO;
    vStack.axis = UILayoutConstraintAxisVertical;
    vStack.spacing = 12.0;
    [scroll addSubview:vStack];

    NSArray<NSDictionary<NSString *, NSString *> *> *apps = [CDTrollStoreConfig sharedConfig].webApps;
    NSInteger cols = 4;
    for (NSInteger i = 0; i < (NSInteger)apps.count; i += cols) {
        UIStackView *row = [[UIStackView alloc] init];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.spacing = 12.0;
        row.distribution = UIStackViewDistributionFillEqually;
        [row.heightAnchor constraintEqualToConstant:92.0].active = YES;

        for (NSInteger c = 0; c < cols; c++) {
            NSInteger idx = i + c;
            if (idx < (NSInteger)apps.count) {
                NSDictionary *app = apps[idx];
                UIButton *tile = [UIButton buttonWithType:UIButtonTypeSystem];
                tile.backgroundColor = CDColorFromHex(app[@"color"] ?: @"#2563EB");
                tile.layer.cornerRadius = 18.0;
                tile.tintColor = [UIColor whiteColor];
                tile.titleLabel.numberOfLines = 2;
                tile.titleLabel.textAlignment = NSTextAlignmentCenter;
                tile.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
                [tile setTitle:[NSString stringWithFormat:@"%@\n%@", app[@"icon"] ?: @"🌐", app[@"name"] ?: @"App"]
                      forState:UIControlStateNormal];
                tile.accessibilityHint = app[@"url"];
                [tile addTarget:self action:@selector(handlePortalAppTap:) forControlEvents:UIControlEventTouchUpInside];
                [row addArrangedSubview:tile];
            } else {
                UIView *spacer = [[UIView alloc] init];
                [row addArrangedSubview:spacer];
            }
        }
        [vStack addArrangedSubview:row];
    }

    [NSLayoutConstraint activateConstraints:@[
        [hdr.topAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.topAnchor constant:16.0],
        [hdr.leadingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.leadingAnchor constant:20.0],

        [closeBtn.centerYAnchor constraintEqualToAnchor:hdr.centerYAnchor],
        [closeBtn.trailingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.trailingAnchor constant:-20.0],
        [closeBtn.widthAnchor constraintEqualToConstant:92.0],
        [closeBtn.heightAnchor constraintEqualToConstant:38.0],

        [scroll.topAnchor constraintEqualToAnchor:hdr.bottomAnchor constant:18.0],
        [scroll.leadingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.leadingAnchor constant:18.0],
        [scroll.trailingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.trailingAnchor constant:-18.0],
        [scroll.bottomAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.bottomAnchor constant:-16.0],

        [vStack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
        [vStack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor],
        [vStack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor],
        [vStack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
        [vStack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor]
    ]];

    if (self.nightOverlay && !self.nightOverlay.hidden) {
        [self.view bringSubviewToFront:self.nightOverlay];
    }
}

- (void)handlePortalAppTap:(UIButton *)sender {
    NSString *url = sender.accessibilityHint;
    [self dismissPortalOverlay];
    if (url.length > 0) {
        [self loadURLString:url];
    }
}

- (void)dismissPortalOverlay {
    [self.portalOverlay removeFromSuperview];
    self.portalOverlay = nil;
}

#pragma mark - Welcome Screen ("Chào mừng Di đến với xe của bạn")

- (void)showWelcomeScreenForced:(BOOL)forced {
    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];
    if (!forced && !cfg.welcomeEnabled) return;

    [self dismissWelcomeScreenAnimated:NO];

    UIView *overlay = [[UIView alloc] init];
    overlay.translatesAutoresizingMaskIntoConstraints = NO;
    overlay.backgroundColor = [UIColor colorWithRed:0.04 green:0.06 blue:0.11 alpha:0.97];
    [self.view addSubview:overlay];
    self.welcomeOverlay = overlay;

    [NSLayoutConstraint activateConstraints:@[
        [overlay.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [overlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [overlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [overlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    card.layer.cornerRadius = 26.0;
    card.layer.borderWidth = 1.5;
    card.layer.borderColor = [UIColor colorWithRed:0.25 green:0.68 blue:1.0 alpha:0.40].CGColor;
    [overlay addSubview:card];

    UILabel *badge = [[UILabel alloc] init];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.text = @"  SUZUKI XL7 · CARDECK 10\"  ";
    badge.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    badge.textColor = [UIColor colorWithRed:0.45 green:0.84 blue:1.0 alpha:1.0];
    badge.backgroundColor = [UIColor colorWithRed:0.12 green:0.32 blue:0.55 alpha:0.48];
    badge.layer.cornerRadius = 13.0;
    badge.clipsToBounds = YES;
    [card addSubview:badge];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = cfg.welcomeMessage;
    title.font = [UIFont systemFontOfSize:32.0 weight:UIFontWeightHeavy];
    title.textColor = [UIColor whiteColor];
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 2;
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.6;
    [card addSubview:title];

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.locale = [NSLocale localeWithLocaleIdentifier:@"vi_VN"];
    df.dateFormat = @"HH:mm  ·  EEEE, dd/MM/yyyy";
    NSString *clock = [[df stringFromDate:[NSDate date]] capitalizedString];

    UILabel *sub = [[UILabel alloc] init];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = [NSString stringWithFormat:@"%@\n%@", cfg.vehicleSubtitle, clock];
    sub.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    sub.textColor = [UIColor colorWithWhite:0.82 alpha:1.0];
    sub.textAlignment = NSTextAlignmentCenter;
    sub.numberOfLines = 2;
    [card addSubview:sub];

    UILabel *hint = [[UILabel alloc] init];
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    hint.text = @"Chúc bạn lái xe an toàn · Chạm màn hình để vào ngay";
    hint.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    hint.textColor = [UIColor colorWithWhite:0.60 alpha:1.0];
    hint.textAlignment = NSTextAlignmentCenter;
    [card addSubview:hint];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:overlay.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:overlay.centerYAnchor],
        [card.widthAnchor constraintLessThanOrEqualToAnchor:overlay.widthAnchor multiplier:0.88],
        [card.widthAnchor constraintGreaterThanOrEqualToConstant:320.0],

        [badge.topAnchor constraintEqualToAnchor:card.topAnchor constant:22.0],
        [badge.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [badge.heightAnchor constraintEqualToConstant:28.0],

        [title.topAnchor constraintEqualToAnchor:badge.bottomAnchor constant:16.0],
        [title.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:24.0],
        [title.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-24.0],

        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12.0],
        [sub.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [sub.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],

        [hint.topAnchor constraintEqualToAnchor:sub.bottomAnchor constant:18.0],
        [hint.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [hint.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],
        [hint.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-20.0]
    ]];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleWelcomeTap)];
    [overlay addGestureRecognizer:tap];

    overlay.alpha = 0.0;
    card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.35 animations:^{
        overlay.alpha = 1.0;
        card.transform = CGAffineTransformIdentity;
    }];

    self.welcomeTimer = [NSTimer scheduledTimerWithTimeInterval:cfg.welcomeDuration
                                                         target:self
                                                       selector:@selector(handleWelcomeTap)
                                                       userInfo:nil
                                                        repeats:NO];
}

- (void)handleWelcomeTap {
    [self dismissWelcomeScreenAnimated:YES];
}

- (void)dismissWelcomeScreenAnimated:(BOOL)animated {
    [self.welcomeTimer invalidate];
    self.welcomeTimer = nil;
    if (!self.welcomeOverlay) return;
    UIView *v = self.welcomeOverlay;
    self.welcomeOverlay = nil;
    if (!animated) {
        [v removeFromSuperview];
        return;
    }
    [UIView animateWithDuration:0.28 animations:^{
        v.alpha = 0.0;
    } completion:^(BOOL finished) {
        [v removeFromSuperview];
    }];
}

#pragma mark - 10-inch Vietnamese Telex Keyboard + 1-Tap Tone Bar + 1-Tap YouTube Search

- (void)toggleVietnameseKeyboard {
    if (self.keyboardOverlay) {
        [self dismissKeyboardOverlay];
        return;
    }

    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];
    self.kbTelexOn = cfg.telexEnabled;
    self.kbUppercase = NO;
    self.kbNumeric = NO;

    UIView *overlay = [[UIView alloc] init];
    overlay.translatesAutoresizingMaskIntoConstraints = NO;
    overlay.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.38];
    [self.view addSubview:overlay];
    self.keyboardOverlay = overlay;

    [NSLayoutConstraint activateConstraints:@[
        [overlay.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [overlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [overlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [overlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    UIControl *backdrop = [[UIControl alloc] init];
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    [backdrop addTarget:self action:@selector(dismissKeyboardOverlay) forControlEvents:UIControlEventTouchUpInside];
    [overlay addSubview:backdrop];

    UIView *panel = [[UIView alloc] init];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    panel.backgroundColor = [UIColor colorWithRed:0.07 green:0.09 blue:0.13 alpha:0.97];
    panel.layer.cornerRadius = 20.0;
    panel.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    panel.layer.borderWidth = 1.2;
    panel.layer.borderColor = [UIColor colorWithRed:0.25 green:0.55 blue:0.95 alpha:0.35].CGColor;
    [overlay addSubview:panel];

    UIStackView *root = [[UIStackView alloc] init];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 6.0;
    [panel addSubview:root];

    // Row 0: Search bar
    UIStackView *topBar = [[UIStackView alloc] init];
    topBar.axis = UILayoutConstraintAxisHorizontal;
    topBar.spacing = 6.0;
    [topBar.heightAnchor constraintEqualToConstant:42.0].active = YES;

    UITextField *tf = [[UITextField alloc] init];
    tf.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    tf.textColor = [UIColor whiteColor];
    tf.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightSemibold];
    tf.layer.cornerRadius = 11.0;
    tf.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 1)];
    tf.leftViewMode = UITextFieldViewModeAlways;
    tf.userInteractionEnabled = NO;
    tf.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"Gõ Telex Tiếng Việt hoặc chạm gợi ý YouTube..."
            attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.60 alpha:1.0]}];
    self.kbPreviewField = tf;
    [topBar addArrangedSubview:tf];

    UIButton *clearB = [self makeDockBtn:@"Xóa" bg:[UIColor colorWithWhite:1.0 alpha:0.14]];
    [clearB.widthAnchor constraintEqualToConstant:56.0].active = YES;
    [clearB addTarget:self action:@selector(kbClear) forControlEvents:UIControlEventTouchUpInside];
    [topBar addArrangedSubview:clearB];

    UIButton *ytB = [self makeDockBtn:@"▶ YouTube" bg:[UIColor colorWithRed:0.86 green:0.12 blue:0.15 alpha:1.0]];
    [ytB.widthAnchor constraintEqualToConstant:118.0].active = YES;
    [ytB addTarget:self action:@selector(kbSubmit) forControlEvents:UIControlEventTouchUpInside];
    [topBar addArrangedSubview:ytB];

    UIButton *closeB = [self makeDockBtn:@"✕" bg:[UIColor colorWithWhite:1.0 alpha:0.14]];
    [closeB.widthAnchor constraintEqualToConstant:44.0].active = YES;
    [closeB addTarget:self action:@selector(dismissKeyboardOverlay) forControlEvents:UIControlEventTouchUpInside];
    [topBar addArrangedSubview:closeB];
    [root addArrangedSubview:topBar];

    // Row 1: One-tap YouTube suggestions
    if (cfg.youtubeSuggestionsEnabled) {
        UIScrollView *sc = [[UIScrollView alloc] init];
        sc.showsHorizontalScrollIndicator = NO;
        [sc.heightAnchor constraintEqualToConstant:36.0].active = YES;

        UIStackView *chips = [[UIStackView alloc] init];
        chips.translatesAutoresizingMaskIntoConstraints = NO;
        chips.axis = UILayoutConstraintAxisHorizontal;
        chips.spacing = 7.0;
        [sc addSubview:chips];
        [NSLayoutConstraint activateConstraints:@[
            [chips.leadingAnchor constraintEqualToAnchor:sc.leadingAnchor],
            [chips.trailingAnchor constraintEqualToAnchor:sc.trailingAnchor],
            [chips.topAnchor constraintEqualToAnchor:sc.topAnchor],
            [chips.bottomAnchor constraintEqualToAnchor:sc.bottomAnchor],
            [chips.heightAnchor constraintEqualToAnchor:sc.heightAnchor]
        ]];
        self.kbSuggestionStack = chips;
        [self reloadKBSuggestions:cfg.youtubePresets isLive:NO];
        [root addArrangedSubview:sc];
    }

    // Row 2: One-tap Tone Bar + Quick Vietnamese Characters
    if (cfg.oneTapToneBarEnabled) {
        UIStackView *toneRow = [[UIStackView alloc] init];
        toneRow.axis = UILayoutConstraintAxisHorizontal;
        toneRow.spacing = 5.0;
        toneRow.distribution = UIStackViewDistributionFillProportionally;
        [toneRow.heightAnchor constraintEqualToConstant:40.0].active = YES;

        NSArray<NSDictionary *> *tones = @[
            @{@"t": @"Sắc ´",   @"v": @(CDVietnameseToneSac)},
            @{@"t": @"Huyền `", @"v": @(CDVietnameseToneHuyen)},
            @{@"t": @"Hỏi ̉",   @"v": @(CDVietnameseToneHoi)},
            @{@"t": @"Ngã ̃",   @"v": @(CDVietnameseToneNga)},
            @{@"t": @"Nặng .",  @"v": @(CDVietnameseToneNang)},
            @{@"t": @"Xóa dấu", @"v": @(CDVietnameseToneNone)}
        ];
        for (NSDictionary *item in tones) {
            UIButton *b = [self makeDockBtn:item[@"t"] bg:[UIColor colorWithRed:0.14 green:0.42 blue:0.78 alpha:0.92]];
            b.tag = [item[@"v"] integerValue];
            [b addTarget:self action:@selector(kbToneTap:) forControlEvents:UIControlEventTouchUpInside];
            [toneRow addArrangedSubview:b];
        }
        for (NSString *ch in @[@"ă", @"â", @"đ", @"ê", @"ô", @"ơ", @"ư"]) {
            UIButton *b = [self makeDockBtn:ch bg:[UIColor colorWithWhite:1.0 alpha:0.12]];
            b.tintColor = [UIColor colorWithRed:1.0 green:0.86 blue:0.45 alpha:1.0];
            [b addTarget:self action:@selector(kbDirectCharTap:) forControlEvents:UIControlEventTouchUpInside];
            [toneRow addArrangedSubview:b];
        }
        [root addArrangedSubview:toneRow];
    }

    // Rows 3-6: Large QWERTY Telex keys
    UIStackView *keys = [[UIStackView alloc] init];
    keys.axis = UILayoutConstraintAxisVertical;
    keys.spacing = 5.0;
    keys.distribution = UIStackViewDistributionFillEqually;
    [keys.heightAnchor constraintEqualToConstant:196.0].active = YES;
    self.kbKeysContainer = keys;
    [self rebuildKBKeys];
    [root addArrangedSubview:keys];

    [NSLayoutConstraint activateConstraints:@[
        [backdrop.topAnchor constraintEqualToAnchor:overlay.topAnchor],
        [backdrop.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:panel.topAnchor],

        [panel.leadingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.leadingAnchor constant:8.0],
        [panel.trailingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.trailingAnchor constant:-8.0],
        [panel.bottomAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.bottomAnchor],

        [root.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:10.0],
        [root.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-10.0],
        [root.topAnchor constraintEqualToAnchor:panel.topAnchor constant:8.0],
        [root.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-8.0]
    ]];

    if (self.nightOverlay && !self.nightOverlay.hidden) {
        [self.view bringSubviewToFront:self.nightOverlay];
    }
}

- (void)rebuildKBKeys {
    for (UIView *v in self.kbKeysContainer.arrangedSubviews) {
        [self.kbKeysContainer removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    NSArray<NSArray<NSString *> *> *rows = self.kbNumeric ? @[
        @[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9", @"0"],
        @[@"-", @"/", @":", @"(", @")", @"&", @"@", @"\"", @".", @","],
        @[@"#", @"%", @"+", @"=", @"?", @"!", @"'"]
    ] : @[
        @[@"q", @"w", @"e", @"r", @"t", @"y", @"u", @"i", @"o", @"p"],
        @[@"a", @"s", @"d", @"f", @"g", @"h", @"j", @"k", @"l"],
        @[@"z", @"x", @"c", @"v", @"b", @"n", @"m"]
    ];

    for (NSInteger r = 0; r < 2; r++) {
        UIStackView *row = [[UIStackView alloc] init];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.spacing = 5.0;
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSString *k in rows[r]) {
            NSString *lbl = (self.kbUppercase && !self.kbNumeric) ? [k uppercaseString] : k;
            UIButton *b = [self makeKeyBtn:lbl special:NO];
            [b addTarget:self action:@selector(kbKeyTap:) forControlEvents:UIControlEventTouchUpInside];
            [row addArrangedSubview:b];
        }
        [self.kbKeysContainer addArrangedSubview:row];
    }

    UIStackView *row2 = [[UIStackView alloc] init];
    row2.axis = UILayoutConstraintAxisHorizontal;
    row2.spacing = 5.0;
    row2.distribution = UIStackViewDistributionFillEqually;

    UIButton *shift = [self makeKeyBtn:(self.kbUppercase ? @"⬆" : @"⇧") special:YES];
    [shift addTarget:self action:@selector(kbShiftTap) forControlEvents:UIControlEventTouchUpInside];
    [row2 addArrangedSubview:shift];

    for (NSString *k in rows[2]) {
        NSString *lbl = (self.kbUppercase && !self.kbNumeric) ? [k uppercaseString] : k;
        UIButton *b = [self makeKeyBtn:lbl special:NO];
        [b addTarget:self action:@selector(kbKeyTap:) forControlEvents:UIControlEventTouchUpInside];
        [row2 addArrangedSubview:b];
    }

    UIButton *bk = [self makeKeyBtn:@"⌫" special:YES];
    bk.backgroundColor = [UIColor colorWithRed:0.55 green:0.18 blue:0.22 alpha:0.90];
    [bk addTarget:self action:@selector(kbBackspaceTap) forControlEvents:UIControlEventTouchUpInside];
    [row2 addArrangedSubview:bk];
    [self.kbKeysContainer addArrangedSubview:row2];

    UIStackView *row3 = [[UIStackView alloc] init];
    row3.axis = UILayoutConstraintAxisHorizontal;
    row3.spacing = 5.0;

    UIButton *mode = [self makeKeyBtn:(self.kbNumeric ? @"ABC" : @"123") special:YES];
    [mode.widthAnchor constraintEqualToConstant:72.0].active = YES;
    [mode addTarget:self action:@selector(kbModeTap) forControlEvents:UIControlEventTouchUpInside];
    [row3 addArrangedSubview:mode];

    UIButton *telex = [self makeKeyBtn:(self.kbTelexOn ? @"Telex: BẬT" : @"Telex: TẮT") special:YES];
    telex.backgroundColor = self.kbTelexOn
        ? [UIColor colorWithRed:0.10 green:0.58 blue:0.35 alpha:0.95]
        : [UIColor colorWithWhite:1.0 alpha:0.18];
    [telex.widthAnchor constraintEqualToConstant:106.0].active = YES;
    [telex addTarget:self action:@selector(kbTelexTap) forControlEvents:UIControlEventTouchUpInside];
    [row3 addArrangedSubview:telex];

    UIButton *space = [self makeKeyBtn:@"Khoảng trắng · Tiếng Việt" special:NO];
    [space addTarget:self action:@selector(kbSpaceTap) forControlEvents:UIControlEventTouchUpInside];
    [row3 addArrangedSubview:space];

    UIButton *go = [self makeKeyBtn:@"Tìm ↵" special:YES];
    go.backgroundColor = [UIColor colorWithRed:0.16 green:0.52 blue:0.95 alpha:1.0];
    [go.widthAnchor constraintEqualToConstant:92.0].active = YES;
    [go addTarget:self action:@selector(kbSubmit) forControlEvents:UIControlEventTouchUpInside];
    [row3 addArrangedSubview:go];

    [self.kbKeysContainer addArrangedSubview:row3];
}

- (UIButton *)makeKeyBtn:(NSString *)title special:(BOOL)special {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:(special ? 15.0 : 19.0) weight:UIFontWeightBold];
    b.tintColor = [UIColor whiteColor];
    b.backgroundColor = special
        ? [UIColor colorWithWhite:1.0 alpha:0.18]
        : [UIColor colorWithRed:0.18 green:0.21 blue:0.27 alpha:1.0];
    b.layer.cornerRadius = 9.0;
    return b;
}

- (void)reloadKBSuggestions:(NSArray<NSString *> *)list isLive:(BOOL)isLive {
    if (!self.kbSuggestionStack) return;
    for (UIView *v in self.kbSuggestionStack.arrangedSubviews) {
        [self.kbSuggestionStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    for (NSString *text in list) {
        if (![text isKindOfClass:[NSString class]] || text.length == 0) continue;
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        [chip setTitle:[NSString stringWithFormat:@"  %@ %@  ", (isLive ? @"🔍" : @"🔥"), text] forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        chip.tintColor = [UIColor whiteColor];
        chip.backgroundColor = isLive
            ? [UIColor colorWithRed:0.16 green:0.30 blue:0.48 alpha:0.95]
            : [UIColor colorWithRed:0.24 green:0.14 blue:0.18 alpha:0.95];
        chip.layer.cornerRadius = 16.0;
        chip.accessibilityHint = text;
        [chip addTarget:self action:@selector(kbChipTap:) forControlEvents:UIControlEventTouchUpInside];
        [self.kbSuggestionStack addArrangedSubview:chip];
    }
}

- (void)scheduleLiveSuggest:(NSString *)q {
    [self.suggestDebounce invalidate];
    self.suggestDebounce = nil;
    NSString *trimmed = [q stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length < 2) {
        [self reloadKBSuggestions:[CDTrollStoreConfig sharedConfig].youtubePresets isLive:NO];
        return;
    }
    self.suggestDebounce = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(fetchLiveSuggest:) userInfo:trimmed repeats:NO];
}

- (void)fetchLiveSuggest:(NSTimer *)t {
    NSString *q = t.userInfo;
    if (q.length < 2) return;
    [self.suggestTask cancel];
    NSString *enc = [q stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://suggestqueries.google.com/complete/search?client=firefox&ds=yt&hl=vi&q=%@", enc ?: @""]];
    if (!url) return;
    __weak typeof(self) ws = self;
    self.suggestTask = [[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err || data.length == 0) return;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([json isKindOfClass:[NSArray class]] && ((NSArray *)json).count >= 2 && [json[1] isKindOfClass:[NSArray class]]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [ws reloadKBSuggestions:json[1] isLive:YES];
            });
        }
    }];
    [self.suggestTask resume];
}

- (void)kbUpdateText:(NSString *)text {
    self.kbPreviewField.text = text;
    [self scheduleLiveSuggest:text];
}

- (void)kbKeyTap:(UIButton *)s {
    NSString *k = [s titleForState:UIControlStateNormal];
    NSString *cur = self.kbPreviewField.text ?: @"";
    NSString *next = (self.kbTelexOn && !self.kbNumeric)
        ? [CDTelexEngine processKey:k onFullText:cur]
        : [cur stringByAppendingString:k ?: @""];
    [self kbUpdateText:next];
    if (self.kbUppercase) { self.kbUppercase = NO; [self rebuildKBKeys]; }
}

- (void)kbDirectCharTap:(UIButton *)s {
    NSString *ch = [s titleForState:UIControlStateNormal];
    if (self.kbUppercase) {
        ch = [ch uppercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
        self.kbUppercase = NO;
        [self rebuildKBKeys];
    }
    [self kbUpdateText:[(self.kbPreviewField.text ?: @"") stringByAppendingString:ch ?: @""]];
}

- (void)kbToneTap:(UIButton *)s {
    NSString *updated = [CDTelexEngine applyTone:(CDVietnameseTone)s.tag toFullText:(self.kbPreviewField.text ?: @"")];
    [self kbUpdateText:updated];
}

- (void)kbSpaceTap { [self kbUpdateText:[(self.kbPreviewField.text ?: @"") stringByAppendingString:@" "]]; }
- (void)kbClear { [self kbUpdateText:@""]; }
- (void)kbShiftTap { self.kbUppercase = !self.kbUppercase; [self rebuildKBKeys]; }
- (void)kbModeTap { self.kbNumeric = !self.kbNumeric; [self rebuildKBKeys]; }
- (void)kbTelexTap { self.kbTelexOn = !self.kbTelexOn; [self rebuildKBKeys]; }

- (void)kbBackspaceTap {
    NSString *cur = self.kbPreviewField.text ?: @"";
    if (cur.length == 0) return;
    NSRange r = [cur rangeOfComposedCharacterSequenceAtIndex:(cur.length - 1)];
    [self kbUpdateText:[cur substringToIndex:r.location]];
}

- (void)kbChipTap:(UIButton *)s {
    NSString *q = s.accessibilityHint;
    if (q.length == 0) return;
    [self dismissKeyboardOverlay];
    [self searchYouTubeQuery:q];
}

- (void)kbSubmit {
    NSString *q = [self.kbPreviewField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [self dismissKeyboardOverlay];
    if (q.length > 0) {
        [self searchYouTubeQuery:q];
    }
}

- (void)dismissKeyboardOverlay {
    [self.suggestDebounce invalidate];
    self.suggestDebounce = nil;
    [self.suggestTask cancel];
    self.suggestTask = nil;
    [self.keyboardOverlay removeFromSuperview];
    self.keyboardOverlay = nil;
}

- (void)onSettingsChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshNightMode];
        self.fabButton.hidden = ![CDTrollStoreConfig sharedConfig].quickMenuEnabled || self.quickExpanded;
    });
}

@end
