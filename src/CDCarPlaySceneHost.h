#import <UIKit/UIKit.h>

@interface CDCarPlaySceneHost : NSObject

+ (instancetype)sharedHost;
- (void)launchHostedAppWithBundleID:(NSString *)bundleID;
- (void)dismissHostedApp;
- (BOOL)isBundleIDHosted:(NSString *)bundleID;

@end
