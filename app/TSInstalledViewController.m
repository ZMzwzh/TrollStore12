#import "TSInstalledViewController.h"
#import "TSTheme.h"
#import "TSAppInfo.h"
#import "TSInstaller.h"
#import "TSAppCell.h"
#import "TSHudView.h"

@interface TSInstalledViewController () <UITableViewDataSource, UITableViewDelegate> {
    dispatch_queue_t _scanQueue;
}
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableArray<TSAppInfo *> *items;
@property (nonatomic, strong) UIView *emptyView;
@property (nonatomic, assign) NSInteger scanGeneration;
@end

@implementation TSInstalledViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"已安装";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.view.backgroundColor = TS_BG;
    self.items = [NSMutableArray array];
    _scanQueue = dispatch_queue_create("com.qwenwork.trollstore12.installed", DISPATCH_QUEUE_SERIAL);

    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = TS_BG;
    tv.separatorColor = TS_SEPARATOR;
    tv.separatorInset = UIEdgeInsetsMake(0, 80, 0, 0);
    tv.rowHeight = 76.0;
    tv.dataSource = self;
    tv.delegate = self;
    [tv registerClass:[TSAppCell class] forCellReuseIdentifier:@"TSAppCell"];

    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, [UIScreen mainScreen].bounds.size.width, 86.0)];
    footer.backgroundColor = TS_BG;
    footer.textColor = TS_SUBTEXT;
    footer.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    footer.textAlignment = NSTextAlignmentCenter;
    footer.numberOfLines = 0;
    footer.text = @"这里列出系统里已安装的第三方应用。\n点按可打开或卸载，安装过的应用重启后依然存在。";
    tv.tableFooterView = footer;

    [self.view addSubview:tv];
    self.tableView = tv;

    [self buildEmptyView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadApps];
}

- (void)buildEmptyView {
    CGFloat w = [UIScreen mainScreen].bounds.size.width;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 440.0)];
    v.backgroundColor = TS_BG;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(0, 220.0, w, 24.0)];
    title.textAlignment = NSTextAlignmentCenter;
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    title.text = @"暂无已安装的应用";
    [v addSubview:title];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(24.0, 252.0, w - 48.0, 44.0)];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.textColor = TS_SUBTEXT;
    hint.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    hint.numberOfLines = 0;
    hint.text = @"在「IPA 安装」里导入并安装 IPA 后，应用会显示在这里。";
    [v addSubview:hint];

    self.emptyView = v;
}

- (void)reloadApps {
    self.scanGeneration++;
    NSInteger gen = self.scanGeneration;
    dispatch_async(_scanQueue, ^{
        NSArray<TSAppInfo *> *apps = [TSAppInfo installedUserApps];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gen != self.scanGeneration) {
                return;
            }
            [self.items setArray:apps];
            [self.tableView reloadData];
            self.tableView.backgroundView = (self.items.count == 0) ? self.emptyView : nil;
        });
    });
}

- (void)openApp:(TSAppInfo *)info {
    BOOL ok = [[TSInstaller shared] openBundleIdentifier:info.bundleIdentifier];
    if (!ok) {
        [self alertTitle:@"无法打开" message:[NSString stringWithFormat:@"系统没有允许打开「%@」，可以回到桌面点击图标启动。", info.name]];
    }
}

- (void)confirmUninstall:(TSAppInfo *)info {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"卸载「%@」？", info.name]
                                                               message:@"将从设备中删除该应用及其数据，操作不可撤销。"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"卸载" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [weakSelf performUninstall:info];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)performUninstall:(TSAppInfo *)info {
    UIView *hostView = self.view.window ?: self.view;
    [TSHudView showWithText:[NSString stringWithFormat:@"正在卸载\n%@", info.name] onView:hostView];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        BOOL ok = [[TSInstaller shared] uninstallBundleIdentifier:info.bundleIdentifier error:&err];
        dispatch_async(dispatch_get_main_queue(), ^{
            [TSHudView hide];
            if (!ok) {
                NSString *detail = err.localizedDescription ?: @"未知错误，可回到桌面长按图标删除。";
                [self alertTitle:@"卸载失败" message:detail];
            }
            [self reloadApps];
        });
    });
}

- (void)alertTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    TSAppCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TSAppCell" forIndexPath:indexPath];
    TSAppInfo *info = self.items[(NSUInteger)indexPath.row];
    [cell configureWithInfo:info actionTitle:nil actionBlock:nil];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.items.count) {
        return;
    }
    TSAppInfo *info = self.items[(NSUInteger)indexPath.row];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:info.name message:info.bundleIdentifier preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"打开" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf openApp:info];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"卸载" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [weakSelf confirmUninstall:info];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    UIView *anchor = cell ?: self.view;
    sheet.popoverPresentationController.sourceView = anchor;
    sheet.popoverPresentationController.sourceRect = anchor.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

@end
