#import "TSInstaller.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>

// Declared with a private name so the compiler emits plain objc_msgSend calls; the real class is looked up at runtime.
@interface TSWorkspace : NSObject
- (BOOL)installApplication:(NSURL *)application withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)installApplication:(NSURL *)application withOptions:(NSDictionary *)options;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options;
@end

typedef int (*TSMobileInstallationInstallFn)(CFStringRef path, CFDictionaryRef options, void *callback, CFStringRef backpath);

static NSError *TSMakeError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"com.qwenwork.trollstore12" code:code userInfo:@{NSLocalizedDescriptionKey: message ?: @"未知错误"}];
}

static id TSDefaultWorkspace(void) {
    Class cls = NSClassFromString(@"LSApplicationWorkspace");
    if (cls == nil) {
        dlopen("/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_LAZY);
        cls = NSClassFromString(@"LSApplicationWorkspace");
    }
    if (cls == nil) {
        return nil;
    }
    return ((id (*)(id, SEL))objc_msgSend)(cls, sel_registerName("defaultWorkspace"));
}

@implementation TSInstaller

+ (instancetype)shared {
    static TSInstaller *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[TSInstaller alloc] init];
    });
    return shared;
}

- (BOOL)installIPAAtPath:(NSString *)path bundleIdentifier:(NSString *)bundleID error:(NSError **)error {
    if (path.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        if (error) *error = TSMakeError(10, @"找不到 IPA 文件");
        return NO;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"ts12-install-%@", NSUUID.UUID.UUIDString]];
    NSError *fsErr = nil;
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&fsErr]) {
        if (error) *error = fsErr ?: TSMakeError(12, @"无法创建临时目录");
        return NO;
    }
    NSString *fileName = path.lastPathComponent.length > 0 ? path.lastPathComponent : @"app.ipa";
    NSString *tmpIPA = [dir stringByAppendingPathComponent:fileName];
    NSError *copyErr = nil;
    if (![fm copyItemAtPath:path toPath:tmpIPA error:&copyErr]) {
        [fm removeItemAtPath:dir error:nil];
        if (error) *error = copyErr ?: TSMakeError(13, @"复制 IPA 到临时目录失败，请检查存储空间");
        return NO;
    }

    NSDictionary *lsOptions = bundleID.length > 0 ? @{@"CFBundleIdentifier": bundleID} : @{};
    NSMutableArray<NSString *> *log = [NSMutableArray array];
    BOOL ok = NO;

    TSWorkspace *ws = (TSWorkspace *)TSDefaultWorkspace();
    if (ws != nil) {
        if ([ws respondsToSelector:@selector(installApplication:withOptions:error:)]) {
            NSError *e = nil;
            @try {
                ok = [ws installApplication:[NSURL fileURLWithPath:tmpIPA] withOptions:lsOptions error:&e];
            } @catch (NSException *ex) {
                e = TSMakeError(14, [NSString stringWithFormat:@"异常：%@", ex.reason ?: ex.name]);
            }
            if (!ok) {
                [log addObject:[NSString stringWithFormat:@"系统安装接口：%@", e.localizedDescription ?: @"返回失败"]];
            }
        }
        if (!ok && [ws respondsToSelector:@selector(installApplication:withOptions:)]) {
            NSUInteger before = log.count;
            @try {
                ok = [ws installApplication:[NSURL fileURLWithPath:tmpIPA] withOptions:lsOptions];
            } @catch (NSException *ex) {
                [log addObject:[NSString stringWithFormat:@"系统安装接口(旧)：异常 %@", ex.reason ?: ex.name]];
            }
            if (!ok && log.count == before) {
                [log addObject:@"系统安装接口(旧)：返回失败"];
            }
        }
    } else {
        [log addObject:@"LSApplicationWorkspace 不可用"];
    }

    if (!ok) {
        void *h = dlopen("/System/Library/PrivateFrameworks/MobileInstallation.framework/MobileInstallation", RTLD_LAZY);
        if (h != NULL) {
            NSArray<NSDictionary *> *miOptionSets = @[@{@"ApplicationType": @"User", @"PackageType": @"Developer"},
                                                      @{@"ApplicationType": @"User"}];
            NSDictionary *miOptions = miOptionSets.firstObject;
            TSMobileInstallationInstallFn mi = (TSMobileInstallationInstallFn)dlsym(h, "MobileInstallationInstall");
            if (mi != NULL) {
                int lastRet = -999;
                for (NSDictionary *opts in miOptionSets) {
                    int r = -999;
                    @try {
                        r = mi((__bridge CFStringRef)tmpIPA, (__bridge CFDictionaryRef)opts, NULL, (__bridge CFStringRef)tmpIPA);
                    } @catch (NSException *ex) {
                        r = -998;
                    }
                    lastRet = r;
                    if (r == 0) {
                        ok = YES;
                        break;
                    }
                }
                if (!ok) {
                    [log addObject:[NSString stringWithFormat:@"MobileInstallationInstall 返回 %d", lastRet]];
                }
            } else {
                [log addObject:@"MobileInstallationInstall 符号不存在"];
            }
            if (!ok) {
                TSMobileInstallationInstallFn mi2 = (TSMobileInstallationInstallFn)dlsym(h, "MobileInstallationInstallForLaunchServices");
                if (mi2 != NULL) {
                    int r = -999;
                    @try {
                        r = mi2((__bridge CFStringRef)tmpIPA, (__bridge CFDictionaryRef)miOptions, NULL, NULL);
                    } @catch (NSException *ex) {
                        r = -998;
                    }
                    if (r == 0) {
                        ok = YES;
                    } else {
                        [log addObject:[NSString stringWithFormat:@"MobileInstallationInstallForLaunchServices 返回 %d", r]];
                    }
                }
            }
            dlclose(h);
        } else {
            [log addObject:@"MobileInstallation.framework 无法加载"];
        }
    }

    [fm removeItemAtPath:dir error:nil];
    if (!ok) {
        NSString *msg = [log componentsJoinedByString:@"；"];
        if (error) *error = TSMakeError(15, msg.length > 0 ? msg : @"系统拒绝了安装请求");
        return NO;
    }
    return YES;
}

