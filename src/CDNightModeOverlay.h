#import <UIKit/UIKit.h>

@interface CDNightModeOverlay : NSObject

@property (nonatomic, assign, readonly) BOOL isActive;

+ (instancetype)sharedOverlay;
- (void)attachToWindowScene:(UIWindowScene *)windowScene;
- (void)attachToScreen:(UIScreen *)screen;
- (void)refreshAppearance;
- (void)toggleNightMode;
- (void)detach;

@end
