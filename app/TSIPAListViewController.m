#import "TSIPAListViewController.h"
#import "TSTheme.h"
#import "TSAppInfo.h"
#import "TSInstaller.h"
#import "TSAppCell.h"
#import "TSHudView.h"
#import <sys/stat.h>

@interface TSIPAListViewController () <UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate> {
    dispatch_queue_t _scanQueue;
}
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableArray<TSAppInfo *> *items;
@property (nonatomic, strong) NSMutableDictionary<NSString *, TSAppInfo *> *cache;
@property (nonatomic, strong) UIView *emptyView;
@property (nonatomic, assign) NSInteger scanGeneration;
@end

@implementation TSIPAListViewController

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"巨魔商店";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.view.backgroundColor = TS_BG;
    self.items = [NSMutableArray array];
    self.cache = [NSMutableDictionary dictionary];
    _scanQueue = dispatch_queue_create("com.qwenwork.trollstore12.scan", DISPATCH_QUEUE_SERIAL);

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                                                         target:self
                                                                                         action:@selector(refreshTapped)];

    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = TS_BG;
    tv.separatorColor = TS_SEPARATOR;
    tv.separatorInset = UIEdgeInsetsMake(0, 80, 0, 0);
    tv.rowHeight = 76.0;
    tv.dataSource = self;
    tv.delegate = self;
    tv.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    [tv registerClass:[TSAppCell class] forCellReuseIdentifier:@"TSAppCell"];
    [self.view addSubview:tv];
    self.tableView = tv;

    [self buildHeader];
    [self buildEmptyView];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadIPAs) name:TSIPAsChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadIPAs];
}

- (void)buildHeader {
    CGFloat w = [UIScreen mainScreen].bounds.size.width;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 118.0)];
    header.backgroundColor = TS_BG;

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(16.0, 6.0, w - 32.0, 48.0);
    btn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    btn.backgroundColor = TS_ACCENT;
    btn.layer.cornerRadius = 12.0;
    btn.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [btn setTitle:@"＋ 导入 IPA 文件" forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [btn addTarget:self action:@selector(importTapped) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:btn];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(18.0, 62.0, w - 36.0, 50.0)];
    hint.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    hint.textColor = TS_SUBTEXT;
    hint.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    hint.numberOfLines = 0;
    hint.text = @"从「文件」选择 IPA 导入，或通过电脑/iTunes 文件共享放入；也可把 IPA 放到 /var/mobile/Documents/TrollStore，本页自动显示。";
    [header addSubview:hint];

    self.tableView.tableHeaderView = header;
}

- (void)buildEmptyView {
    CGFloat w = [UIScreen mainScreen].bounds.size.width;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 440.0)];
    v.backgroundColor = TS_BG;

    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake((w - 88.0) / 2.0, 168.0, 88.0, 88.0)];
    iv.image = [UIImage imageNamed:@"AppIcon60x60@2x.png"];
    iv.layer.cornerRadius = 20.0;
    iv.clipsToBounds = YES;
    iv.alpha = 0.9;
    [v addSubview:iv];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(0, 270.0, w, 24.0)];
    title.textAlignment = NSTextAlignmentCenter;
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    title.text = @"还没有 IPA 文件";
    [v addSubview:title];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(24.0, 300.0, w - 48.0, 44.0)];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.textColor = TS_SUBTEXT;
    hint.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    hint.numberOfLines = 0;
    hint.text = @"点击上方「导入 IPA 文件」，选择要安装的 .ipa 安装包。";
    [v addSubview:hint];

    self.emptyView = v;
    self.tableView.backgroundView = v;
}

#pragma mark - Scanning

