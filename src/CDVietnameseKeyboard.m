#import "CDVietnameseKeyboard.h"
#import "CDPreferences.h"
#import "CDTelexEngine.h"
#import <QuartzCore/QuartzCore.h>

@interface CDKeyboardWindow : UIWindow
@property (nonatomic, weak) UIView *panelView;
@end

@implementation CDKeyboardWindow
@end

@interface CDVietnameseKeyboard ()
@property (nonatomic, strong) CDKeyboardWindow *keyboardWindow;
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UITextField *previewField;
@property (nonatomic, strong) UIStackView *keysContainer;
@property (nonatomic, strong) UIButton *telexToggleButton;
@property (nonatomic, strong) UIButton *shiftButton;
@property (nonatomic, strong) UIButton *modeButton;

@property (nonatomic, weak) id<UITextInput> activeTextInput;
@property (nonatomic, assign) BOOL isVisible;
@property (nonatomic, assign) BOOL uppercase;
@property (nonatomic, assign) BOOL numericMode;
@property (nonatomic, assign) BOOL telexOn;
@end

@implementation CDVietnameseKeyboard

+ (instancetype)sharedKeyboard {
    static CDVietnameseKeyboard *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CDVietnameseKeyboard alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _telexOn = [CDPreferences sharedPreferences].telexEnabled;
    }
    return self;
}

- (void)toggleOnWindowScene:(UIWindowScene *)windowScene {
    if (self.isVisible) {
        [self dismissAnimated:YES];
    } else {
        [self showOnWindowScene:windowScene targetInput:nil];
    }
}

- (void)showOnWindowScene:(UIWindowScene *)windowScene targetInput:(id<UITextInput>)targetInput {
    if (![CDPreferences sharedPreferences].keyboardEnabled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!windowScene) {
            [self showInCurrentHostWindowWithTargetInput:targetInput];
            return;
        }
        [self dismissAnimated:NO];
        CDKeyboardWindow *win = [[CDKeyboardWindow alloc] initWithWindowScene:windowScene];
        [self buildAndPresentWindow:win targetInput:targetInput];
    });
}

- (void)showOnScreen:(UIScreen *)screen targetInput:(id<UITextInput>)targetInput {
    if (![CDPreferences sharedPreferences].keyboardEnabled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!screen) {
            [self showInCurrentHostWindowWithTargetInput:targetInput];
            return;
        }
        [self dismissAnimated:NO];
        CDKeyboardWindow *win = [[CDKeyboardWindow alloc] initWithFrame:screen.bounds];
        if ([win respondsToSelector:@selector(setScreen:)]) {
            win.screen = screen;
        }
        [self buildAndPresentWindow:win targetInput:targetInput];
    });
}

- (void)showInCurrentHostWindowWithTargetInput:(id<UITextInput>)targetInput {
    if (![CDPreferences sharedPreferences].keyboardEnabled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindowScene *bestScene = nil;
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                if ([ws.session.role isEqualToString:@"CPTemplateApplicationSceneSessionRoleApplication"] ||
                    ws.screen != [UIScreen mainScreen]) {
                    bestScene = ws;
                    break;
                }
                if (!bestScene && ws.activationState == UISceneActivationStateForegroundActive) {
                    bestScene = ws;
                }
            }
        }
        if (bestScene) {
            [self showOnWindowScene:bestScene targetInput:targetInput];
        } else {
            [self showOnScreen:[UIScreen mainScreen] targetInput:targetInput];
        }
    });
}

