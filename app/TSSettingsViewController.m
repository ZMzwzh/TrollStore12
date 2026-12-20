#import "TSSettingsViewController.h"
#import "TSTheme.h"
#import "TSAppInfo.h"
#import "TSInstaller.h"
#import "TSAppCell.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const TSAmethystBundleID = @"com.staturnz.amethyst";

#pragma mark - Setting row cell

@interface TSSettingCell : UITableViewCell
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UIView *separator;
@property (nonatomic, assign) TSCellPosition position;
- (void)configureWithTitle:(NSString *)title detail:(NSString *)detail action:(BOOL)action;
@end

@implementation TSSettingCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.backgroundColor = TS_CARD;
        _cardView.layer.masksToBounds = YES;
        [self.contentView addSubview:_cardView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightRegular];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_cardView addSubview:_titleLabel];

        _detailLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _detailLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
        _detailLabel.textColor = TS_SUBTEXT;
        _detailLabel.textAlignment = NSTextAlignmentRight;
        _detailLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_cardView addSubview:_detailLabel];

        _separator = [[UIView alloc] initWithFrame:CGRectZero];
        _separator.backgroundColor = TS_SEPARATOR;
        [_cardView addSubview:_separator];
        _position = TSCellPositionSingle;
    }
    return self;
}

- (void)configureWithTitle:(NSString *)title detail:(NSString *)detail action:(BOOL)action {
    self.titleLabel.text = title;
    self.titleLabel.textColor = action ? TS_BLUE : [UIColor blackColor];
    self.detailLabel.text = detail;
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.cardView.backgroundColor = highlighted ? TS_CARD_HL : TS_CARD;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    self.cardView.frame = CGRectMake(16.0, 0.0, W - 32.0, H);
    CGFloat cardW = W - 32.0;

    CGFloat detailW = 0.0;
    if (self.detailLabel.text.length > 0) {
        CGSize sz = [self.detailLabel sizeThatFits:CGSizeMake(cardW * 0.62, H)];
        detailW = MIN(sz.width, cardW * 0.62);
        self.detailLabel.hidden = NO;
        self.detailLabel.frame = CGRectMake(cardW - 16.0 - detailW, 0.0, detailW, H);
    } else {
        self.detailLabel.hidden = YES;
        self.detailLabel.frame = CGRectZero;
    }
    CGFloat titleW = MAX(10.0, cardW - 16.0 - 12.0 - detailW - (detailW > 0 ? 8.0 : 0.0));
    self.titleLabel.frame = CGRectMake(16.0, 0.0, titleW, H);

    self.separator.hidden = (self.position == TSCellPositionBottom || self.position == TSCellPositionSingle);
    self.separator.frame = CGRectMake(16.0, H - 0.5, MAX(0.0, cardW - 16.0), 0.5);

    if (self.position == TSCellPositionTop) {
        self.cardView.layer.cornerRadius = 11.0;
        self.cardView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    } else if (self.position == TSCellPositionBottom) {
        self.cardView.layer.cornerRadius = 11.0;
        self.cardView.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    } else if (self.position == TSCellPositionMiddle) {
        self.cardView.layer.cornerRadius = 0.0;
        self.cardView.layer.maskedCorners = 0;
    } else {
        self.cardView.layer.cornerRadius = 11.0;
        self.cardView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    }
}

@end

#pragma mark - Help controller

@interface TSHelpViewController : UIViewController
@property (nonatomic, copy) NSString *helpText;
@end

@implementation TSHelpViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"使用说明";
    self.view.backgroundColor = TS_BG;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                         target:self
                                                                                         action:@selector(doneTapped)];
    UITextView *tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = [UIColor clearColor];
    tv.editable = NO;
    tv.selectable = NO;
    tv.textContainerInset = UIEdgeInsetsMake(16.0, 16.0, 24.0, 16.0);
    tv.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
    tv.textColor = TSColor(0x3C3C43);
    tv.text = self.helpText;
    [self.view addSubview:tv];
}

