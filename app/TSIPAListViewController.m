#import "TSIPAListViewController.h"
#import "TSTheme.h"
#import "TSAppInfo.h"
#import "TSInstaller.h"
#import "TSAppCell.h"
#import "TSHudView.h"
#import <sys/stat.h>

// Placeholder row shown when a section has no items.
@interface TSEmptyCardCell : UITableViewCell
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UILabel *hintLabel;
@end

@implementation TSEmptyCardCell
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
        [_cardView addSubview:_hintLabel];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    self.cardView.frame = CGRectMake(16.0, 0.0, W - 32.0, H);
    self.hintLabel.frame = CGRectMake(12.0, 0.0, W - 56.0, H);
}
- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.cardView.backgroundColor = highlighted ? TS_CARD_HL : TS_CARD;
}
@end

@interface TSIPAListViewController () <UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate> {
    dispatch_queue_t _workQueue;
}
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) NSMutableArray<TSAppInfo *> *ipas;
@property (nonatomic, strong) NSMutableArray<TSAppInfo *> *apps;
@property (nonatomic, strong) NSMutableDictionary<NSString *, TSAppInfo *> *ipaCache;
@property (nonatomic, assign) NSInteger generation;
@property (nonatomic, assign) BOOL installing;
@end

@implementation TSIPAListViewController

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"应用";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.view.backgroundColor = TS_BG;
    self.ipas = [NSMutableArray array];
    self.apps = [NSMutableArray array];
    self.ipaCache = [NSMutableDictionary dictionary];
    _workQueue = dispatch_queue_create("com.qwenwork.trollstore12.apps", DISPATCH_QUEUE_SERIAL);

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                         target:self
                                                                                         action:@selector(importAndInstallTapped)];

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
    [tv registerClass:[TSAppCell class] forCellReuseIdentifier:@"TSAppCell"];
    [tv registerClass:[TSEmptyCardCell class] forCellReuseIdentifier:@"TSEmptyCardCell"];
    [self.view addSubview:tv];
    self.tableView = tv;

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    rc.tintColor = TS_SUBTEXT;
    [rc addTarget:self action:@selector(refreshTapped) forControlEvents:UIControlEventValueChanged];
    [tv addSubview:rc];
    self.refreshControl = rc;

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadAll) name:TSIPAsChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(importURLNote:) name:TSImportURLNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadAll];
}

- (void)refreshTapped {
    [self reloadAll];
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
        TSAppInfo *info = [self.ipaCache objectForKey:key];
        if (info == nil) {
            info = [TSAppInfo infoForIPAAtPath:p];
            if (info != nil) {
                info.fileSize = (unsigned long long)st.st_size;
                info.modificationDate = (NSTimeInterval)st.st_mtime;
                [self.ipaCache setObject:info forKey:key];
            }
        }
        if (info != nil) {
            [result addObject:info];
        }
    }
    if (self.ipaCache.count > 200) {
        [self.ipaCache removeAllObjects];
    }
    [result sortUsingComparator:^NSComparisonResult(TSAppInfo *a, TSAppInfo *b) {
        if (a.modificationDate > b.modificationDate) {
            return NSOrderedAscending;
        }
        if (a.modificationDate < b.modificationDate) {
            return NSOrderedDescending;
        }
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return result;
}

- (void)reloadAll {
    self.generation++;
    NSInteger gen = self.generation;
    dispatch_async(_workQueue, ^{
        NSArray<TSAppInfo *> *ipas = [self scanIPAs];
        NSArray<TSAppInfo *> *apps = [TSAppInfo installedUserApps];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gen != self.generation) {
                return;
            }
            [self.ipas setArray:ipas];
            [self.apps setArray:apps];
            [self.tableView reloadData];
            [self.refreshControl endRefreshing];
        });
    });
}

#pragma mark - Import

- (void)importAndInstallTapped {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"]
                                                                                                   inMode:UIDocumentPickerModeImport];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [self handlePickedURL:urls.firstObject];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
}

- (void)importURLNote:(NSNotification *)note {
    id obj = note.object;
    if (![obj isKindOfClass:[NSURL class]]) {
        return;
    }
    [self handlePickedURL:(NSURL *)obj];
}

