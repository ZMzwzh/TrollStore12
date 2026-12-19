#import "TSAppDelegate.h"
#import "TSTheme.h"
#import "TSIPAListViewController.h"
#import "TSSettingsViewController.h"

NSString *const TSIPAsChangedNotification = @"TSIPAsChangedNotification";
NSString *const TSImportURLNotification = @"TSImportURLNotification";

@implementation TSAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [self configureAppearance];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = TS_BG;

    TSIPAListViewController *appsVC = [[TSIPAListViewController alloc] init];
    UINavigationController *nav1 = [[UINavigationController alloc] initWithRootViewController:appsVC];
    UIImage *appsIcon = [[UIImage imageNamed:@"TabApps"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    nav1.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"应用" image:appsIcon tag:0];

    TSSettingsViewController *settingsVC = [[TSSettingsViewController alloc] init];
    UINavigationController *nav2 = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    UIImage *settingsIcon = [[UIImage imageNamed:@"TabSettings"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    nav2.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"设置" image:settingsIcon tag:1];

    UITabBarController *tab = [[UITabBarController alloc] init];
    tab.viewControllers = @[nav1, nav2];
    tab.tabBar.barTintColor = [UIColor whiteColor];
    tab.tabBar.translucent = NO;
    tab.tabBar.tintColor = TS_BLUE;
    tab.tabBar.unselectedItemTintColor = TS_SUBTEXT;
    tab.tabBar.barStyle = UIBarStyleDefault;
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
    UINavigationBar *nav = [UINavigationBar appearance];
    nav.barTintColor = [UIColor whiteColor];
    nav.translucent = NO;
    nav.tintColor = TS_BLUE;
    nav.barStyle = UIBarStyleDefault;
    nav.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor blackColor],
                                NSFontAttributeName: [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold]};
    nav.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [UIColor blackColor],
                                     NSFontAttributeName: [UIFont systemFontOfSize:34.0 weight:UIFontWeightBold]};

    UITabBar *tb = [UITabBar appearance];
    tb.barTintColor = [UIColor whiteColor];
    tb.translucent = NO;
    tb.tintColor = TS_BLUE;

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
    BOOL scoped = [url startAccessingSecurityScopedResource];
    __block BOOL ok = NO;
    NSFileCoordinator *fc = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    NSURL *dstURL = [NSURL fileURLWithPath:dest];
    [fc coordinateReadingItemAtURL:url options:NSFileCoordinatorReadingWithoutChanges error:NULL byAccessor:^(NSURL *newURL) {
        NSError *e = nil;
        if ([fm copyItemAtURL:newURL toURL:dstURL error:&e]) {
            ok = YES;
            return;
        }
        NSData *data = [NSData dataWithContentsOfURL:newURL options:NSDataReadingMappedIfSafe error:&e];
        if (data != nil && [data writeToURL:dstURL options:NSDataWritingAtomic error:&e]) {
            ok = YES;
        }
    }];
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
