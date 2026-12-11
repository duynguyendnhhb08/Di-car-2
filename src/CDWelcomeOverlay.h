#import <UIKit/UIKit.h>

@interface CDWelcomeOverlay : NSObject

+ (instancetype)sharedOverlay;
- (void)showOnWindowScene:(UIWindowScene *)windowScene;
- (void)showOnScreen:(UIScreen *)screen;
- (void)dismissAnimated:(BOOL)animated;

@end
