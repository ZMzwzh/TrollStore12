#import "TPPrefsViewController.h"
#import "TPTheme.h"
#import "TPPrefsLoader.h"
#import "TPEntryCell.h"
#import <QuartzCore/QuartzCore.h>

@interface TPEmptyCell : UITableViewCell
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UILabel *hintLabel;
@end

@implementation TPEmptyCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.backgroundColor = TS_CARD;
        _cardView.layer.cornerRadius = 11.0;
        _cardView.layer.masksToBounds = YES;
        [self.contentView addSubview:_cardView];
        _hintLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _hintLabel.textColor = TS_SUBTEXT;
        _hintLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightRegular];
        _hintLabel.textAlignment = NSTextAlignmentCenter;
        _hintLabel.numberOfLines = 2;
        [_cardView addSubview:_hintLabel];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    self.cardView.frame = CGRectMake(16.0, 0.0, W - 32.0, H);
    self.hintLabel.frame = CGRectMake(16.0, 0.0, W - 64.0, H);
}
@end

@interface TPPrefsViewController () <UITableViewDataSource, UITableViewDelegate> {
    dispatch_queue_t _workQueue;
    BOOL _opening;
}
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) NSMutableArray<TPEntry *> *entries;
@property (nonatomic, assign) NSInteger generation;
@end

@implementation TPPrefsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"插件设置";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.view.backgroundColor = TS_BG;
    self.entries = [NSMutableArray array];
    _workQueue = dispatch_queue_create("com.qwenwork.tweaksettings.scan", DISPATCH_QUEUE_SERIAL);

    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = TS_BG;
    tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    tv.dataSource = self;
    tv.delegate = self;
    tv.rowHeight = 68.0;
    tv.estimatedRowHeight = 0.0;
    tv.estimatedSectionHeaderHeight = 0.0;
    tv.estimatedSectionFooterHeight = 0.0;
    tv.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    [tv registerClass:[TPEntryCell class] forCellReuseIdentifier:@"TPEntryCell"];
    [tv registerClass:[TPEmptyCell class] forCellReuseIdentifier:@"TPEmptyCell"];
    [self.view addSubview:tv];
    self.tableView = tv;

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    rc.tintColor = TS_SUBTEXT;
    [rc addTarget:self action:@selector(reloadEntries) forControlEvents:UIControlEventValueChanged];
    [tv addSubview:rc];
    self.refreshControl = rc;
}

- (void)checkLastCrash {
    NSString *path = @"/tmp/ts12_last_crash.txt";
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (text.length == 0) {
        return;
    }
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    NSString *preview = text.length > 700 ? [text substringToIndex:700] : text;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"上次打开设置面板时发生异常"
                                                               message:[NSString stringWithFormat:@"已记录以下信息（可截图发给开发者）：\n%@", preview]
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadEntries];
    [self checkLastCrash];
}

- (void)reloadEntries {
    self.generation++;
    NSInteger gen = self.generation;
    dispatch_async(_workQueue, ^{
        NSArray<TPEntry *> *list = [TPPrefsLoader scanEntries];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gen != self.generation) {
                return;
            }
            [self.entries setArray:list];
            [self.tableView reloadData];
            [self.refreshControl endRefreshing];
        });
    });
}

- (void)openEntry:(TPEntry *)entry {
    if (_opening) {
        return;
    }
    _opening = YES;
    NSError *err = nil;
    UIViewController *nav = [TPPrefsLoader controllerForEntry:entry error:&err];
    _opening = NO;
    if (nav == nil) {
        [self alertTitle:@"无法打开设置" message:err.localizedDescription ?: @"这个插件的设置面板加载失败。"];
        return;
    }
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)alertTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.entries.count > 0 ? (NSInteger)self.entries.count : 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.entries.count > 0 ? 68.0 : 76.0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 34.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [UIColor clearColor];
    NSString *text = self.entries.count > 0
        ? [NSString stringWithFormat:@"已发现的插件设置（%lu）", (unsigned long)self.entries.count]
        : @"已发现的插件设置";
    UILabel *l = TSMakeSectionLabel(text, 13.0);
    l.frame = CGRectMake(32.0, 9.0, tableView.bounds.size.width - 64.0, 18.0);
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:l];
    return v;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return 96.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [UIColor clearColor];
    NSString *text = @"这里直接读取 /Library/PreferenceBundles 的 Root.plist 和 PreferenceLoader 的 plist 面板，用系统原生控件显示开关 / 滑块 / 列表 / 输入框，直接读写插件偏好设置，不需要 PreferenceLoader。需要插件代码执行的按钮（选图、修复等）不会在这里运行。";
    UILabel *l = TSMakeSectionLabel(text, 12.0);
    l.frame = CGRectMake(32.0, 5.0, tableView.bounds.size.width - 64.0, 86.0);
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:l];
    return v;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.entries.count == 0) {
        TPEmptyCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TPEmptyCell" forIndexPath:indexPath];
        cell.hintLabel.text = @"还没有发现插件设置\n安装带 PreferenceBundle 的插件后会显示在这里";
        return cell;
    }
    TPEntry *entry = self.entries[(NSUInteger)indexPath.row];
    TPEntryCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TPEntryCell" forIndexPath:indexPath];
    NSInteger count = (NSInteger)self.entries.count;
    NSInteger row = indexPath.row;
    if (count <= 1) {
        cell.position = 0;
    } else if (row == 0) {
        cell.position = 1;
    } else if (row == count - 1) {
        cell.position = 3;
    } else {
        cell.position = 2;
    }
    [cell configureWithEntry:entry];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.entries.count) {
        return;
    }
    [self openEntry:self.entries[(NSUInteger)indexPath.row]];
}

@end
