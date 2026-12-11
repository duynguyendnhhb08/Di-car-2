#import <UIKit/UIKit.h>

@protocol CDVietnameseKeyboardDelegate <NSObject>
@optional
- (void)vietnameseKeyboard:(id)keyboard didSubmitYouTubeQuery:(NSString *)query;
- (void)vietnameseKeyboardDidDismiss:(id)keyboard;
@end

@interface CDVietnameseKeyboard : NSObject

@property (nonatomic, weak) id<CDVietnameseKeyboardDelegate> delegate;
@property (nonatomic, assign, readonly) BOOL isVisible;

+ (instancetype)sharedKeyboard;

/// Show keyboard attached to a specific text input (optional) on a given windowScene or screen.
- (void)showOnWindowScene:(UIWindowScene *)windowScene targetInput:(id<UITextInput>)targetInput;
- (void)showOnScreen:(UIScreen *)screen targetInput:(id<UITextInput>)targetInput;
- (void)showInCurrentHostWindowWithTargetInput:(id<UITextInput>)targetInput;
- (void)toggleOnWindowScene:(UIWindowScene *)windowScene;
- (void)dismissAnimated:(BOOL)animated;

@end