- (BOOL)openBundleIdentifier:(NSString *)bundleID {
    if (bundleID.length == 0) {
        return NO;
    }
    TSWorkspace *ws = (TSWorkspace *)TSDefaultWorkspace();
    if (ws == nil) {
        return NO;
    }
    @try {
        return [ws openApplicationWithBundleID:bundleID];
    } @catch (NSException *ex) {
        return NO;
    }
}

- (BOOL)uninstallBundleIdentifier:(NSString *)bundleID error:(NSError **)error {
    if (bundleID.length == 0) {
        if (error) *error = TSMakeError(20, @"应用标识为空");
        return NO;
    }
    TSWorkspace *ws = (TSWorkspace *)TSDefaultWorkspace();
    if (ws == nil) {
        if (error) *error = TSMakeError(21, @"系统服务不可用");
        return NO;
    }
    @try {
        if ([ws respondsToSelector:@selector(uninstallApplication:withOptions:error:)]) {
            NSError *e = nil;
            BOOL ok = [ws uninstallApplication:bundleID withOptions:@{} error:&e];
            if (!ok && error) {
                *error = TSMakeError(22, [NSString stringWithFormat:@"%@（也可回到桌面长按图标删除）", e.localizedDescription ?: @"卸载失败"]);
            }
            return ok;
        }
        if ([ws respondsToSelector:@selector(uninstallApplication:withOptions:)]) {
            BOOL ok = [ws uninstallApplication:bundleID withOptions:@{}];
            if (!ok && error) {
                *error = TSMakeError(23, @"卸载失败，可回到桌面长按图标删除");
            }
            return ok;
        }
        if (error) *error = TSMakeError(24, @"当前系统不支持应用内卸载，请回到桌面长按图标删除");
        return NO;
    } @catch (NSException *ex) {
        if (error) *error = TSMakeError(25, [NSString stringWithFormat:@"卸载时发生异常：%@", ex.reason ?: ex.name]);
        return NO;
    }
}

@end
