#import "CDTrollSettingsVC.h"
#import "CDTrollStoreConfig.h"
#import "CDCarDeckWorkspaceVC.h"

@implementation CDTrollSettingsVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"CarDeck · XL7";
    self.tableView.tableHeaderView = [self buildHeaderBanner];

    [[NSNotificationCenter defaultCenter] addObserver:self.tableView
                                             selector:@selector(reloadData)
                                                 name:CDTrollSettingsDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self.tableView];
}

- (UIView *)buildHeaderBanner {
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 152.0)];
    box.backgroundColor = [UIColor clearColor];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithRed:0.06 green:0.10 blue:0.18 alpha:1.0];
    card.layer.cornerRadius = 20.0;
    [box addSubview:card];

    UILabel *t = [[UILabel alloc] init];
    t.translatesAutoresizingMaskIntoConstraints = NO;
    t.text = @"CarDeck · Suzuki XL7 10\"";
    t.font = [UIFont systemFontOfSize:21.0 weight:UIFontWeightHeavy];
    t.textColor = [UIColor whiteColor];
    [card addSubview:t];

    UILabel *sub = [[UILabel alloc] init];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = @"Phiên bản TrollStore · Không cần Jailbreak\nYouTube, Web App, Phím Việt Telex & Chế Độ Lái Đêm";
    sub.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    sub.textColor = [UIColor colorWithRed:0.55 green:0.84 blue:1.0 alpha:1.0];
    sub.numberOfLines = 2;
    [card addSubview:sub];

    UIButton *previewBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    previewBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [previewBtn setTitle:@"▶ Mở Giao Diện CarPlay / Xem Thử Ngay" forState:UIControlStateNormal];
    previewBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    previewBtn.tintColor = [UIColor whiteColor];
    previewBtn.backgroundColor = [UIColor colorWithRed:0.86 green:0.12 blue:0.15 alpha:1.0];
    previewBtn.layer.cornerRadius = 12.0;
    [previewBtn addTarget:self action:@selector(openCarPlayPreview) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:previewBtn];

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:box.topAnchor constant:8.0],
        [card.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16.0],
        [card.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-16.0],
        [card.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-8.0],

        [t.topAnchor constraintEqualToAnchor:card.topAnchor constant:14.0],
        [t.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [t.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],

        [sub.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:4.0],
        [sub.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [sub.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],

        [previewBtn.topAnchor constraintEqualToAnchor:sub.bottomAnchor constant:12.0],
        [previewBtn.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [previewBtn.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [previewBtn.heightAnchor constraintEqualToConstant:40.0]
    ]];

    return box;
}

- (void)openCarPlayPreview {
    CDCarDeckWorkspaceVC *vc = [[CDCarDeckWorkspaceVC alloc] init];
    vc.isCarPlayMode = NO;
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:vc animated:YES completion:nil];
}

#pragma mark - Table DataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 5;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"Màn Hình Chào Mừng Khi Mở Xe";
        case 1: return @"Bàn Phím Tiếng Việt Telex & YouTube";
        case 2: return @"Menu Nhanh & Web App Portal";
        case 3: return @"Chế Độ Lái Đêm (Chống Chói Màn 10\")";
        case 4: return @"Hệ Thống & Hướng Dẫn";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 4) {
        return @"CarDeck v1.1.0 (TrollStore) · Cắm cáp hoặc kết nối CarPlay trên Suzuki XL7 rồi mở icon CarDeck ngay trên màn hình xe.";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 3;
        case 1: return 5;
        case 2: return 3;
        case 3: return 2;
        case 4: return 1;
        default: return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Hiện Màn Hình Chào Mừng";
            cell.accessoryView = [self makeSwitch:cfg.welcomeEnabled tag:100];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Lời Chào";
            cell.detailTextLabel.text = cfg.welcomeMessage;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"Tên Xe";
            cell.detailTextLabel.text = cfg.vehicleSubtitle;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Bộ Gõ Tiếng Việt Telex";
            cell.accessoryView = [self makeSwitch:cfg.telexEnabled tag:200];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Thanh Dấu 1 Chạm (Sắc/Huyền/Hỏi...)";
            cell.accessoryView = [self makeSwitch:cfg.oneTapToneBarEnabled tag:201];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"Gợi Ý Tìm Kiếm YouTube 1 Chạm";
            cell.accessoryView = [self makeSwitch:cfg.youtubeSuggestionsEnabled tag:202];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"Tự Bấm Bỏ Qua Quảng Cáo YouTube";
            cell.accessoryView = [self makeSwitch:cfg.skipYouTubeAdsHelper tag:203];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"Thêm Gợi Ý YouTube 1 Chạm";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu mục", (unsigned long)cfg.youtubePresets.count];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Hiện Menu Nhanh Nổi";
            cell.accessoryView = [self makeSwitch:cfg.quickMenuEnabled tag:300];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Đặt Nút Menu Bên Trái (Gần Ghế Lái)";
            cell.accessoryView = [self makeSwitch:cfg.quickMenuOnLeft tag:301];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"Thêm Web App Vào Portal";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu app", (unsigned long)cfg.webApps.count];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if (indexPath.section == 3) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Bật Chế Độ Lái Đêm Ngay";
            cell.accessoryView = [self makeSwitch:cfg.nightModeActive tag:400];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"Tự Động Bật Ban Đêm (18:00 – 06:00)";
            cell.accessoryView = [self makeSwitch:cfg.nightModeAutoSchedule tag:401];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
    } else if (indexPath.section == 4) {
        cell.textLabel.text = @"Khôi Phục Cài Đặt Mặc Định";
        cell.textLabel.textColor = [UIColor systemRedColor];
    }

    return cell;
}