// Copies the picked IPA into Documents/IPAs using a coordinated read (works for security-scoped URLs from other apps).
- (NSString *)copyIPAFromURL:(NSURL *)url error:(NSError **)error {
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *ipaDir = [docs stringByAppendingPathComponent:@"IPAs"];
    [fm createDirectoryAtPath:ipaDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *name = url.lastPathComponent.length > 0 ? url.lastPathComponent : @"imported.ipa";
    NSString *dest = [self uniquePathInDirectory:ipaDir fileName:name];
    NSURL *dstURL = [NSURL fileURLWithPath:dest];

    __block BOOL ok = NO;
    __block NSError *lastErr = nil;
    NSFileCoordinator *fc = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    NSError *coordErr = nil;
    [fc coordinateReadingItemAtURL:url options:NSFileCoordinatorReadingWithoutChanges error:&coordErr byAccessor:^(NSURL *newURL) {
        NSError *e = nil;
        if ([fm copyItemAtURL:newURL toURL:dstURL error:&e]) {
            ok = YES;
            return;
        }
        lastErr = e;
        NSData *data = [NSData dataWithContentsOfURL:newURL options:NSDataReadingMappedIfSafe error:&e];
        if (data != nil) {
            if ([data writeToURL:dstURL options:NSDataWritingAtomic error:&e]) {
                ok = YES;
                return;
            }
            lastErr = e ?: lastErr;
        } else if (lastErr == nil) {
            lastErr = e;
        }
    }];
    if (!ok && lastErr == nil) {
        lastErr = coordErr;
    }
    if (scoped) {
        [url stopAccessingSecurityScopedResource];
    }
    if (ok) {
        if ([url.path containsString:@"/Documents/Inbox/"]) {
            [fm removeItemAtPath:url.path error:nil];
        }
        return dest;
    }
    if (error) {
        *error = lastErr ?: [NSError errorWithDomain:@"com.qwenwork.trollstore12" code:40 userInfo:@{NSLocalizedDescriptionKey: @"复制文件失败，请检查存储空间"}];
    }
    return nil;
}

- (void)handlePickedURL:(NSURL *)url {
    if (url == nil) {
        return;
    }
    if (![[url.pathExtension lowercaseString] isEqualToString:@"ipa"]) {
        [self alertTitle:@"无法导入" message:@"请选择扩展名为 .ipa 的安装包。"];
        return;
    }
    if (self.installing) {
        return;
    }
    [TSHudView showWithText:@"正在导入 IPA…" onView:self.view.window ?: self.view];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        NSString *dest = [self copyIPAFromURL:url error:&err];
        TSAppInfo *info = dest != nil ? [TSAppInfo infoForIPAAtPath:dest] : nil;
        NSString *errMsg = err.localizedDescription;
        dispatch_async(dispatch_get_main_queue(), ^{
            [TSHudView hide];
            if (dest == nil) {
                [self alertTitle:@"导入失败" message:errMsg ?: @"无法复制文件，请检查存储空间。"];
                return;
            }
            [self reloadAll];
            if (info == nil) {
                [self alertTitle:@"无法读取这个 IPA" message:@"文件不是有效的 IPA（缺少 Payload/*.app/Info.plist），或文件已损坏。"];
                return;
            }
            [self requestInstall:info];
        });
    });
}

#pragma mark - Install / Delete / Open / Uninstall

- (NSArray<NSString *> *)installWarningsForInfo:(TSAppInfo *)info {
    NSMutableArray<NSString *> *warnings = [NSMutableArray array];
    if (TSRequiresNewerOS(info.minimumOS)) {
        [warnings addObject:[NSString stringWithFormat:@"要求 iOS %@ 或更高，高于本机 12.5.7，安装后可能无法打开", info.minimumOS]];
    }
    if (info.encrypted) {
        [warnings addObject:@"主程序是 App Store 加密（未解密）的，安装后启动会闪退，请换用已解密的 IPA"];
    } else if (info.noArm64) {
        [warnings addObject:info.arm64eOnly
            ? @"主程序只有 arm64e 架构（需要 A12 及以上设备），iPhone 6 无法安装/运行"
            : @"主程序不包含 arm64 架构，无法在 iPhone 6 上安装/运行"];
    }
    return warnings;
}

- (void)requestInstall:(TSAppInfo *)info {
    if (self.installing) {
        return;
    }
    // Incompatible architecture: installd would reject it with "Failed to find matching arch", so stop here with a clear reason.
    if (info.noArm64) {
        NSString *why = info.arm64eOnly
            ? @"该 IPA 的主程序只包含 arm64e 切片（arm64e 仅 A12 及以上设备支持），iPhone 6（A8 / arm64）无法安装或运行。"
            : @"该 IPA 的主程序不包含 arm64 切片（可能是 32 位或其它架构），iPhone 6 / iOS 12 无法安装或运行。";
        NSString *msg = [NSString stringWithFormat:@"%@\n\n安装时之所以报 Failed to find matching arch for FAT input file，就是因为系统找不到可用的 arm64 架构——这不是安装器的问题，换一个包含 arm64 切片的 IPA 即可正常安装。", why];
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"无法安装：架构不兼容" message:msg preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
        return;
    }
    NSArray<NSString *> *warnings = [self installWarningsForInfo:info];
    if (warnings.count > 0) {
        NSMutableString *msg = [NSMutableString stringWithString:@"检测到以下问题：\n"];
        for (NSString *w in warnings) {
            [msg appendFormat:@"· %@\n", w];
        }
        [msg appendString:@"\n仍要安装吗？"];
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"安装「%@」？", info.name]
                                                                   message:msg
                                                            preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weakSelf = self;
        [ac addAction:[UIAlertAction actionWithTitle:@"仍要安装" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf performInstall:info];
        }]];
        [self presentViewController:ac animated:YES completion:nil];
        return;
    }
    [self performInstall:info];
}

