#import "CDYouTubePresetsController.h"
#import "CDPrefsStorage.h"

@interface CDYouTubePresetsController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableArray<NSString *> *presets;
@end

@implementation CDYouTubePresetsController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Gợi Ý YouTube 1 Chạm";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    NSArray *saved = [CDPrefsStorage valueForKey:@"youtubePresetSuggestions" defaultValue:@[]];
    self.presets = [([saved isKindOfClass:[NSArray class]] ? saved : @[]) mutableCopy];

    UIBarButtonItem *addBtn = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                             target:self
                             action:@selector(promptAddPreset)];
    self.navigationItem.rightBarButtonItem = addBtn;

    UITableView *tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;

    [NSLayoutConstraint activateConstraints:@[
        [tv.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [tv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [tv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [tv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
}

- (void)savePresets {
    [CDPrefsStorage setValue:[self.presets copy] forKey:@"youtubePresetSuggestions"];
}

- (void)promptAddPreset {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Thêm Gợi Ý Tìm Kiếm YouTube"
                         message:@"Từ khóa này sẽ hiện trên thanh 1 chạm của bàn phím CarDeck."
                  preferredStyle:UIAlertControllerStyleAlert];

    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"VD: Nhạc Lái Xe Đường Dài";
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Thêm" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (text.length > 0) {
            [self.presets insertObject:text atIndex:0];
            [self savePresets];
            [self.tableView reloadData];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.presets.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Vuốt sang trái để xóa một gợi ý. Nhấn dấu + ở góc phải để thêm từ khóa tìm kiếm YouTube yêu thích của bạn.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"CDPresetCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    }
    cell.textLabel.text = [NSString stringWithFormat:@"🔥 %@", self.presets[indexPath.row]];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [self.presets removeObjectAtIndex:indexPath.row];
        [self savePresets];
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

@end
