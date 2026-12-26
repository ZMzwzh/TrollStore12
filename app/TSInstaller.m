#import "TSInstaller.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <unistd.h>

// Declared with a private name so the compiler emits plain objc_msgSend calls; the real class is looked up at runtime.
@interface TSWorkspace : NSObject
- (BOOL)installApplication:(NSURL *)application withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)installApplication:(NSURL *)application withOptions:(NSDictionary *)options;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options;
@end

typedef int (*TSMobileInstallationInstallFn)(CFStringRef path, CFDictionaryRef options, void *callback, CFStringRef backpath);

static NSString *const kTSBaseDir = @"/var/mobile/Library/Caches/com.qwenwork.trollstore12";
static NSString *const kTSSpoolDir = @"/var/mobile/Library/Caches/com.qwenwork.trollstore12/spool";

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

#pragma mark - Root helper daemon job

// Hands a job to /usr/libexec/trollstore12d (root + mobileinstall SPI) through the spool directory.
// Returns the result dictionary, or nil when the daemon did not acknowledge the job within ackTimeout seconds.
- (NSDictionary *)runDaemonJob:(NSDictionary *)request ipaPath:(NSString *)ipaPath ackTimeout:(NSTimeInterval)ackTimeout resultTimeout:(NSTimeInterval)resultTimeout {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:kTSSpoolDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *jobDir = [kTSSpoolDir stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    if (![fm createDirectoryAtPath:jobDir withIntermediateDirectories:YES attributes:nil error:nil]) {
        return nil;
    }
    if (ipaPath.length > 0) {
        NSString *dst = [jobDir stringByAppendingPathComponent:@"app.ipa"];
        // A hardlink is instant and saves a full IPA copy. installd only removes the spool name after extracting,
        // so the original IPA in Documents/IPAs stays intact.
        int linked = link(ipaPath.fileSystemRepresentation, dst.fileSystemRepresentation);
        if (linked != 0) {
            if (![fm copyItemAtPath:ipaPath toPath:dst error:nil]) {
                [fm removeItemAtPath:jobDir error:nil];
                return nil;
            }
        }
    }
    NSMutableDictionary *req = [request mutableCopy];
    if (ipaPath.length > 0) {
        req[@"ipa"] = @"app.ipa";
    }
    if (![(NSDictionary *)req writeToFile:[jobDir stringByAppendingPathComponent:@"request.plist"] atomically:YES]) {
        [fm removeItemAtPath:jobDir error:nil];
        return nil;
    }
    NSString *ackPath = [jobDir stringByAppendingPathComponent:@"ack.plist"];
    NSString *resPath = [jobDir stringByAppendingPathComponent:@"result.plist"];

    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:ackTimeout];
    BOOL acked = NO;
    while ([deadline timeIntervalSinceNow] > 0) {
        if ([fm fileExistsAtPath:ackPath] || [fm fileExistsAtPath:resPath]) {
            acked = YES;
            break;
        }
        [NSThread sleepForTimeInterval:0.15];
    }
    if (!acked) {
        [fm removeItemAtPath:jobDir error:nil];
        return nil;
    }

    deadline = [NSDate dateWithTimeIntervalSinceNow:resultTimeout];
    NSDictionary *result = nil;
    while ([deadline timeIntervalSinceNow] > 0) {
        if ([fm fileExistsAtPath:resPath]) {
            result = [NSDictionary dictionaryWithContentsOfFile:resPath];
            if ([result isKindOfClass:[NSDictionary class]]) {
                break;
            }
        }
        [NSThread sleepForTimeInterval:0.2];
    }
    [fm removeItemAtPath:jobDir error:nil];
    if (![result isKindOfClass:[NSDictionary class]]) {
        return @{@"ok": @NO, @"message": @"后台安装服务没有返回结果（超时）"};
    }
    return result;
}

- (BOOL)pingDaemonWithTimeout:(NSTimeInterval)timeout {
    NSDictionary *res = [self runDaemonJob:@{@"cmd": @"ping"} ipaPath:nil ackTimeout:timeout resultTimeout:3.0];
    return res != nil && [res[@"ok"] boolValue];
}

