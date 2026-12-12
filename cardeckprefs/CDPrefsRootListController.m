#import "CDPrefsRootListController.h"
#import "CDPrefsStorage.h"
#import <spawn.h>

extern char **environ;

@implementation CDPrefsRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"CarDeck · Suzuki XL7";

    UIBarButtonItem *respringBtn = [[UIBarButtonItem alloc]
        initWithTitle:@"Respring"
                style:UIBarButtonItemStyleDone
               target:self
               action:@selector(respringDevice)];
    self.navigationItem.rightBarButtonItem = respringBtn;

    UIView *banner = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 118.0)];
    banner.backgroundColor = [UIColor colorWithRed:0.06 green:0.10 blue:0.18 alpha:1.0];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"CarDeck · Suzuki XL7 10\"";
    title.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightHeavy];
    title.textColor = [UIColor whiteColor];
    title.textAlignment = NSTextAlignmentCenter;
    [banner addSubview:title];

    UILabel *sub = [[UILabel alloc] init];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = @"YouTube & Mọi App · Bàn Phím Telex · Chế Độ Lái Đêm\niOS 15–16 Rootless (Sileo)";
    sub.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    sub.textColor = [UIColor colorWithRed:0.55 green:0.84 blue:1.0 alpha:1.0];
    sub.textAlignment = NSTextAlignmentCenter;
    sub.numberOfLines = 2;
    [banner addSubview:sub];

    [NSLayoutConstraint activateConstraints:@[
        [title.centerXAnchor constraintEqualToAnchor:banner.centerXAnchor],
        [title.topAnchor constraintEqualToAnchor:banner.topAnchor constant:24.0],
        [sub.centerXAnchor constraintEqualToAnchor:banner.centerXAnchor],
        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8.0],
        [sub.leadingAnchor constraintEqualToAnchor:banner.leadingAnchor constant:16.0],
        [sub.trailingAnchor constraintEqualToAnchor:banner.trailingAnchor constant:-16.0]
    ]];

    self.table.tableHeaderView = banner;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    NSString *key = [specifier propertyForKey:@"key"];
    if (key.length > 0) {
        [CDPrefsStorage setValue:value forKey:key];
    }
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    id val = [CDPrefsStorage valueForKey:key defaultValue:[specifier propertyForKey:@"default"]];
    return val ?: [super readPreferenceValue:specifier];
}

- (void)previewWelcomeScreen {
    [CDPrefsStorage postDarwinNotification:@"com.di.cardeck/previewWelcome"];
}

- (void)previewVietnameseKeyboard {
    [CDPrefsStorage postDarwinNotification:@"com.di.cardeck/previewKeyboard"];
}

- (void)showDiagnosticStatus {
    NSString *iosVer = [[UIDevice currentDevice] systemVersion] ?: @"?";
    BOOL dylibExists = [[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb/Library/MobileSubstrate/DynamicLibraries/CarDeck.dylib"];
    BOOL enabled = [[CDPrefsStorage valueForKey:@"enabled" defaultValue:@YES] boolValue];
    BOOL bridgeAll = [[CDPrefsStorage valueForKey:@"bridgeAllApps" defaultValue:@YES] boolValue];
    NSArray *ids = [CDPrefsStorage valueForKey:@"bridgedBundleIDs" defaultValue:@[]];
    BOOL ytListed = bridgeAll || ([ids isKindOfClass:[NSArray class]] && [ids containsObject:@"com.google.ios.youtube"]);

    NSString *msg = [NSString stringWithFormat:
        @"• iOS: %@\n"
        @"• CarDeck.dylib (Rootless): %@\n"
        @"• Trạng thái CarDeck: %@\n"
        @"• YouTube trên CarPlay: %@\n\n"
        @"Lưu ý: Sau khi cài/cập nhật, hãy bấm Respring và rút cắm lại cáp CarPlay (hoặc mở Cài đặt → Cài đặt chung → CarPlay → Tùy chỉnh).",
        iosVer,
        dylibExists ? @"Đã cài (/var/jb)" : @"Không tìm thấy",
        enabled ? @"ĐANG BẬT" : @"ĐANG TẮT",
        ytListed ? @"ĐÃ BẬT (com.google.ios.youtube)" : @"Chưa chọn"];

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Trạng Thái CarDeck v1.3.0"
                                                                message:msg
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)resetDefaults {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Khôi Phục Mặc Định?"
                         message:@"Tất cả cài đặt CarDeck (lời chào, danh sách app, gợi ý YouTube, chế độ lái đêm) sẽ trở về mặc định."
                  preferredStyle:UIAlertControllerStyleAlert];

    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Khôi phục" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [CDPrefsStorage resetToDefaults];
        [self reloadSpecifiers];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)respringDevice {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Áp Dụng & Respring"
                         message:@"Khởi động lại SpringBoard để áp dụng toàn bộ cấu hình CarDeck lên CarPlay?"
                  preferredStyle:UIAlertControllerStyleAlert];

    [alert addAction:[UIAlertAction actionWithTitle:@"Để sau" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Respring ngay" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        pid_t pid;
        const char *sbreloadRootless[] = {"/var/jb/usr/bin/sbreload", NULL};
        const char *sbreloadStd[] = {"/usr/bin/sbreload", NULL};
        const char *killallRootless[] = {"/var/jb/usr/bin/killall", "-9", "SpringBoard", NULL};
        const char *killallStd[] = {"/usr/bin/killall", "-9", "SpringBoard", NULL};

        if ([[NSFileManager defaultManager] isExecutableFileAtPath:@"/var/jb/usr/bin/sbreload"]) {
            posix_spawn(&pid, sbreloadRootless[0], NULL, NULL, (char *const *)sbreloadRootless, environ);
        } else if ([[NSFileManager defaultManager] isExecutableFileAtPath:@"/usr/bin/sbreload"]) {
            posix_spawn(&pid, sbreloadStd[0], NULL, NULL, (char *const *)sbreloadStd, environ);
        } else if ([[NSFileManager defaultManager] isExecutableFileAtPath:@"/var/jb/usr/bin/killall"]) {
            posix_spawn(&pid, killallRootless[0], NULL, NULL, (char *const *)killallRootless, environ);
        } else {
            posix_spawn(&pid, killallStd[0], NULL, NULL, (char *const *)killallStd, environ);
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
