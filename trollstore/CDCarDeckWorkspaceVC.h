#import <UIKit/UIKit.h>

@interface CDCarDeckWorkspaceVC : UIViewController

@property (nonatomic, assign) BOOL isCarPlayMode;

- (void)loadURLString:(NSString *)urlString;
- (void)searchYouTubeQuery:(NSString *)query;
- (void)showWelcomeScreenForced:(BOOL)forced;
- (void)toggleVietnameseKeyboard;
- (void)togglePortalOverlay;
- (void)toggleNightMode;
- (void)toggleMediaPlayPause;
- (void)mediaNextTrack;
- (void)mediaPreviousTrack;

@end