- (void)buildAndPresentWindow:(CDKeyboardWindow *)win targetInput:(id<UITextInput>)targetInput {
    CDPreferences *prefs = [CDPreferences sharedPreferences];
    self.telexOn = prefs.telexEnabled;
    self.activeTextInput = targetInput;
    self.keyboardWindow = win;
    self.isVisible = YES;
    self.uppercase = NO;
    self.numericMode = NO;

    win.windowLevel = UIWindowLevelAlert + 60.0;
    win.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.35];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor clearColor];
    win.rootViewController = vc;

    UIControl *backdrop = [[UIControl alloc] init];
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    [backdrop addTarget:self action:@selector(handleDismissTap) forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:backdrop];

    UIView *panel = [[UIView alloc] init];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    panel.backgroundColor = [UIColor colorWithRed:0.07 green:0.09 blue:0.13 alpha:0.97];
    panel.layer.cornerRadius = 22.0;
    panel.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    panel.layer.borderWidth = 1.2;
    panel.layer.borderColor = [UIColor colorWithRed:0.25 green:0.55 blue:0.95 alpha:0.35].CGColor;
    [vc.view addSubview:panel];
    self.panelView = panel;
    win.panelView = panel;

    UIStackView *rootStack = [[UIStackView alloc] init];
    rootStack.translatesAutoresizingMaskIntoConstraints = NO;
    rootStack.axis = UILayoutConstraintAxisVertical;
    rootStack.spacing = 8.0;
    rootStack.distribution = UIStackViewDistributionFill;
    [panel addSubview:rootStack];

    // 1. Top Preview & Action Bar (no word suggestions)
    UIStackView *topBar = [[UIStackView alloc] init];
    topBar.axis = UILayoutConstraintAxisHorizontal;
    topBar.spacing = 8.0;
    topBar.alignment = UIStackViewAlignmentFill;
    [topBar.heightAnchor constraintEqualToConstant:46.0].active = YES;

    UITextField *preview = [[UITextField alloc] init];
    preview.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    preview.textColor = [UIColor whiteColor];
    preview.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightSemibold];
    preview.layer.cornerRadius = 12.0;
    preview.layer.borderWidth = 1.0;
    preview.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
    preview.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 1)];
    preview.leftViewMode = UITextFieldViewModeAlways;
    preview.userInteractionEnabled = NO;
    preview.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"Nhập Tiếng Việt (Telex)..."
            attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.60 alpha:1.0]}];
    NSString *initialText = [self readCurrentTargetText];
    if (initialText.length > 0) {
        preview.text = initialText;
    }
    self.previewField = preview;
    [topBar addArrangedSubview:preview];

    UIButton *clearBtn = [self makeActionButton:@"Xóa" bg:[UIColor colorWithWhite:1.0 alpha:0.12] fg:[UIColor whiteColor] width:66.0];
    [clearBtn addTarget:self action:@selector(handleClearAll) forControlEvents:UIControlEventTouchUpInside];
    [topBar addArrangedSubview:clearBtn];

    UIButton *ytBtn = [self makeActionButton:@"▶ Tìm YouTube" bg:[UIColor colorWithRed:0.86 green:0.12 blue:0.15 alpha:1.0] fg:[UIColor whiteColor] width:152.0];
    [ytBtn addTarget:self action:@selector(handleSubmitSearch) forControlEvents:UIControlEventTouchUpInside];
    [topBar addArrangedSubview:ytBtn];

    UIButton *closeBtn = [self makeActionButton:@"✕" bg:[UIColor colorWithWhite:1.0 alpha:0.14] fg:[UIColor whiteColor] width:48.0];
    [closeBtn addTarget:self action:@selector(handleDismissTap) forControlEvents:UIControlEventTouchUpInside];
    [topBar addArrangedSubview:closeBtn];

    [rootStack addArrangedSubview:topBar];

    // 2. Thanh dấu 1 chạm + Ký tự Việt nhanh
    if (prefs.oneTapToneBarEnabled) {
        UIStackView *toneBar = [[UIStackView alloc] init];
        toneBar.axis = UILayoutConstraintAxisHorizontal;
        toneBar.spacing = 6.0;
        toneBar.distribution = UIStackViewDistributionFillProportionally;
        [toneBar.heightAnchor constraintEqualToConstant:44.0].active = YES;

        NSArray<NSDictionary *> *tones = @[
            @{@"title": @"Sắc ´",   @"tone": @(CDVietnameseToneSac)},
            @{@"title": @"Huyền `", @"tone": @(CDVietnameseToneHuyen)},
            @{@"title": @"Hỏi ̉",   @"tone": @(CDVietnameseToneHoi)},
            @{@"title": @"Ngã ̃",   @"tone": @(CDVietnameseToneNga)},
            @{@"title": @"Nặng .",  @"tone": @(CDVietnameseToneNang)},
            @{@"title": @"Xóa dấu", @"tone": @(CDVietnameseToneNone)}
        ];

        for (NSDictionary *item in tones) {
            UIButton *tb = [UIButton buttonWithType:UIButtonTypeSystem];
            [tb setTitle:item[@"title"] forState:UIControlStateNormal];
            tb.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
            tb.tintColor = [UIColor whiteColor];
            tb.backgroundColor = [UIColor colorWithRed:0.14 green:0.42 blue:0.78 alpha:0.92];
            tb.layer.cornerRadius = 10.0;
            tb.tag = [item[@"tone"] integerValue];
            [tb addTarget:self action:@selector(handleOneTapTone:) forControlEvents:UIControlEventTouchUpInside];
            [toneBar addArrangedSubview:tb];
        }

        NSArray<NSString *> *vnChars = @[@"ă", @"â", @"đ", @"ê", @"ô", @"ơ", @"ư"];
        for (NSString *ch in vnChars) {
            UIButton *cb = [UIButton buttonWithType:UIButtonTypeSystem];
            [cb setTitle:ch forState:UIControlStateNormal];
            cb.titleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
            cb.tintColor = [UIColor colorWithRed:1.0 green:0.86 blue:0.45 alpha:1.0];
            cb.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
            cb.layer.cornerRadius = 10.0;
            [cb addTarget:self action:@selector(handleDirectCharTap:) forControlEvents:UIControlEventTouchUpInside];
            [toneBar addArrangedSubview:cb];
        }

        [rootStack addArrangedSubview:toneBar];
    }

    // 3. Large QWERTY Telex Keyboard Rows
    UIStackView *keysContainer = [[UIStackView alloc] init];
    keysContainer.axis = UILayoutConstraintAxisVertical;
    keysContainer.spacing = 6.0;
    keysContainer.distribution = UIStackViewDistributionFillEqually;
    self.keysContainer = keysContainer;
    [self rebuildKeyRows];
    [rootStack addArrangedSubview:keysContainer];

    CGFloat scale = MAX(0.95, MIN(1.35, prefs.keyboardScale));
    CGFloat keyAreaHeight = 208.0 * scale;
    [keysContainer.heightAnchor constraintEqualToConstant:keyAreaHeight].active = YES;

    [NSLayoutConstraint activateConstraints:@[
        [backdrop.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor],
        [backdrop.topAnchor constraintEqualToAnchor:vc.view.topAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:panel.topAnchor],

        [panel.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor constant:10.0],
        [panel.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-10.0],
        [panel.bottomAnchor constraintEqualToAnchor:vc.view.bottomAnchor],

        [rootStack.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:12.0],
        [rootStack.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-12.0],
        [rootStack.topAnchor constraintEqualToAnchor:panel.topAnchor constant:10.0],
        [rootStack.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-10.0]
    ]];

    win.hidden = NO;
    [win makeKeyAndVisible];
    panel.transform = CGAffineTransformMakeTranslation(0, 340.0);
    win.alpha = 0.0;

    [UIView animateWithDuration:0.26
                          delay:0
         usingSpringWithDamping:0.86
          initialSpringVelocity:0.4
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        win.alpha = 1.0;
        panel.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (UIButton *)makeActionButton:(NSString *)title bg:(UIColor *)bg fg:(UIColor *)fg width:(CGFloat)width {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
    btn.tintColor = fg;
    btn.backgroundColor = bg;
    btn.layer.cornerRadius = 11.0;
    if (width > 0) {
        [btn.widthAnchor constraintEqualToConstant:width].active = YES;
    }
    return btn;
}

- (UIButton *)makeKeyButton:(NSString *)title isSpecial:(BOOL)isSpecial {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:(isSpecial ? 17.0 : 21.0) weight:UIFontWeightBold];
    btn.tintColor = [UIColor whiteColor];
    btn.backgroundColor = isSpecial
        ? [UIColor colorWithWhite:1.0 alpha:0.18]
        : [UIColor colorWithRed:0.18 green:0.21 blue:0.27 alpha:1.0];
    btn.layer.cornerRadius = 10.0;
    btn.layer.borderWidth = 0.8;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;
    return btn;
}