- (UISwitch *)makeSwitch:(BOOL)on tag:(NSInteger)tag {
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = on;
    sw.tag = tag;
    [sw addTarget:self action:@selector(handleSwitch:) forControlEvents:UIControlEventValueChanged];
    return sw;
}

- (void)handleSwitch:(UISwitch *)sw {
    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];
    switch (sw.tag) {
        case 100: cfg.welcomeEnabled = sw.isOn; break;
        case 200: cfg.telexEnabled = sw.isOn; break;
        case 201: cfg.oneTapToneBarEnabled = sw.isOn; break;
        case 202: cfg.youtubeSuggestionsEnabled = sw.isOn; break;
        case 203: cfg.skipYouTubeAdsHelper = sw.isOn; break;
        case 300: cfg.quickMenuEnabled = sw.isOn; break;
        case 301: cfg.quickMenuOnLeft = sw.isOn; break;
        case 400: cfg.nightModeActive = sw.isOn; break;
        case 401: cfg.nightModeAutoSchedule = sw.isOn; break;
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    CDTrollStoreConfig *cfg = [CDTrollStoreConfig sharedConfig];

    if (indexPath.section == 0 && indexPath.row == 1) {
        [self promptEditText:@"Sửa Lời Chào Mừng" initial:cfg.welcomeMessage completion:^(NSString *val) {
            cfg.welcomeMessage = val;
        }];
    } else if (indexPath.section == 0 && indexPath.row == 2) {
        [self promptEditText:@"Sửa Tên Xe" initial:cfg.vehicleSubtitle completion:^(NSString *val) {
            cfg.vehicleSubtitle = val;
        }];
    } else if (indexPath.section == 1 && indexPath.row == 4) {
        [self promptEditText:@"Thêm Gợi Ý YouTube 1 Chạm" initial:@"" completion:^(NSString *val) {
            NSMutableArray *arr = [cfg.youtubePresets mutableCopy];
            [arr insertObject:val atIndex:0];
            cfg.youtubePresets = arr;
        }];
    } else if (indexPath.section == 2 && indexPath.row == 2) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Thêm Web App Vào CarPlay Portal"
                                                                    message:@"Nhập tên hiển thị và đường dẫn web (https://...)"
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"Tên app (VD: FPT Play)"; }];
        [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"https://fptplay.vn"; }];
        [ac addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Thêm" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            NSString *name = [ac.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSString *url = [ac.textFields[1].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (name.length > 0 && url.length > 0) {
                if (![url hasPrefix:@"http"]) url = [@"https://" stringByAppendingString:url];
                NSMutableArray *apps = [cfg.webApps mutableCopy];
                [apps addObject:@{@"name": name, @"url": url, @"icon": @"🌐", @"color": @"#0EA5E9"}];
                cfg.webApps = apps;
            }
        }]];
        [self presentViewController:ac animated:YES completion:nil];
    } else if (indexPath.section == 4 && indexPath.row == 0) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Khôi Phục Mặc Định?"
                                                                    message:@"Đưa toàn bộ cài đặt CarDeck về mặc định?"
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Khôi phục" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            [cfg resetToDefaults];
        }]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

- (void)promptEditText:(NSString *)title initial:(NSString *)initial completion:(void (^)(NSString *val))done {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = initial; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *val = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (val.length > 0 && done) done(val);
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end
