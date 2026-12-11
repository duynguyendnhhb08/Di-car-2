#import "CDCarPlayPortal.h"
#import "CDPreferences.h"
#import <dlfcn.h>

@interface LSApplicationProxy : NSObject
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *bundleIdentifier;
@property (nonatomic, readonly) NSString *applicationType;
- (NSString *)localizedName;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allInstalledApplications;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options;
@end

@interface UIImage (CDPrivateIcon)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier format:(int)format scale:(CGFloat)scale;
@end

@interface CDPortalAppCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@end

@implementation CDPortalAppCell
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
        self.contentView.layer.cornerRadius = 18.0;
        self.contentView.layer.borderWidth = 1.0;
        self.contentView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;

        _iconView = [[UIImageView alloc] init];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.layer.cornerRadius = 14.0;
        _iconView.clipsToBounds = YES;
        [self.contentView addSubview:_iconView];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _nameLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
        _nameLabel.textColor = [UIColor whiteColor];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.numberOfLines = 1;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_nameLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_iconView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12.0],
            [_iconView.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:60.0],
            [_iconView.heightAnchor constraintEqualToConstant:60.0],

            [_nameLabel.topAnchor constraintEqualToAnchor:_iconView.bottomAnchor constant:8.0],
            [_nameLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:6.0],
            [_nameLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-6.0],
            [_nameLabel.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-8.0]
        ]];
    }
    return self;
}
@end

@interface CDCarPlayPortal () <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) UIWindow *portalWindow;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) NSArray<NSDictionary *> *apps;
@property (nonatomic, assign) BOOL isVisible;
@end

@implementation CDCarPlayPortal

+ (instancetype)sharedPortal {
    static CDCarPlayPortal *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDCarPlayPortal alloc] init];
    });
    return instance;
}

+ (NSArray<NSDictionary *> *)installedBridgedApps {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    NSMutableArray<NSDictionary *> *result = [NSMutableArray array];

    Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
    if (wsClass && [wsClass respondsToSelector:@selector(defaultWorkspace)]) {
        LSApplicationWorkspace *ws = [wsClass defaultWorkspace];
        NSArray<LSApplicationProxy *> *allApps = [ws respondsToSelector:@selector(allInstalledApplications)]
            ? [ws allInstalledApplications]
            : @[];

        for (LSApplicationProxy *proxy in allApps) {
            NSString *bid = [proxy respondsToSelector:@selector(bundleIdentifier)] ? proxy.bundleIdentifier : nil;
            if (!bid && [proxy respondsToSelector:@selector(applicationIdentifier)]) {
                bid = proxy.applicationIdentifier;
            }
            if (bid.length == 0) continue;

            NSString *appType = [proxy respondsToSelector:@selector(applicationType)] ? proxy.applicationType : @"";
            BOOL isUserApp = [appType isEqualToString:@"User"];
            BOOL isUsefulSystem = ([bid isEqualToString:@"com.apple.mobilesafari"] ||
                                   [bid isEqualToString:@"com.apple.Maps"] ||
                                   [bid isEqualToString:@"com.apple.Music"] ||
                                   [bid isEqualToString:@"com.apple.tv"]);

            if (!isUserApp && !isUsefulSystem) continue;
            if (![prefs isBundleIDBridged:bid]) continue;

            NSString *name = [proxy respondsToSelector:@selector(localizedName)] ? [proxy localizedName] : bid;
            if (name.length == 0) name = bid;
            [result addObject:@{@"bundleID": bid, @"name": name}];
        }
    }

    // Prioritize YouTube, YouTube Music, Google Maps, Zing MP3, Spotify at top
    NSArray<NSString *> *priority = @[
        @"com.google.ios.youtube",
        @"com.google.ios.youtubemusic",
        @"com.google.Maps",
        @"com.apple.Maps",
        @"vn.com.vng.zingmp3",
        @"com.spotify.client",
        @"com.apple.mobilesafari"
    ];

    [result sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSUInteger pa = [priority indexOfObject:a[@"bundleID"]];
        NSUInteger pb = [priority indexOfObject:b[@"bundleID"]];
        if (pa != pb) {
            return (pa < pb) ? NSOrderedAscending : NSOrderedDescending;
        }
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];

    return result;
}

