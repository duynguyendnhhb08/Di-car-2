#import <UIKit/UIKit.h>

@protocol CDQuickMenuDelegate <NSObject>
@optional
- (void)quickMenuDidRequestAppLaunch:(NSString *)bundleID;
- (void)quickMenuDidRequestPortal;
- (void)quickMenuDidRequestHome;
- (void)quickMenuDidRequestKeyboard;
- (void)quickMenuDidToggleNightMode;
@end

@interface CDQuickMenuView : NSObject

@property (nonatomic, weak) id<CDQuickMenuDelegate> delegate;
@property (nonatomic, assign, readonly) BOOL isAttached;

+ (instancetype)sharedMenu;
- (void)attachToWindowScene:(UIWindowScene *)windowScene;
- (void)attachToScreen:(UIScreen *)screen;
- (void)refreshConfiguration;
- (void)detach;

@end