- (void)rebuildKeyRows {
    for (UIView *sub in self.keysContainer.arrangedSubviews) {
        [self.keysContainer removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }

    NSArray<NSArray<NSString *> *> *rows;
    if (self.numericMode) {
        rows = @[
            @[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9", @"0"],
            @[@"-", @"/", @":", @"(", @")", @"&", @"@", @"\"", @".", @","],
            @[@"#", @"%", @"+", @"=", @"?", @"!", @"'"]
        ];
    } else {
        rows = @[
            @[@"q", @"w", @"e", @"r", @"t", @"y", @"u", @"i", @"o", @"p"],
            @[@"a", @"s", @"d", @"f", @"g", @"h", @"j", @"k", @"l"],
            @[@"z", @"x", @"c", @"v", @"b", @"n", @"m"]
        ];
    }

    for (NSInteger r = 0; r < 2; r++) {
        UIStackView *rowStack = [[UIStackView alloc] init];
        rowStack.axis = UILayoutConstraintAxisHorizontal;
        rowStack.spacing = 6.0;
        rowStack.distribution = UIStackViewDistributionFillEqually;
        for (NSString *raw in rows[r]) {
            NSString *label = (self.uppercase && !self.numericMode) ? [raw uppercaseString] : raw;
            UIButton *b = [self makeKeyButton:label isSpecial:NO];
            [b addTarget:self action:@selector(handleKeyTap:) forControlEvents:UIControlEventTouchUpInside];
            [rowStack addArrangedSubview:b];
        }
        [self.keysContainer addArrangedSubview:rowStack];
    }

    UIStackView *row2 = [[UIStackView alloc] init];
    row2.axis = UILayoutConstraintAxisHorizontal;
    row2.spacing = 6.0;
    row2.distribution = UIStackViewDistributionFillEqually;

    UIButton *shift = [self makeKeyButton:(self.uppercase ? @"⬆ HOA" : @"⇧") isSpecial:YES];
    shift.backgroundColor = self.uppercase
        ? [UIColor colorWithRed:0.20 green:0.55 blue:0.95 alpha:1.0]
        : [UIColor colorWithWhite:1.0 alpha:0.18];
    [shift addTarget:self action:@selector(handleShiftTap) forControlEvents:UIControlEventTouchUpInside];
    self.shiftButton = shift;
    [row2 addArrangedSubview:shift];

    for (NSString *raw in rows[2]) {
        NSString *label = (self.uppercase && !self.numericMode) ? [raw uppercaseString] : raw;
        UIButton *b = [self makeKeyButton:label isSpecial:NO];
        [b addTarget:self action:@selector(handleKeyTap:) forControlEvents:UIControlEventTouchUpInside];
        [row2 addArrangedSubview:b];
    }

    UIButton *bksp = [self makeKeyButton:@"⌫" isSpecial:YES];
    bksp.backgroundColor = [UIColor colorWithRed:0.55 green:0.18 blue:0.22 alpha:0.90];
    [bksp addTarget:self action:@selector(handleBackspaceTap) forControlEvents:UIControlEventTouchUpInside];
    [row2 addArrangedSubview:bksp];
    [self.keysContainer addArrangedSubview:row2];

    UIStackView *row3 = [[UIStackView alloc] init];
    row3.axis = UILayoutConstraintAxisHorizontal;
    row3.spacing = 6.0;
    row3.distribution = UIStackViewDistributionFill;

    UIButton *modeBtn = [self makeKeyButton:(self.numericMode ? @"ABC" : @"123") isSpecial:YES];
    [modeBtn.widthAnchor constraintEqualToConstant:88.0].active = YES;
    [modeBtn addTarget:self action:@selector(handleModeToggle) forControlEvents:UIControlEventTouchUpInside];
    self.modeButton = modeBtn;
    [row3 addArrangedSubview:modeBtn];

    UIButton *telexBtn = [self makeKeyButton:(self.telexOn ? @"Telex: BẬT" : @"Telex: TẮT") isSpecial:YES];
    telexBtn.backgroundColor = self.telexOn
        ? [UIColor colorWithRed:0.10 green:0.58 blue:0.35 alpha:0.95]
        : [UIColor colorWithWhite:1.0 alpha:0.18];
    [telexBtn.widthAnchor constraintEqualToConstant:124.0].active = YES;
    [telexBtn addTarget:self action:@selector(handleTelexToggle) forControlEvents:UIControlEventTouchUpInside];
    self.telexToggleButton = telexBtn;
    [row3 addArrangedSubview:telexBtn];

    UIButton *spaceBtn = [self makeKeyButton:@"Khoảng trắng · Tiếng Việt" isSpecial:NO];
    [spaceBtn addTarget:self action:@selector(handleSpaceTap) forControlEvents:UIControlEventTouchUpInside];
    [row3 addArrangedSubview:spaceBtn];

    UIButton *enterBtn = [self makeKeyButton:@"Tìm kiếm ↵" isSpecial:YES];
    enterBtn.backgroundColor = [UIColor colorWithRed:0.16 green:0.52 blue:0.95 alpha:1.0];
    [enterBtn.widthAnchor constraintEqualToConstant:136.0].active = YES;
    [enterBtn addTarget:self action:@selector(handleSubmitSearch) forControlEvents:UIControlEventTouchUpInside];
    [row3 addArrangedSubview:enterBtn];

    [self.keysContainer addArrangedSubview:row3];
}

#pragma mark - Target Text Input Synchronization

- (NSString *)readCurrentTargetText {
    id input = self.activeTextInput;
    if (!input) return @"";
    if ([input isKindOfClass:[UITextField class]]) {
        return ((UITextField *)input).text ?: @"";
    }
    if ([input isKindOfClass:[UITextView class]]) {
        return ((UITextView *)input).text ?: @"";
    }
    return @"";
}

- (void)syncTextToTargetInput:(NSString *)newText {
    self.previewField.text = newText;

    id input = self.activeTextInput;
    if (!input) return;

    if ([input isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)input;
        tf.text = newText;
        [tf sendActionsForControlEvents:UIControlEventEditingChanged];
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextFieldTextDidChangeNotification object:tf];
    } else if ([input isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)input;
        tv.text = newText;
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
    } else if ([input conformsToProtocol:@protocol(UITextInput)]) {
        id<UITextInput> ti = input;
        UITextRange *allRange = [ti textRangeFromPosition:ti.beginningOfDocument toPosition:ti.endOfDocument];
        if (allRange) {
            [ti replaceRange:allRange withText:newText ?: @""];
        }
    }
}

#pragma mark - Key Actions

- (void)handleKeyTap:(UIButton *)sender {
    NSString *key = [sender titleForState:UIControlStateNormal];
    if (key.length == 0) return;

    NSString *current = self.previewField.text ?: @"";
    NSString *updated = (self.telexOn && !self.numericMode)
        ? [CDTelexEngine processKey:key onFullText:current]
        : [current stringByAppendingString:key];

    [self syncTextToTargetInput:updated];

    if (self.uppercase) {
        self.uppercase = NO;
        [self rebuildKeyRows];
    }
}

- (void)handleDirectCharTap:(UIButton *)sender {
    NSString *ch = [sender titleForState:UIControlStateNormal];
    if (ch.length == 0) return;
    if (self.uppercase) {
        ch = [ch uppercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
        self.uppercase = NO;
        [self rebuildKeyRows];
    }
    NSString *current = self.previewField.text ?: @"";
    [self syncTextToTargetInput:[current stringByAppendingString:ch]];
}

- (void)handleOneTapTone:(UIButton *)sender {
    CDVietnameseTone tone = (CDVietnameseTone)sender.tag;
    NSString *current = self.previewField.text ?: @"";
    NSString *updated = [CDTelexEngine applyTone:tone toFullText:current];
    [self syncTextToTargetInput:updated];
}

- (void)handleSpaceTap {
    NSString *current = self.previewField.text ?: @"";
    [self syncTextToTargetInput:[current stringByAppendingString:@" "]];
}

- (void)handleBackspaceTap {
    NSString *current = self.previewField.text ?: @"";
    if (current.length == 0) return;
    NSRange lastCharRange = [current rangeOfComposedCharacterSequenceAtIndex:(current.length - 1)];
    NSString *updated = [current substringToIndex:lastCharRange.location];
    [self syncTextToTargetInput:updated];
}

- (void)handleClearAll {
    [self syncTextToTargetInput:@""];
}

- (void)handleShiftTap {
    self.uppercase = !self.uppercase;
    [self rebuildKeyRows];
}

- (void)handleModeToggle {
    self.numericMode = !self.numericMode;
    [self rebuildKeyRows];
}

- (void)handleTelexToggle {
    self.telexOn = !self.telexOn;
    [self rebuildKeyRows];
}

- (void)handleSubmitSearch {
    NSString *query = [self.previewField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (query.length == 0) {
        [self dismissAnimated:YES];
        return;
    }

    if ([self.activeTextInput isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)self.activeTextInput;
        if ([tf.delegate respondsToSelector:@selector(textFieldShouldReturn:)]) {
            [tf.delegate textFieldShouldReturn:tf];
        }
        [tf resignFirstResponder];
    }

    if ([self.delegate respondsToSelector:@selector(vietnameseKeyboard:didSubmitYouTubeQuery:)]) {
        [self.delegate vietnameseKeyboard:self didSubmitYouTubeQuery:query];
    } else {
        NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        NSURL *ytURL = [NSURL URLWithString:[NSString stringWithFormat:@"youtube://results?search_query=%@", encoded ?: @""]];
        NSURL *webURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://m.youtube.com/results?search_query=%@", encoded ?: @""]];
        UIApplication *app = [UIApplication sharedApplication];
        if (ytURL && [app canOpenURL:ytURL]) {
            [app openURL:ytURL options:@{} completionHandler:nil];
        } else if (webURL) {
            [app openURL:webURL options:@{} completionHandler:nil];
        }
    }
    [self dismissAnimated:YES];
}

- (void)handleDismissTap {
    [self dismissAnimated:YES];
}

- (void)dismissAnimated:(BOOL)animated {
    if (!self.keyboardWindow) {
        self.isVisible = NO;
        return;
    }

    CDKeyboardWindow *win = self.keyboardWindow;
    UIView *panel = self.panelView;
    self.keyboardWindow = nil;
    self.panelView = nil;
    self.isVisible = NO;
    self.activeTextInput = nil;

    void (^cleanup)(void) = ^{
        win.hidden = YES;
        win.rootViewController = nil;
        if ([self.delegate respondsToSelector:@selector(vietnameseKeyboardDidDismiss:)]) {
            [self.delegate vietnameseKeyboardDidDismiss:self];
        }
    };

    if (!animated) {
        cleanup();
        return;
    }

    [UIView animateWithDuration:0.22 animations:^{
        win.alpha = 0.0;
        panel.transform = CGAffineTransformMakeTranslation(0, 320.0);
    } completion:^(BOOL finished) {
        cleanup();
    }];
}

@end
