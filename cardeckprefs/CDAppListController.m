#import "CDAppListController.h"
#import "CDPrefsStorage.h"

@interface CDLSAppProxy : NSObject
@property (nonatomic, readonly) NSString *bundleIdentifier;
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *applicationType;
- (NSString *)localizedName;
@end

@interface CDLSAppWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<CDLSAppProxy *> *)allInstalledApplications;
@end

@interface UIImage (CDPrefsAppIcon)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier format:(int)format scale:(CGFloat)scale;
@end

@interface CDAppListController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) NSArray<NSDictionary *> *allApps;
@property (nonatomic, strong) NSArray<NSDictionary *> *filteredApps;
@property (nonatomic, strong) NSMutableSet<NSString *> *selectedBundleIDs;
@end

@implementation CDAppListController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Chọn App Cho CarPlay";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    NSArray *savedIDs = [CDPrefsStorage valueForKey:@"bridgedBundleIDs" defaultValue:@[]];
    self.selectedBundleIDs = [NSMutableSet setWithArray:[savedIDs isKindOfClass:[NSArray class]] ? savedIDs : @[]];

    UISearchBar *sb = [[UISearchBar alloc] init];
    sb.translatesAutoresizingMaskIntoConstraints = NO;
    sb.placeholder = @"Tìm tên ứng dụng (YouTube, Zalo, Maps...)";
    sb.delegate = self;
    [self.view addSubview:sb];
    self.searchBar = sb;

    UITableView *tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    tv.dataSource = self;
    tv.delegate = self;
    [self.view addSubview:tv];
    self.tableView = tv;

    [NSLayoutConstraint activateConstraints:@[
        [sb.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [sb.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [sb.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [tv.topAnchor constraintEqualToAnchor:sb.bottomAnchor],
        [tv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [tv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [tv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    [self loadInstalledApps];
}

- (void)loadInstalledApps {
    NSMutableArray<NSDictionary *> *list = [NSMutableArray array];
    Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
    if (wsClass && [wsClass respondsToSelector:@selector(defaultWorkspace)]) {
        CDLSAppWorkspace *ws = [wsClass defaultWorkspace];
        NSArray<CDLSAppProxy *> *installed = [ws respondsToSelector:@selector(allInstalledApplications)]
            ? [ws allInstalledApplications]
            : @[];

        for (CDLSAppProxy *proxy in installed) {
            NSString *bid = [proxy respondsToSelector:@selector(bundleIdentifier)] ? proxy.bundleIdentifier : nil;
            if (!bid && [proxy respondsToSelector:@selector(applicationIdentifier)]) {
                bid = proxy.applicationIdentifier;
            }
            if (bid.length == 0) continue;

            NSString *type = [proxy respondsToSelector:@selector(applicationType)] ? proxy.applicationType : @"";
            BOOL isUser = [type isEqualToString:@"User"];
            BOOL isNotableSystem = ([bid isEqualToString:@"com.apple.mobilesafari"] ||
                                    [bid isEqualToString:@"com.apple.Maps"] ||
                                    [bid isEqualToString:@"com.apple.Music"] ||
                                    [bid isEqualToString:@"com.apple.tv"]);
            if (!isUser && !isNotableSystem) continue;

            NSString *name = [proxy respondsToSelector:@selector(localizedName)] ? [proxy localizedName] : bid;
            if (name.length == 0) name = bid;
            [list addObject:@{@"bundleID": bid, @"name": name}];
        }
    }

    [list sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        BOOL aYT = [a[@"bundleID"] isEqualToString:@"com.google.ios.youtube"];
        BOOL bYT = [b[@"bundleID"] isEqualToString:@"com.google.ios.youtube"];
        if (aYT != bYT) return aYT ? NSOrderedAscending : NSOrderedDescending;
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];

    self.allApps = list;
    self.filteredApps = list;
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    NSString *q = [searchText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) {
        self.filteredApps = self.allApps;
    } else {
        NSMutableArray *matches = [NSMutableArray array];
        for (NSDictionary *item in self.allApps) {
            NSString *name = item[@"name"];
            NSString *bid = item[@"bundleID"];
            if ([name localizedCaseInsensitiveContainsString:q] || [bid localizedCaseInsensitiveContainsString:q]) {
                [matches addObject:item];
            }
        }
        self.filteredApps = matches;
    }
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.filteredApps.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [NSString stringWithFormat:@"Ứng dụng đã cài (%lu) — Đã chọn: %lu",
            (unsigned long)self.filteredApps.count,
            (unsigned long)self.selectedBundleIDs.count];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"CDAppPickerCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellID];
    }

    NSDictionary *item = self.filteredApps[indexPath.row];
    NSString *bid = item[@"bundleID"];
    cell.textLabel.text = item[@"name"];
    cell.detailTextLabel.text = bid;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    if ([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
        cell.imageView.image = [UIImage _applicationIconImageForBundleIdentifier:bid format:0 scale:[UIScreen mainScreen].scale];
    }

    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = [self.selectedBundleIDs containsObject:bid];
    sw.tag = indexPath.row;
    [sw addTarget:self action:@selector(toggleAppSwitch:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (void)toggleAppSwitch:(UISwitch *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.filteredApps.count) return;
    NSString *bid = self.filteredApps[sender.tag][@"bundleID"];
    if (sender.isOn) {
        [self.selectedBundleIDs addObject:bid];
    } else {
        [self.selectedBundleIDs removeObject:bid];
    }
    [CDPrefsStorage setValue:[self.selectedBundleIDs allObjects] forKey:@"bridgedBundleIDs"];
    [self.tableView reloadSectionIndexTitles];
}

@end