- (NSString *)uniquePathInDirectory:(NSString *)dir fileName:(NSString *)fileName {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *candidate = [dir stringByAppendingPathComponent:fileName];
    if (![fm fileExistsAtPath:candidate]) {
        return candidate;
    }
    NSString *base = fileName.stringByDeletingPathExtension;
    NSString *ext = fileName.pathExtension;
    for (NSInteger i = 1; i < 1000; i++) {
        NSString *name = [NSString stringWithFormat:@"%@-%ld.%@", base, (long)i, ext];
        candidate = [dir stringByAppendingPathComponent:name];
        if (![fm fileExistsAtPath:candidate]) {
            return candidate;
        }
    }
    return [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.%@", base, NSUUID.UUID.UUIDString, ext]];
}

- (void)moveLooseIPAsFromDirectory:(NSString *)fromDir toDirectory:(NSString *)toDir {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *names = [fm contentsOfDirectoryAtPath:fromDir error:nil];
    for (NSString *name in names) {
        if (![[name.pathExtension lowercaseString] isEqualToString:@"ipa"] || [name hasPrefix:@"."]) {
            continue;
        }
        NSString *src = [fromDir stringByAppendingPathComponent:name];
        NSString *dst = [self uniquePathInDirectory:toDir fileName:name];
        [fm moveItemAtPath:src toPath:dst error:nil];
    }
}

- (NSArray<TSAppInfo *> *)scanIPAs {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *ipaDir = [docs stringByAppendingPathComponent:@"IPAs"];
    NSString *inbox = [docs stringByAppendingPathComponent:@"Inbox"];
    NSString *shared = @"/var/mobile/Documents/TrollStore";

    [fm createDirectoryAtPath:ipaDir withIntermediateDirectories:YES attributes:nil error:nil];
    [fm createDirectoryAtPath:shared withIntermediateDirectories:YES attributes:nil error:nil];

    // Keep everything tidy: loose IPAs dropped into Documents / Inbox are moved into Documents/IPAs.
    [self moveLooseIPAsFromDirectory:docs toDirectory:ipaDir];
    [self moveLooseIPAsFromDirectory:inbox toDirectory:ipaDir];

    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSString *dir in @[ipaDir, shared]) {
        NSArray<NSString *> *names = [fm contentsOfDirectoryAtPath:dir error:nil];
        for (NSString *name in names) {
            if ([[name.pathExtension lowercaseString] isEqualToString:@"ipa"] && ![name hasPrefix:@"."]) {
                [paths addObject:[dir stringByAppendingPathComponent:name]];
            }
        }
    }

    NSMutableArray<TSAppInfo *> *result = [NSMutableArray array];
    for (NSString *p in paths) {
        struct stat st;
        if (stat(p.fileSystemRepresentation, &st) != 0) {
            continue;
        }
        NSString *key = [NSString stringWithFormat:@"%@|%lld|%ld", p, (long long)st.st_size, (long)st.st_mtime];
        TSAppInfo *info = [self.cache objectForKey:key];
        if (info == nil) {
            info = [TSAppInfo infoForIPAAtPath:p];
            if (info != nil) {
                info.fileSize = (unsigned long long)st.st_size;
                info.modificationDate = (NSTimeInterval)st.st_mtime;
                [self.cache setObject:info forKey:key];
            }
        }
        if (info != nil) {
            [result addObject:info];
        }
    }
    if (self.cache.count > 200) {
        [self.cache removeAllObjects];
    }
    [result sortUsingComparator:^NSComparisonResult(TSAppInfo *a, TSAppInfo *b) {
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return result;
}

- (void)reloadIPAs {
    self.scanGeneration++;
    NSInteger gen = self.scanGeneration;
    dispatch_async(_scanQueue, ^{
        NSArray<TSAppInfo *> *result = [self scanIPAs];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gen != self.scanGeneration) {
                return;
            }
            [self.items setArray:result];
            [self.tableView reloadData];
            self.tableView.backgroundView = (self.items.count == 0) ? self.emptyView : nil;
        });
    });
}

- (void)refreshTapped {
    [self reloadIPAs];
}

#pragma mark - Import

- (void)importTapped {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"]
                                                                                                   inMode:UIDocumentPickerModeImport];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (url == nil) {
        return;
    }
    if (![[url.pathExtension lowercaseString] isEqualToString:@"ipa"]) {
        [self alertTitle:@"无法导入" message:@"请选择扩展名为 .ipa 的安装包。"];
        return;
    }
    [self importURL:url];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
}

