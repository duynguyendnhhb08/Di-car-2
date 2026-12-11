#import <UIKit/UIKit.h>

@interface CDCarPlayManager : NSObject

@property (nonatomic, weak, readonly) UIWindowScene *activeCarPlayScene;
@property (nonatomic, weak, readonly) UIScreen *activeCarPlayScreen;
@property (nonatomic, assign, readonly) BOOL isCarPlayConnected;

+ (instancetype)sharedManager;
- (void)startMonitoring;
- (void)handleCarPlayConnectedWithWindowScene:(UIWindowScene *)windowScene;
- (void)handleCarPlayConnectedWithScreen:(UIScreen *)screen;
- (void)handleCarPlayDisconnected;

- (void)presentKeyboardForTextInput:(id<UITextInput>)textInput onWindow:(UIWindow *)hostWindow;
- (void)launchBridgedApp:(NSString *)bundleID;
- (void)openYouTubeSearch:(NSString *)query;

@end
