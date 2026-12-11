#import <UIKit/UIKit.h>

@protocol CDCarPlayPortalDelegate <NSObject>
@optional
- (void)portalDidSelectAppBundleID:(NSString *)bundleID;
- (void)portalDidRequestYouTubeKeyboard;
@end

@interface CDCarPlayPortal : NSObject

@property (nonatomic, weak) id<CDCarPlayPortalDelegate> delegate;
@property (nonatomic, assign, readonly) BOOL isVisible;

+ (instancetype)sharedPortal;
- (void)showOnWindowScene:(UIWindowScene *)windowScene;
- (void)showOnScreen:(UIScreen *)screen;
- (void)dismissAnimated:(BOOL)animated;

+ (NSArray<NSDictionary *> *)installedBridgedApps;
+ (BOOL)launchApplicationWithBundleID:(NSString *)bundleID;
+ (BOOL)openURLInSystem:(NSURL *)url;

@end