- (void)importURL:(NSURL *)url {
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *ipaDir = [docs stringByAppendingPathComponent:@"IPAs"];
    [fm createDirectoryAtPath:ipaDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *name = url.lastPathComponent.length > 0 ? url.lastPathComponent : @"imported.ipa";
    NSString *dest = [self uniquePathInDirectory:ipaDir fileName:name];
    NSError *err = nil;
    BOOL ok = [fm copyItemAtPath:url.path toPath:dest error:&err];
    if (scoped) {
        [url stopAccessingSecurityScopedResource];
    }
    if (!ok) {
        [self alertTitle:@"导入失败" message:err.localizedDescription ?: @"无法复制文件，请检查存储空间。"];
        return;
    }
    if ([url.path containsString:@"/Documents/Inbox/"]) {
        [fm removeItemAtPath:url.path error:nil];
    }
    [self reloadIPAs];
    TSAppInfo *info = [TSAppInfo infoForIPAAtPath:dest];
    if (info != nil) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf confirmInstall:info];
        });
    }
}

#pragma mark - Install / Delete

- (void)confirmInstall:(TSAppInfo *)info {
    NSMutableString *msg = [NSMutableString string];
    if (info.bundleIdentifier.length > 0) {
        [msg appendFormat:@"%@\n", info.bundleIdentifier];
    }
    if (info.version.length > 0) {
        [msg appendFormat:@"版本 v%@", info.version];
    }
    if (info.fileSize > 0) {
        [msg appendFormat:@"%@%@", info.version.length > 0 ? @" · " : @"", TSFormatSize(info.fileSize)];
    }
    if (msg.length > 0) {
        [msg appendString:@"\n\n"];
    }
    [msg appendString:@"安装后图标会出现在桌面，永久保留，无需签名、不会过期。"];
    if (TSRequiresNewerOS(info.minimumOS)) {
        [msg appendFormat:@"\n\n注意：此 IPA 要求 iOS %@ 或更高，高于本机 12.5.7，安装后可能无法打开。", info.minimumOS];
    }

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"安装「%@」？", info.name]
                                                               message:msg
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"安装" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf performInstall:info];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)performInstall:(TSAppInfo *)info {
    UIView *hostView = self.view.window ?: self.view;
    [TSHudView showWithText:[NSString stringWithFormat:@"正在安装\n%@", info.name] onView:hostView];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        BOOL ok = [[TSInstaller shared] installIPAAtPath:info.path bundleIdentifier:info.bundleIdentifier error:&err];
        dispatch_async(dispatch_get_main_queue(), ^{
            [TSHudView hide];
            if (ok) {
                UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"安装成功"
                                                                           message:[NSString stringWithFormat:@"「%@」已永久安装到桌面，可以直接打开。", info.name]
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:ac animated:YES completion:nil];
            } else {
                NSString *detail = err.localizedDescription ?: @"未知错误";
                NSString *msg = [NSString stringWithFormat:@"%@\n\n请确认：\n1. 越狱处于激活状态，并在安装本插件后重启过一次设备；\n2. 该 IPA 未加密、未损坏，且支持 iOS 12（arm64）。", detail];
                UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"安装失败"
                                                                           message:msg
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:ac animated:YES completion:nil];
            }
            [self reloadIPAs];
        });
    });
}

- (void)deleteIPA:(TSAppInfo *)info completion:(void (^)(void))completion {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"删除 IPA？"
                                                               message:@"只会删除本应用里的这个 IPA 文件，已经安装的应用不受影响。"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[NSFileManager defaultManager] removeItemAtPath:info.path error:nil];
        if (completion) {
            completion();
        }
        [weakSelf reloadIPAs];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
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
    __weak typeof(self) weakSelf = self;
    [cell configureWithInfo:info actionTitle:@"安装" actionBlock:^{
        [weakSelf confirmInstall:info];
    }];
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
    [sheet addAction:[UIAlertAction actionWithTitle:@"安装" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf confirmInstall:info];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"删除 IPA 文件" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [weakSelf deleteIPA:info completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    UIView *anchor = cell ?: self.view;
    sheet.popoverPresentationController.sourceView = anchor;
    sheet.popoverPresentationController.sourceRect = anchor.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row >= (NSInteger)self.items.count) {
        return nil;
    }
    TSAppInfo *info = self.items[(NSUInteger)indexPath.row];
    __weak typeof(self) weakSelf = self;
    UIContextualAction *act = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                       title:@"删除"
                                                                     handler:^(UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
        [weakSelf deleteIPA:info completion:^{
            completionHandler(YES);
        }];
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[act]];
}

@end