- (void)performInstall:(TSAppInfo *)info {
    if (self.installing) {
        return;
    }
    self.installing = YES;
    UIView *hostView = self.view.window ?: self.view;
    [TSHudView showWithText:[NSString stringWithFormat:@"正在安装\n%@", info.name] onView:hostView];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        BOOL ok = [[TSInstaller shared] installIPAAtPath:info.path bundleIdentifier:info.bundleIdentifier error:&err];
        NSString *errMsg = err.localizedDescription;
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.installing = NO;
            [TSHudView hide];
            if (ok) {
                NSString *title = @"安装成功";
                NSString *msg = [NSString stringWithFormat:@"「%@」已永久安装到桌面，可以直接打开。", info.name];
                if (info.encrypted) {
                    title = @"已安装，但可能闪退";
                    msg = [NSString stringWithFormat:@"「%@」已安装到桌面，但检测到主程序未解密（App Store 加密包），启动会闪退。请换用已解密的 IPA 重新安装。", info.name];
                } else if (info.noArm64) {
                    title = @"已安装，但无法运行";
                    msg = [NSString stringWithFormat:@"「%@」已安装到桌面，但主程序%@，无法在 iPhone 6 上运行，请换用包含 arm64 的 IPA。", info.name, info.arm64eOnly ? @"只有 arm64e 架构（需 A12 及以上）" : @"不包含 arm64 架构"];
                }
                UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                                           message:msg
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
                [weakSelf presentViewController:ac animated:YES completion:nil];
            } else {
                NSString *msg = [NSString stringWithFormat:@"%@\n\n如果仍然失败：\n1. 确认越狱处于激活状态（打开 Amethyst 点一次 Jailbreak，本应用会自动恢复安装环境）；\n2. 该 IPA 需未加密、未损坏，且支持 iOS 12（arm64）。", errMsg ?: @"未知错误"];
                UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"安装失败"
                                                                           message:msg
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
                [weakSelf presentViewController:ac animated:YES completion:nil];
            }
            [weakSelf reloadAll];
        });
    });
}

- (void)confirmDeleteIPA:(TSAppInfo *)info completion:(void (^)(BOOL confirmed))completion {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"删除 IPA？"
                                                               message:@"只会删除本应用里的这个 IPA 文件，已经安装的应用不受影响。"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        if (completion) completion(NO);
    }]];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[NSFileManager defaultManager] removeItemAtPath:info.path error:nil];
        if (completion) completion(YES);
        [weakSelf reloadAll];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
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
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        BOOL ok = [[TSInstaller shared] uninstallBundleIdentifier:info.bundleIdentifier error:&err];
        NSString *errMsg = err.localizedDescription;
        dispatch_async(dispatch_get_main_queue(), ^{
            [TSHudView hide];
            if (!ok) {
                [weakSelf alertTitle:@"卸载失败" message:errMsg ?: @"未知错误，可回到桌面长按图标删除。"];
            }
            [weakSelf reloadAll];
        });
    });
}

- (void)alertTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - Table