- (void)doneTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - Settings controller

@interface TSSettingsViewController () <UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, assign) BOOL amethystInstalled;
@property (nonatomic, assign) NSInteger daemonStatus; // -1 checking, 0 not running, 1 running
@end

@implementation TSSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"设置";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.view.backgroundColor = TS_BG;
    self.daemonStatus = -1;

    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = TS_BG;
    tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    tv.dataSource = self;
    tv.delegate = self;
    tv.rowHeight = 50.0;
    tv.estimatedRowHeight = 0.0;
    tv.estimatedSectionHeaderHeight = 0.0;
    tv.estimatedSectionFooterHeight = 0.0;
    tv.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    [tv registerClass:[TSSettingCell class] forCellReuseIdentifier:@"TSSettingCell"];
    [self.view addSubview:tv];
    self.tableView = tv;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshAmethystStatus];
    [self refreshDaemonStatus];
}

- (void)refreshDaemonStatus {
    if (self.daemonStatus == -1) {
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL running = [[TSInstaller shared] pingDaemonWithTimeout:1.5];
        dispatch_async(dispatch_get_main_queue(), ^{
            NSInteger newStatus = running ? 1 : 0;
            if (weakSelf.daemonStatus != newStatus) {
                weakSelf.daemonStatus = newStatus;
                [weakSelf.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
            }
        });
    });
}

- (void)refreshAmethystStatus {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL found = NO;
        for (TSAppInfo *ai in [TSAppInfo installedUserApps]) {
            if ([ai.bundleIdentifier isEqualToString:TSAmethystBundleID]) {
                found = YES;
                break;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.amethystInstalled != found) {
                self.amethystInstalled = found;
                [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:1] withRowAnimation:UITableViewRowAnimationNone];
            }
        });
    });
}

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

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) {
        return 4;
    }
    if (section == 1) {
        return 4;
    }
    return 4;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? 34.0 : 46.0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return 44.0;
    }
    if (section == 1) {
        return 86.0;
    }
    return 46.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [UIColor clearColor];
    NSString *text = section == 0 ? @"安装服务" : (section == 1 ? @"操作" : @"关于");
    UILabel *l = TSMakeSectionLabel(text, 13.0);
    l.frame = CGRectMake(32.0, section == 0 ? 9.0 : 20.0, tableView.bounds.size.width - 64.0, 18.0);
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:l];
    return v;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [UIColor clearColor];
    NSString *text = nil;
    if (section == 0) {
        text = @"内置签名绕过让未签名 IPA 永久安装；后台安装服务负责执行安装/卸载，并在每次重新越狱后自动重载安装服务、注销一次桌面，让已安装的应用恢复正常。";
    } else if (section == 1) {
        text = @"重启后打开 Amethyst 点一下 Jailbreak 即可，越狱完成后约 30 秒内本应用会自动恢复安装环境，无需再次重启或重装。建议把 Amethyst.ipa 也用本应用安装一次，永久不掉签。";
    } else {
        text = @"巨魔商店（TrollStore 12）· 专为 iPhone 6 / iOS 12.5.7 打造";
    }
    UILabel *l = TSMakeSectionLabel(text, 12.0);
    l.frame = CGRectMake(32.0, 5.0, tableView.bounds.size.width - 64.0, section == 1 ? 76.0 : 32.0);
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:l];
    return v;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    TSSettingCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TSSettingCell" forIndexPath:indexPath];
    NSInteger row = indexPath.row;
    NSInteger count = [self tableView:tableView numberOfRowsInSection:indexPath.section];
    cell.position = [self positionForRow:row count:count];

    NSString *title = nil;
    NSString *detail = nil;
    BOOL action = NO;
    if (indexPath.section == 0) {
        if (row == 0) {
            title = @"签名绕过"; detail = @"AppSync Unified 116.0";
        } else if (row == 1) {
            title = @"后台安装服务";
            if (self.daemonStatus == 1) {
                detail = @"运行中";
            } else if (self.daemonStatus == 0) {
                detail = @"未运行（重新越狱后自动启动）";
            } else {
                detail = @"检测中…";
            }
        } else if (row == 2) {
            title = @"安装方式"; detail = @"系统安装服务 · 永久保留";
        } else {
            title = @"重启后自动恢复"; detail = @"已启用（重新越狱后约 15~30 秒）";
        }
    } else if (indexPath.section == 1) {
        action = YES;
        if (row == 0) {
            title = @"导入并安装 IPA";
        } else if (row == 1) {
            title = @"打开 Amethyst 重新越狱";
            detail = self.amethystInstalled ? @"已安装" : @"未安装";
        } else if (row == 2) {
            title = @"刷新应用列表";
        } else {
            title = @"使用说明";
        }
    } else {
        if (row == 0) {
            title = @"版本"; detail = @"1.5.0";
        } else if (row == 1) {
            title = @"适配设备"; detail = @"iPhone 6 · iOS 12.5.7";
        } else if (row == 2) {
            title = @"越狱环境恢复"; detail = @"重启后自动重载";
        } else {
            title = @"源码仓库"; detail = @"ZMzwzh/TrollStore12";
        }
    }
    [cell configureWithTitle:title detail:detail action:action];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            [self importTapped];
        } else if (indexPath.row == 1) {
            [self openAmethystTapped];
        } else if (indexPath.row == 2) {
            [[NSNotificationCenter defaultCenter] postNotificationName:TSIPAsChangedNotification object:nil];
            [self refreshAmethystStatus];
            [self refreshDaemonStatus];
        } else {
            [self helpTapped];
        }
    }
}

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
    self.tabBarController.selectedIndex = 0;
    [[NSNotificationCenter defaultCenter] postNotificationName:TSImportURLNotification object:url];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
}

