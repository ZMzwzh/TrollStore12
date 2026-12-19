#import "TPPrefsLoader.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

@implementation TPEntry
@end

static char kTPBundleAssocKey;

static void TPEnsurePreferencesLoaded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Load Preferences.framework globally first so PSListController symbols resolve for the bundles we dlopen.
        dlopen("/System/Library/PrivateFrameworks/Preferences.framework/Preferences", RTLD_LAZY | RTLD_GLOBAL);
        dlopen("/usr/lib/libprefs.dylib", RTLD_LAZY | RTLD_GLOBAL);
    });
}

// Runtime subclass of PSListController that serves a Root.plist from a temporary bundle (for pure-plist pages).
static Class TPInlineControllerClass(void) {
    static Class cls = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class base = NSClassFromString(@"PSListController");
        if (base == Nil) {
            return;
        }
        Class existing = NSClassFromString(@"TPInlinePrefsController");
        if (existing != Nil) {
            cls = existing;
            return;
        }
        cls = objc_allocateClassPair(base, "TPInlinePrefsController", 0);
        if (cls == Nil) {
            return;
        }
        IMP bundleImp = imp_implementationWithBlock(^NSBundle *(id me) {
            return objc_getAssociatedObject(me, &kTPBundleAssocKey);
        });
        class_addMethod(cls, @selector(bundle), bundleImp, "@@:");
        IMP specsImp = imp_implementationWithBlock(^id(id me) {
            id specs = ((id (*)(id, SEL, id, id))objc_msgSend)(me, sel_registerName("loadSpecifiersFromPlistName:target:"), @"Root", me);
            return specs;
        });
        class_addMethod(cls, @selector(specifiers), specsImp, "@@:");
        objc_registerClassPair(cls);
    });
    return cls;
}

static NSBundle *TPMakeInlineBundle(NSArray *items, NSString *title) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"tp-inline-%@", NSUUID.UUID.UUIDString]];
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]) {
        return nil;
    }
    NSDictionary *info = @{@"CFBundleIdentifier": @"com.qwenwork.tweaksettings.inline",
                           @"CFBundleName": @"InlinePrefs",
                           @"CFBundlePackageType": @"BNDL",
                           @"CFBundleExecutable": @"InlinePrefs",
                           @"CFBundleVersion": @"1.0"};
    [info writeToFile:[dir stringByAppendingPathComponent:@"Info.plist"] atomically:YES];
    NSMutableDictionary *root = [NSMutableDictionary dictionary];
    root[@"items"] = items ?: @[];
    if (title.length > 0) {
        root[@"title"] = title;
    }
    [root writeToFile:[dir stringByAppendingPathComponent:@"Root.plist"] atomically:YES];
    return [NSBundle bundleWithPath:dir];
}

static NSError *TPMakeError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"com.qwenwork.tweaksettings" code:code userInfo:@{NSLocalizedDescriptionKey: message ?: @"未知错误"}];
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
        NSString *exe = [info objectForKey:@"CFBundleExecutable"];
        if (![exe isKindOfClass:[NSString class]] || exe.length == 0 || ![fm fileExistsAtPath:[path stringByAppendingPathComponent:exe]]) {
            continue;
        }
        TPEntry *e = [[TPEntry alloc] init];
        e.bundlePath = path;
        id bid = [info objectForKey:@"CFBundleIdentifier"];
        e.detail = [bid isKindOfClass:[NSString class]] && [(NSString *)bid length] > 0 ? (NSString *)bid : item;
        id name = [info objectForKey:@"CFBundleDisplayName"];
        if (![name isKindOfClass:[NSString class]] || [(NSString *)name length] == 0) {
            name = [info objectForKey:@"CFBundleName"];
        }
        if (![name isKindOfClass:[NSString class]] || [(NSString *)name length] == 0) {
            name = [item stringByDeletingPathExtension];
        }
        e.name = (NSString *)name;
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
    TPEnsurePreferencesLoaded();
    if (NSClassFromString(@"PSListController") == Nil) {
        if (error) *error = TPMakeError(50, @"系统缺少 Preferences 框架，无法显示设置面板。");
        return nil;
    }
    UIViewController *vc = nil;
    if (entry.isInline) {
        Class cls = TPInlineControllerClass();
        if (cls == Nil) {
            if (error) *error = TPMakeError(51, @"无法创建设置面板控制器。");
            return nil;
        }
        NSBundle *bundle = TPMakeInlineBundle(entry.inlineItems, entry.name);
        if (bundle == nil) {
            if (error) *error = TPMakeError(52, @"无法准备设置面板资源。");
            return nil;
        }
        id obj = nil;
        NSString *failReason = nil;
        @try {
            obj = [[cls alloc] init];
        } @catch (NSException *ex) {
            failReason = ex.reason ?: ex.name;
        }
        if (obj == nil) {
            if (error) *error = TPMakeError(53, [NSString stringWithFormat:@"初始化设置面板失败：%@", failReason ?: @"未知错误"]);
            return nil;
        }
        objc_setAssociatedObject(obj, &kTPBundleAssocKey, bundle, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([(id)obj respondsToSelector:@selector(setTitle:)]) {
            [(id)obj setTitle:entry.name];
        }
        vc = (UIViewController *)obj;
    } else {
        NSBundle *bundle = [NSBundle bundleWithPath:entry.bundlePath];
        if (bundle == nil) {
            if (error) *error = TPMakeError(54, @"无法读取这个插件的设置包。");
            return nil;
        }
        NSError *loadErr = nil;
        if (![bundle isLoaded] && ![bundle loadAndReturnError:&loadErr]) {
            if (error) *error = TPMakeError(55, [NSString stringWithFormat:@"加载设置包失败：%@", loadErr.localizedDescription ?: @"未知错误"]);
            return nil;
        }
        Class cls = [bundle principalClass];
        if (cls == Nil) {
            id clsName = [[bundle infoDictionary] objectForKey:@"NSPrincipalClass"];
            if ([clsName isKindOfClass:[NSString class]]) {
                cls = NSClassFromString((NSString *)clsName);
            }
        }
        if (cls == Nil) {
            if (error) *error = TPMakeError(56, @"设置包里找不到界面类（NSPrincipalClass）。");
            return nil;
        }
        id obj = nil;
        @try {
            obj = [[cls alloc] init];
        } @catch (NSException *ex) {
            if (error) *error = TPMakeError(57, [NSString stringWithFormat:@"初始化设置界面失败：%@", ex.reason ?: ex.name]);
            return nil;
        }
        if (![obj isKindOfClass:[UIViewController class]]) {
            if (error) *error = TPMakeError(58, @"这个设置包的入口不是界面控制器。");
            return nil;
        }
        vc = (UIViewController *)obj;
        if (vc.title.length == 0) {
            vc.title = entry.name;
        }
    }

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    if (vc.navigationItem.leftBarButtonItem == nil) {
        vc.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                            target:nav
                                                                                            action:@selector(tpDismissSelf)];
    }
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