- (TSCellPosition)positionForRow:(NSInteger)row count:(NSInteger)count {
    if (count <= 1) {
        return TSCellPositionSingle;
    }
    if (row == 0) {
        return TSCellPositionTop;
    }
    if (row == count - 1) {
        return TSCellPositionBottom;
    }
    return TSCellPositionMiddle;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) {
        return self.ipas.count > 0 ? (NSInteger)self.ipas.count : 1;
    }
    return self.apps.count > 0 ? (NSInteger)self.apps.count : 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 && self.ipas.count == 0) {
        return 64.0;
    }
    if (indexPath.section == 1 && self.apps.count == 0) {
        return 64.0;
    }
    return 68.0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? 34.0 : 46.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [UIColor clearColor];
    NSString *text = nil;
    if (section == 0) {
        text = self.ipas.count > 0 ? [NSString stringWithFormat:@"待安装的 IPA（%lu）", (unsigned long)self.ipas.count] : @"待安装的 IPA";
    } else {
        text = self.apps.count > 0 ? [NSString stringWithFormat:@"已安装的应用（%lu）", (unsigned long)self.apps.count] : @"已安装的应用";
    }
    UILabel *l = TSMakeSectionLabel(text, 13.0);
    l.frame = CGRectMake(32.0, section == 0 ? 9.0 : 20.0, tableView.bounds.size.width - 64.0, 18.0);
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:l];
    return v;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return section == 0 ? 62.0 : 46.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [UIColor clearColor];
    NSString *text = section == 0
        ? @"点 ＋ 从「文件」选择 IPA 并安装；也可以把 IPA 放到 /var/mobile/Documents/TrollStore，或用电脑文件共享放进本应用。"
        : @"点按应用可打开或卸载，左滑可直接卸载；重启或重新越狱后，应用仍会保留。";
    UILabel *l = TSMakeSectionLabel(text, 12.0);
    l.frame = CGRectMake(32.0, 5.0, tableView.bounds.size.width - 64.0, 40.0);
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:l];
    return v;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger row = indexPath.row;
    if (indexPath.section == 0) {
        if (self.ipas.count == 0) {
            TSEmptyCardCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TSEmptyCardCell" forIndexPath:indexPath];
            cell.hintLabel.text = @"还没有 IPA 文件，点右上角 ＋ 导入";
            return cell;
        }
        TSAppInfo *info = self.ipas[(NSUInteger)row];
        TSAppCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TSAppCell" forIndexPath:indexPath];
        cell.position = [self positionForRow:row count:(NSInteger)self.ipas.count];
        __weak typeof(self) weakSelf = self;
        [cell configureWithInfo:info buttonTitle:@"安装" chevron:NO actionBlock:^{
            [weakSelf requestInstall:info];
        }];
        return cell;
    }

    if (self.apps.count == 0) {
        TSEmptyCardCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TSEmptyCardCell" forIndexPath:indexPath];
        cell.hintLabel.text = @"还没有已安装的第三方应用";
        return cell;
    }
    TSAppInfo *info = self.apps[(NSUInteger)row];
    TSAppCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TSAppCell" forIndexPath:indexPath];
    cell.position = [self positionForRow:row count:(NSInteger)self.apps.count];
    [cell configureWithInfo:info buttonTitle:nil chevron:YES actionBlock:nil];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSInteger row = indexPath.row;
    UIAlertController *sheet = nil;
    __weak typeof(self) weakSelf = self;
    if (indexPath.section == 0) {
        if (row >= (NSInteger)self.ipas.count) {
            [self importAndInstallTapped];
            return;
        }
        TSAppInfo *info = self.ipas[(NSUInteger)row];
        sheet = [UIAlertController alertControllerWithTitle:info.name message:info.bundleIdentifier preferredStyle:UIAlertControllerStyleActionSheet];
        [sheet addAction:[UIAlertAction actionWithTitle:@"安装" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf requestInstall:info];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"删除 IPA 文件" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [weakSelf confirmDeleteIPA:info completion:nil];
        }]];
    } else {
        if (row >= (NSInteger)self.apps.count) {
            return;
        }
        TSAppInfo *info = self.apps[(NSUInteger)row];
        sheet = [UIAlertController alertControllerWithTitle:info.name message:info.bundleIdentifier preferredStyle:UIAlertControllerStyleActionSheet];
        [sheet addAction:[UIAlertAction actionWithTitle:@"打开" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf openApp:info];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"卸载" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [weakSelf confirmUninstall:info];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    UIView *anchor = cell ?: self.view;
    sheet.popoverPresentationController.sourceView = anchor;
    sheet.popoverPresentationController.sourceRect = anchor.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger row = indexPath.row;
    __weak typeof(self) weakSelf = self;
    if (indexPath.section == 0) {
        if (row >= (NSInteger)self.ipas.count) {
            return nil;
        }
        TSAppInfo *info = self.ipas[(NSUInteger)row];
        UIContextualAction *act = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                           title:@"删除"
                                                                         handler:^(UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
            [weakSelf confirmDeleteIPA:info completion:^(BOOL confirmed) {
                completionHandler(confirmed);
            }];
        }];
        return [UISwipeActionsConfiguration configurationWithActions:@[act]];
    }
    if (row >= (NSInteger)self.apps.count) {
        return nil;
    }
    TSAppInfo *info = self.apps[(NSUInteger)row];
    UIContextualAction *act = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                       title:@"卸载"
                                                                     handler:^(UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
        completionHandler(NO);
        [weakSelf confirmUninstall:info];
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[act]];
}

@end