+ (BOOL)launchApplicationWithBundleID:(NSString *)bundleID {
    if (bundleID.length == 0) return NO;

    // 1. Try LSApplicationWorkspace (works directly from SpringBoard & unsandboxed processes)
    Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
    if (wsClass && [wsClass respondsToSelector:@selector(defaultWorkspace)]) {
        LSApplicationWorkspace *ws = [wsClass defaultWorkspace];
        if ([ws respondsToSelector:@selector(openApplicationWithBundleID:)]) {
            if ([ws openApplicationWithBundleID:bundleID]) {
                return YES;
            }
        }
    }

    // 2. Fallback: SpringBoardServices SBSLaunchApplicationWithIdentifier
    typedef int (*SBSLaunchFn)(CFStringRef identifier, Boolean suspended);
    void *sbs = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_LAZY);
    if (sbs) {
        SBSLaunchFn launchFn = (SBSLaunchFn)dlsym(sbs, "SBSLaunchApplicationWithIdentifier");
        if (launchFn) {
            int ret = launchFn((__bridge CFStringRef)bundleID, false);
            if (ret == 0) return YES;
        }
    }

    return NO;
}

+ (BOOL)openURLInSystem:(NSURL *)url {
    if (!url) return NO;
    Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
    if (wsClass && [wsClass respondsToSelector:@selector(defaultWorkspace)]) {
        LSApplicationWorkspace *ws = [wsClass defaultWorkspace];
        if ([ws respondsToSelector:@selector(openSensitiveURL:withOptions:)]) {
            if ([ws openSensitiveURL:url withOptions:nil]) {
                return YES;
            }
        }
    }
    UIApplication *app = [UIApplication sharedApplication];
    if ([app canOpenURL:url]) {
        [app openURL:url options:@{} completionHandler:nil];
        return YES;
    }
    return NO;
}

- (void)showOnWindowScene:(UIWindowScene *)windowScene {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!windowScene) return;
        [self dismissAnimated:NO];
        UIWindow *win = [[UIWindow alloc] initWithWindowScene:windowScene];
        [self buildPortalInWindow:win];
    });
}

- (void)showOnScreen:(UIScreen *)screen {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!screen) return;
        [self dismissAnimated:NO];
        UIWindow *win = [[UIWindow alloc] initWithFrame:screen.bounds];
        if ([win respondsToSelector:@selector(setScreen:)]) {
            win.screen = screen;
        }
        [self buildPortalInWindow:win];
    });
}

