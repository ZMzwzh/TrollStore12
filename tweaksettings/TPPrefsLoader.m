#import "TPPrefsLoader.h"
#import "TPSpecItem.h"
#import "TPSpecListViewController.h"

@implementation TPEntry
@end

static NSError *TPMakeError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"com.qwenwork.tweaksettings" code:code userInfo:@{NSLocalizedDescriptionKey: message ?: @"未知错误"}];
}

// Finds Root.plist inside a preference bundle and fills plistPath / supported.
static void TPInspectBundleEntry(TPEntry *e, NSString *bundleIdentifier) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:e.bundlePath error:nil];
    NSString *found = nil;
    for (NSString *name in items) {
        if ([[name lowercaseString] isEqualToString:@"root.plist"]) {
            found = [e.bundlePath stringByAppendingPathComponent:name];
            break;
        }
    }
    if (found == nil) {
        NSString *alt = [e.bundlePath stringByAppendingPathComponent:@"Resources/Root.plist"];
        if ([fm fileExistsAtPath:alt]) {
            found = alt;
        }
    }
    e.plistPath = found;
    e.supported = (found != nil);
    NSString *bid = bundleIdentifier.length > 0 ? bundleIdentifier : e.detail;
    if ([bid hasSuffix:@".prefs"]) {
        e.fallbackDomain = [bid substringToIndex:bid.length - 6];
    } else {
        e.fallbackDomain = bid;
    }
    if (!e.supported) {
        e.detail = [NSString stringWithFormat:@"%@ · 非标准 plist 面板，暂不支持", e.detail ?: @""];
    }
}

@implementation TPPrefsLoader

+ (NSArray<TPEntry *> *)scanEntries {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<TPEntry *> *result = [NSMutableArray array];
    NSMutableDictionary<NSString *, TPEntry *> *byBundleName = [NSMutableDictionary dictionary];
    NSString *prefDir = @"/Library/PreferenceBundles";

    // 1) Preference bundles (/Library/PreferenceBundles/*.bundle)
    for (NSString *item in [fm contentsOfDirectoryAtPath:prefDir error:nil]) {
        if ([item hasPrefix:@"."] || ![[item.pathExtension lowercaseString] isEqualToString:@"bundle"]) {
            continue;
        }
        NSString *path = [prefDir stringByAppendingPathComponent:item];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[path stringByAppendingPathComponent:@"Info.plist"]];
        if (![info isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        TPEntry *e = [[TPEntry alloc] init];
        e.bundlePath = path;
        id bid = [info objectForKey:@"CFBundleIdentifier"];
        NSString *bundleIdentifier = [bid isKindOfClass:[NSString class]] ? (NSString *)bid : item;
        e.detail = bundleIdentifier;
        id name = [info objectForKey:@"CFBundleDisplayName"];
        if (![name isKindOfClass:[NSString class]] || [(NSString *)name length] == 0) {
            name = [info objectForKey:@"CFBundleName"];
        }
        if (![name isKindOfClass:[NSString class]] || [(NSString *)name length] == 0) {
            name = [item stringByDeletingPathExtension];
        }
        e.name = (NSString *)name;
        TPInspectBundleEntry(e, bundleIdentifier);
        [result addObject:e];
        byBundleName[[item stringByDeletingPathExtension]] = e;
    }

    // 2) PreferenceLoader plists: either link to a bundle or carry inline "items" (pure-plist pages).
    NSString *plDir = @"/Library/PreferenceLoader/Preferences";
    for (NSString *item in [fm contentsOfDirectoryAtPath:plDir error:nil]) {
        if ([item hasPrefix:@"."] || ![[item.pathExtension lowercaseString] isEqualToString:@"plist"]) {
            continue;
        }
        NSDictionary *pl = [NSDictionary dictionaryWithContentsOfFile:[plDir stringByAppendingPathComponent:item]];
        if (![pl isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        id entryObj = [pl objectForKey:@"entry"];
        NSArray *entries = [entryObj isKindOfClass:[NSArray class]] ? (NSArray *)entryObj : (entryObj ? @[entryObj] : @[]);
        for (id obj in entries) {
            if (![obj isKindOfClass:[NSDictionary class]]) {
                continue;
            }
            NSDictionary *d = (NSDictionary *)obj;
            id labelObj = [d objectForKey:@"label"];
            NSString *label = [labelObj isKindOfClass:[NSString class]] ? (NSString *)labelObj : nil;
            id bundleObj = [d objectForKey:@"bundle"];
            id itemsObj = [d objectForKey:@"items"];
            if ([bundleObj isKindOfClass:[NSString class]] && [(NSString *)bundleObj length] > 0) {
                NSString *key = [[(NSString *)bundleObj lastPathComponent] stringByDeletingPathExtension];
                TPEntry *e = [byBundleName objectForKey:key];
                if (e == nil) {
                    NSString *path = [prefDir stringByAppendingPathComponent:[key stringByAppendingString:@".bundle"]];
                    if (![fm fileExistsAtPath:path]) {
                        continue;
                    }
                    e = [[TPEntry alloc] init];
                    e.bundlePath = path;
                    e.detail = key;
                    e.name = key;
                    TPInspectBundleEntry(e, key);
                    [result addObject:e];
                    [byBundleName setObject:e forKey:key];
                }
                if (label.length > 0) {
                    e.name = label;
                }
            } else if ([itemsObj isKindOfClass:[NSArray class]] && [(NSArray *)itemsObj count] > 0) {
                TPEntry *e = [[TPEntry alloc] init];
                e.isInline = YES;
                e.inlineItems = (NSArray *)itemsObj;
                e.name = label.length > 0 ? label : [item stringByDeletingPathExtension];
                e.detail = @"PreferenceLoader 面板";
                e.supported = YES;
                [result addObject:e];
            }
        }
    }

    [result sortUsingComparator:^NSComparisonResult(TPEntry *a, TPEntry *b) {
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return result;
}

+ (UIViewController *)controllerForEntry:(TPEntry *)entry error:(NSError **)error {
    if (!entry.supported) {
        if (error) *error = TPMakeError(70, @"这个插件的设置面板不是标准的 plist 形式（缺少 Root.plist），暂时无法在独立应用里显示。可以改用插件自带的设置入口。");
        return nil;
    }
    NSArray<TPSpecItem *> *items = nil;
    NSString *title = entry.name;
    if (entry.isInline) {
        items = [TPSpecItem itemsFromArray:entry.inlineItems fallbackDomain:nil error:error];
    } else {
        items = [TPSpecItem itemsFromPlistAtPath:entry.plistPath fallbackDomain:entry.fallbackDomain title:&title error:error];
    }
    if (items == nil) {
        return nil;
    }
    TPSpecListViewController *vc = [[TPSpecListViewController alloc] initWithTitle:(title.length > 0 ? title : entry.name) items:items];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    vc.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                        target:nav
                                                                                        action:@selector(tpDismissSelf)];
    return nav;
}

@end

@interface UIViewController (TPDismiss)
- (void)tpDismissSelf;
@end

@implementation UIViewController (TPDismiss)
- (void)tpDismissSelf {
    [self.presentingViewController dismissViewControllerAnimated:YES completion:nil];
}
@end
