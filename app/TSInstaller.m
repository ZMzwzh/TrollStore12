#import "TSInstaller.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>

// Declared with a private name so the compiler emits plain objc_msgSend calls; the real class is looked up at runtime.
@interface TSWorkspace : NSObject
- (BOOL)installApplication:(NSURL *)application withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options;
@end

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
    if (path.length == 0) {
        if (error) *error = TSMakeError(10, @"IPA 文件路径为空");
        return NO;
    }
    TSWorkspace *ws = (TSWorkspace *)TSDefaultWorkspace();
    if (ws == nil) {
        if (error) *error = TSMakeError(11, @"无法连接系统安装服务（LSApplicationWorkspace 不可用）");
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

    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    if (bundleID.length > 0) {
        options[@"CFBundleIdentifier"] = bundleID;
    }
    NSError *installErr = nil;
    BOOL ok = NO;
    @try {
        ok = [ws installApplication:[NSURL fileURLWithPath:tmpIPA] withOptions:options error:&installErr];
    } @catch (NSException *ex) {
        installErr = TSMakeError(14, [NSString stringWithFormat:@"安装时发生异常：%@", ex.reason ?: ex.name]);
    }
    [fm removeItemAtPath:dir error:nil];
    if (!ok) {
        if (error) *error = installErr ?: TSMakeError(15, @"系统拒绝了安装请求（installd 返回失败）");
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
    return [ws openApplicationWithBundleID:bundleID];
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
                *error = e ?: TSMakeError(22, @"卸载失败，可回到桌面长按图标删除");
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