- (void)openAmethystTapped {
    if (!self.amethystInstalled) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"未检测到 Amethyst"
                                                                   message:@"请把 Amethyst.ipa 导入本应用安装（永久有效、不会 7 天掉签），装好后回来点这里即可一键打开重新越狱。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
        return;
    }
    if (![[TSInstaller shared] openBundleIdentifier:TSAmethystBundleID]) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"无法打开 Amethyst"
                                                                   message:@"请在桌面手动打开 Amethyst，点一次 Jailbreak 即可。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

- (void)helpTapped {
    TSHelpViewController *vc = [[TSHelpViewController alloc] init];
    vc.helpText =
        @"【导入并安装 IPA】\n"
        @"· 在「应用」页点右上角 ＋，从「文件」选择 .ipa，读完后自动开始安装。\n"
        @"· 也可以用电脑助手（iTunes / 爱思助手）在「文件共享」里放入 IPA；或用 Filza 把 IPA 放到 /var/mobile/Documents/TrollStore，应用页会自动列出。\n"
        @"· 装好的应用永久保留在桌面，无需签名、不会过期。\n\n"
        @"【重启后怎么继续越狱】\n"
        @"· iOS 12 的内核漏洞必须在重启后由 Amethyst 触发一次，任何插件都无法代替这一步；未重新越狱前，越狱环境与伪签名应用都会失效。\n"
        @"· 打开 Amethyst 点一次 Jailbreak；越狱完成后约 15~30 秒内，本插件会自动重载安装服务并注销一次桌面，之后已安装的应用与巨魔商店都会恢复正常，不需要手动重启或重装。\n"
        @"· 把 Amethyst.ipa 也用本应用安装一份，Amethyst 永久不掉签，重启后随时可以点开重新越狱。\n\n"
        @"【注意】\n"
        @"· IPA 需未解密、未损坏，且支持 iOS 12 / arm64；App Store 加密包、要求 iOS 13+ 或没有 arm64 的 IPA 安装后启动会闪退（导入列表里会用橙色标注）。\n"
        @"· 已安装的应用在重启后无需越狱也能直接打开；只有「再装新 IPA」需要越狱处于激活状态。";
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

@end