- (BOOL)isArchMismatchMessage:(NSString *)msg {
    if (msg.length == 0) {
        return NO;
    }
    return [msg rangeOfString:@"matching arch" options:NSCaseInsensitiveSearch].location != NSNotFound ||
           [msg rangeOfString:@"FAT input" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

#pragma mark - Direct fallbacks

- (NSString *)directInstallIPA:(NSString *)tmpIPA bundleID:(NSString *)bundleID {
    NSMutableArray<NSString *> *log = [NSMutableArray array];
    NSDictionary *lsOptions = bundleID.length > 0 ? @{@"CFBundleIdentifier": bundleID} : @{};

    TSWorkspace *ws = (TSWorkspace *)TSDefaultWorkspace();
    if (ws != nil) {
        if ([ws respondsToSelector:@selector(installApplication:withOptions:error:)]) {
            NSError *e = nil;
            BOOL ok = NO;
            @try {
                ok = [ws installApplication:[NSURL fileURLWithPath:tmpIPA] withOptions:lsOptions error:&e];
            } @catch (NSException *ex) {
                e = TSMakeError(14, [NSString stringWithFormat:@"异常：%@", ex.reason ?: ex.name]);
            }
            if (ok) {
                return nil;
            }
            [log addObject:[NSString stringWithFormat:@"系统安装接口：%@", e.localizedDescription ?: @"返回失败"]];
        }
        if ([ws respondsToSelector:@selector(installApplication:withOptions:)]) {
            NSUInteger before = log.count;
            BOOL ok = NO;
            @try {
                ok = [ws installApplication:[NSURL fileURLWithPath:tmpIPA] withOptions:lsOptions];
            } @catch (NSException *ex) {
                [log addObject:[NSString stringWithFormat:@"系统安装接口(旧)：异常 %@", ex.reason ?: ex.name]];
            }
            if (ok) {
                return nil;
            }
            if (log.count == before) {
                [log addObject:@"系统安装接口(旧)：返回失败"];
            }
        }
    } else {
        [log addObject:@"LSApplicationWorkspace 不可用"];
    }

    void *h = dlopen("/System/Library/PrivateFrameworks/MobileInstallation.framework/MobileInstallation", RTLD_LAZY);
    if (h != NULL) {
        NSArray<NSDictionary *> *miOptionSets = @[@{@"ApplicationType": @"User", @"PackageType": @"Developer"},
                                                  @{@"ApplicationType": @"User"}];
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
                    dlclose(h);
                    return nil;
                }
            }
            [log addObject:[NSString stringWithFormat:@"MobileInstallationInstall 返回 %d", lastRet]];
        }
        TSMobileInstallationInstallFn mi2 = (TSMobileInstallationInstallFn)dlsym(h, "MobileInstallationInstallForLaunchServices");
        if (mi2 != NULL) {
            int r = -999;
            @try {
                r = mi2((__bridge CFStringRef)tmpIPA, (__bridge CFDictionaryRef)miOptionSets.firstObject, NULL, NULL);
            } @catch (NSException *ex) {
                r = -998;
            }
            if (r == 0) {
                dlclose(h);
                return nil;
            }
            [log addObject:[NSString stringWithFormat:@"MobileInstallationInstallForLaunchServices 返回 %d", r]];
        }
        dlclose(h);
    } else {
        [log addObject:@"MobileInstallation.framework 无法加载"];
    }
    return [log componentsJoinedByString:@"；"];
}

#pragma mark - Public API

- (BOOL)installIPAAtPath:(NSString *)path bundleIdentifier:(NSString *)bundleID error:(NSError **)error {
    if (path.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        if (error) *error = TSMakeError(10, @"找不到 IPA 文件");
        return NO;
    }

    // 1) Preferred path: root helper daemon (same environment as the official appinst tool).
    NSDictionary *daemonResult = [self runDaemonJob:@{@"cmd": @"install", @"bundleIdentifier": bundleID ?: @""}
                                            ipaPath:path
                                         ackTimeout:6.0
                                      resultTimeout:300.0];
    if (daemonResult != nil) {
        if ([daemonResult[@"ok"] boolValue]) {
            return YES;
        }
        NSString *msg = [daemonResult[@"message"] isKindOfClass:[NSString class]] ? daemonResult[@"message"] : @"";
        if (msg.length == 0) {
            msg = @"返回失败";
        }
        if ([self isArchMismatchMessage:msg]) {
            NSString *friendly = [NSString stringWithFormat:@"该 IPA 的架构与本机不兼容：iPhone 6 需要含 arm64 切片的二进制，仅 arm64e 或其它架构的包会被系统拒绝安装。请换用包含 arm64 的 IPA。\n系统原始报错：%@", msg];
            if (error) *error = TSMakeError(31, friendly);
            return NO;
        }
        if (error) *error = TSMakeError(30, [NSString stringWithFormat:@"后台安装服务：%@", msg]);
        return NO;
    }

    // 2) Daemon not running: try in-process system APIs.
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
    NSString *failDetail = [self directInstallIPA:tmpIPA bundleID:bundleID];
    [fm removeItemAtPath:dir error:nil];
    if (failDetail == nil) {
        return YES;
    }
    if (error) {
        if ([self isArchMismatchMessage:failDetail]) {
            *error = TSMakeError(31, [NSString stringWithFormat:@"该 IPA 的架构与本机不兼容（iPhone 6 需要 arm64 切片）。系统原始报错：%@", failDetail]);
        } else {
            *error = TSMakeError(15, [NSString stringWithFormat:@"后台安装服务未运行；%@", failDetail]);
        }
    }
    return NO;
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
    NSDictionary *daemonResult = [self runDaemonJob:@{@"cmd": @"uninstall", @"bundleIdentifier": bundleID}
                                            ipaPath:nil
                                         ackTimeout:3.0
                                      resultTimeout:40.0];
    if (daemonResult != nil) {
        if ([daemonResult[@"ok"] boolValue]) {
            return YES;
        }
        NSString *msg = [daemonResult[@"message"] isKindOfClass:[NSString class]] ? daemonResult[@"message"] : @"";
        if (error) *error = TSMakeError(22, [NSString stringWithFormat:@"%@（也可回到桌面长按图标删除）", msg.length > 0 ? msg : @"卸载失败"]);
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