- (void)buildPortalInWindow:(UIWindow *)win {
    self.apps = [[self class] installedBridgedApps];
    self.portalWindow = win;
    self.isVisible = YES;

    win.windowLevel = UIWindowLevelAlert + 50.0;
    win.backgroundColor = [UIColor colorWithRed:0.05 green:0.07 blue:0.11 alpha:0.96];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor colorWithRed:0.05 green:0.07 blue:0.11 alpha:0.96];
    win.rootViewController = vc;

    // Header bar
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    [vc.view addSubview:header];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"CarDeck Portal · Suzuki XL7 10\"";
    title.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightHeavy];
    title.textColor = [UIColor whiteColor];
    [header addSubview:title];

    UIButton *ytSearchBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    ytSearchBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [ytSearchBtn setTitle:@"  ▶ Tìm YouTube (Telex)  " forState:UIControlStateNormal];
    ytSearchBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    ytSearchBtn.tintColor = [UIColor whiteColor];
    ytSearchBtn.backgroundColor = [UIColor colorWithRed:0.86 green:0.12 blue:0.15 alpha:1.0];
    ytSearchBtn.layer.cornerRadius = 12.0;
    [ytSearchBtn addTarget:self action:@selector(handleYouTubeSearchTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:ytSearchBtn];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn setTitle:@"  ✕ Đóng  " forState:UIControlStateNormal];
    closeBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    closeBtn.tintColor = [UIColor whiteColor];
    closeBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    closeBtn.layer.cornerRadius = 12.0;
    [closeBtn addTarget:self action:@selector(handleCloseTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:closeBtn];

    // Grid layout sized generously for 10-inch wide display
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.itemSize = CGSizeMake(118.0, 112.0);
    layout.minimumInteritemSpacing = 14.0;
    layout.minimumLineSpacing = 14.0;
    layout.sectionInset = UIEdgeInsetsMake(16.0, 18.0, 18.0, 18.0);

    UICollectionView *cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    cv.translatesAutoresizingMaskIntoConstraints = NO;
    cv.backgroundColor = [UIColor clearColor];
    cv.dataSource = self;
    cv.delegate = self;
    [cv registerClass:[CDPortalAppCell class] forCellWithReuseIdentifier:@"CDPortalAppCell"];
    [vc.view addSubview:cv];
    self.collectionView = cv;

    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:vc.view.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor],
        [header.heightAnchor constraintEqualToConstant:62.0],

        [title.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20.0],
        [title.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],

        [closeBtn.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-18.0],
        [closeBtn.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [closeBtn.heightAnchor constraintEqualToConstant:40.0],

        [ytSearchBtn.trailingAnchor constraintEqualToAnchor:closeBtn.leadingAnchor constant:-12.0],
        [ytSearchBtn.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [ytSearchBtn.heightAnchor constraintEqualToConstant:40.0],

        [cv.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [cv.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [cv.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor],
        [cv.bottomAnchor constraintEqualToAnchor:vc.view.bottomAnchor]
    ]];

    win.alpha = 0.0;
    win.hidden = NO;
    [win makeKeyAndVisible];
    [UIView animateWithDuration:0.22 animations:^{
        win.alpha = 1.0;
    }];
}

#pragma mark - UICollectionView

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.apps.count;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    CDPortalAppCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"CDPortalAppCell" forIndexPath:indexPath];
    NSDictionary *info = self.apps[indexPath.item];
    NSString *bid = info[@"bundleID"];
    NSString *name = info[@"name"];

    cell.nameLabel.text = name;
    UIImage *icon = nil;
    if ([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
        icon = [UIImage _applicationIconImageForBundleIdentifier:bid format:2 scale:[UIScreen mainScreen].scale];
    }
    if (icon) {
        cell.iconView.image = icon;
        cell.iconView.backgroundColor = [UIColor clearColor];
    } else {
        cell.iconView.image = nil;
        cell.iconView.backgroundColor = [bid isEqualToString:@"com.google.ios.youtube"]
            ? [UIColor colorWithRed:0.86 green:0.12 blue:0.15 alpha:1.0]
            : [UIColor colorWithRed:0.18 green:0.42 blue:0.78 alpha:1.0];
    }

    if ([bid isEqualToString:@"com.google.ios.youtube"]) {
        cell.contentView.layer.borderColor = [UIColor colorWithRed:1.0 green:0.25 blue:0.28 alpha:0.85].CGColor;
    } else {
        cell.contentView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    }

    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *info = self.apps[indexPath.item];
    NSString *bid = info[@"bundleID"];
    [self dismissAnimated:YES];

    if ([self.delegate respondsToSelector:@selector(portalDidSelectAppBundleID:)]) {
        [self.delegate portalDidSelectAppBundleID:bid];
    } else {
        [[self class] launchApplicationWithBundleID:bid];
    }
}

- (void)handleYouTubeSearchTap {
    [self dismissAnimated:NO];
    if ([self.delegate respondsToSelector:@selector(portalDidRequestYouTubeKeyboard)]) {
        [self.delegate portalDidRequestYouTubeKeyboard];
    }
}

- (void)handleCloseTap {
    [self dismissAnimated:YES];
}

- (void)dismissAnimated:(BOOL)animated {
    if (!self.portalWindow) {
        self.isVisible = NO;
        return;
    }
    UIWindow *win = self.portalWindow;
    self.portalWindow = nil;
    self.collectionView = nil;
    self.isVisible = NO;

    if (!animated) {
        win.hidden = YES;
        win.rootViewController = nil;
        return;
    }

    [UIView animateWithDuration:0.20 animations:^{
        win.alpha = 0.0;
    } completion:^(BOOL finished) {
        win.hidden = YES;
        win.rootViewController = nil;
    }];
}

@end
