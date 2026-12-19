#import "TPAppDelegate.h"
#import "TPTheme.h"
#import "TPPrefsViewController.h"

@implementation TPAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    UINavigationBar *nav = [UINavigationBar appearance];
    nav.barTintColor = [UIColor whiteColor];
    nav.translucent = NO;
    nav.tintColor = TS_BLUE;
    nav.barStyle = UIBarStyleDefault;
    nav.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor blackColor],
                                NSFontAttributeName: [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold]};
    nav.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [UIColor blackColor],
                                     NSFontAttributeName: [UIFont systemFontOfSize:34.0 weight:UIFontWeightBold]};
    [UITableView appearance].backgroundColor = TS_BG;

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = TS_BG;

    TPPrefsViewController *vc = [[TPPrefsViewController alloc] init];
    UINavigationController *rootNav = [[UINavigationController alloc] initWithRootViewController:vc];
    rootNav.navigationBar.prefersLargeTitles = YES;
    self.window.rootViewController = rootNav;
    [self.window makeKeyAndVisible];
    return YES;
}

@end
