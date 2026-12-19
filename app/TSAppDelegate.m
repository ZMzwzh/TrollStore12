#import "TSAppDelegate.h"
#import "TSTheme.h"
#import "TSIPAListViewController.h"
#import "TSInstalledViewController.h"

NSString *const TSIPAsChangedNotification = @"TSIPAsChangedNotification";

@implementation TSAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [self configureAppearance];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = TS_BG;

    TSIPAListViewController *ipaVC = [[TSIPAListViewController alloc] init];
    UINavigationController *nav1 = [[UINavigationController alloc] initWithRootViewController:ipaVC];
    nav1.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"IPA 安装" image:nil tag:0];

    TSInstalledViewController *instVC = [[TSInstalledViewController alloc] init];
    UINavigationController *nav2 = [[UINavigationController alloc] initWithRootViewController:instVC];
    nav2.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"已安装" image:nil tag:1];

    UITabBarController *tab = [[UITabBarController alloc] init];
    tab.viewControllers = @[nav1, nav2];
    tab.tabBar.barTintColor = TS_BAR;
    tab.tabBar.translucent = NO;
    tab.tabBar.tintColor = TS_ACCENT;
    tab.tabBar.unselectedItemTintColor = TSColor(0x8E86AE);
    tab.tabBar.barStyle = UIBarStyleBlack;
    tab.view.backgroundColor = TS_BG;

    self.window.rootViewController = tab;
    [self.window makeKeyAndVisible];

    NSURL *url = [launchOptions objectForKey:UIApplicationLaunchOptionsURLKey];
    if ([url isKindOfClass:[NSURL class]]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self handleIncomingURL:(NSURL *)url];
        });
    }
    return YES;
}

- (void)configureAppearance {
    UIColor *bar = TS_BAR;
    UINavigationBar *nav = [UINavigationBar appearance];
    nav.barTintColor = bar;
    nav.translucent = NO;
    nav.tintColor = [UIColor whiteColor];
    nav.barStyle = UIBarStyleBlack;
    nav.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor],
                                NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]};
    nav.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor],
                                     NSFontAttributeName: [UIFont systemFontOfSize:30 weight:UIFontWeightBold]};

    UITabBar *tb = [UITabBar appearance];
    tb.barTintColor = bar;
    tb.translucent = NO;
    tb.tintColor = TS_ACCENT;

    UITableView *tv = [UITableView appearance];
    tv.backgroundColor = TS_BG;
}

- (BOOL)handleIncomingURL:(NSURL *)url {
    if (![url isKindOfClass:[NSURL class]] || !url.isFileURL) {
        return NO;
    }
    if (![[url.pathExtension lowercaseString] isEqualToString:@"ipa"]) {
        return NO;
    }
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *ipaDir = [docs stringByAppendingPathComponent:@"IPAs"];
    [fm createDirectoryAtPath:ipaDir withIntermediateDirectories:YES attributes:nil error:nil];

    NSString *name = url.lastPathComponent.length > 0 ? url.lastPathComponent : @"imported.ipa";
    NSString *dest = [ipaDir stringByAppendingPathComponent:name];
    NSString *base = name.stringByDeletingPathExtension;
    NSString *ext = name.pathExtension;
    NSInteger i = 1;
    while ([fm fileExistsAtPath:dest]) {
        dest = [ipaDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%ld.%@", base, (long)i++, ext]];
    }
    NSError *err = nil;
    BOOL ok = [fm copyItemAtPath:url.path toPath:dest error:&err];
    if (scoped) {
        [url stopAccessingSecurityScopedResource];
    }
    if (ok) {
        if ([url.path containsString:@"/Documents/Inbox/"]) {
            [fm removeItemAtPath:url.path error:nil];
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:TSIPAsChangedNotification object:nil];
    }
    return ok;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url options:(NSDictionary *)options {
    return [self handleIncomingURL:url];
}

- (BOOL)application:(UIApplication *)application handleOpenURL:(NSURL *)url {
    return [self handleIncomingURL:url];
}

@end
