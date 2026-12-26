#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <unistd.h>
#import <spawn.h>
#import <sys/stat.h>
#import <sys/sysctl.h>
#import <sys/wait.h>

// TrollStore12 root helper daemon.
// 1) After every (re)jailbreak it reloads installd once so AppSyncUnified-installd.dylib is injected again.
// 2) It processes IPA install / uninstall jobs from the app's spool directory using root + mobileinstall SPI,
//    the same environment the official "appinst" CLI uses.

static NSString *const kBaseDir = @"/var/mobile/Library/Caches/com.qwenwork.trollstore12";
static NSString *const kSpoolDir = @"/var/mobile/Library/Caches/com.qwenwork.trollstore12/spool";
static NSString *const kMarkPath = @"/var/mobile/Library/Caches/com.qwenwork.trollstore12/repaired_boot";

@interface TSWorkspace : NSObject
- (BOOL)installApplication:(NSURL *)application withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)uninstallApplication:(NSString *)applicationIdentifier withOptions:(NSDictionary *)options;
@end

static void TSKill(NSString *name) {
    if (name.length == 0) {
        return;
    }
    pid_t pid = 0;
    const char *argv[] = {"/usr/bin/killall", "-9", name.UTF8String, NULL};
    int rc = posix_spawn(&pid, "/usr/bin/killall", NULL, NULL, (char *const *)argv, NULL);
    if (rc != 0) {
        const char *argv2[] = {"/bin/killall", "-9", name.UTF8String, NULL};
        posix_spawn(&pid, "/bin/killall", NULL, NULL, (char *const *)argv2, NULL);
    }
    if (pid > 0) {
        int st = 0;
        waitpid(pid, &st, 0);
    }
}

static NSString *TSBootTimeString(void) {
    struct timeval tv;
    size_t len = sizeof(tv);
    int mib[2] = {CTL_KERN, KERN_BOOTTIME};
    if (sysctl(mib, 2, &tv, &len, NULL, 0) == 0) {
        return [NSString stringWithFormat:@"%lld", (long long)tv.tv_sec];
    }
    return nil;
}

static id TSDefaultWorkspace(void) {
    Class cls = NSClassFromString(@"LSApplicationWorkspace");
    if (cls == Nil) {
        static void *mcs = NULL;
        if (mcs == NULL) {
            mcs = dlopen("/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_LAZY | RTLD_GLOBAL);
        }
        cls = NSClassFromString(@"LSApplicationWorkspace");
    }
    if (cls == Nil) {
        return nil;
    }
    return ((id (*)(id, SEL))objc_msgSend)(cls, sel_registerName("defaultWorkspace"));
}

static NSString *TSInstallIPA(NSString *ipaPath, NSString *bundleID, BOOL *okOut) {
    *okOut = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:ipaPath]) {
        return @"找不到 IPA 文件";
    }
    id ws = TSDefaultWorkspace();
    if (ws == nil) {
        return @"LSApplicationWorkspace 不可用";
    }
    NSDictionary *opts = bundleID.length > 0 ? @{@"CFBundleIdentifier": bundleID} : @{};
    NSError *err = nil;
    BOOL ok = NO;
    @try {
        ok = [(TSWorkspace *)ws installApplication:[NSURL fileURLWithPath:ipaPath] withOptions:opts error:&err];
    } @catch (NSException *ex) {
        return [NSString stringWithFormat:@"异常：%@", ex.reason ?: ex.name];
    }
    *okOut = ok;
    if (!ok) {
        return err.localizedDescription ?: @"返回失败";
    }
    return nil;
}

static NSString *TSUninstallApp(NSString *bundleID, BOOL *okOut) {
    *okOut = NO;
    if (bundleID.length == 0) {
        return @"应用标识为空";
    }
    id ws = TSDefaultWorkspace();
    if (ws == nil) {
        return @"LSApplicationWorkspace 不可用";
    }
    NSError *err = nil;
    BOOL ok = NO;
    @try {
        TSWorkspace *w = (TSWorkspace *)ws;
        if ([w respondsToSelector:@selector(uninstallApplication:withOptions:error:)]) {
            ok = [w uninstallApplication:bundleID withOptions:@{} error:&err];
        } else if ([w respondsToSelector:@selector(uninstallApplication:withOptions:)]) {
            ok = [w uninstallApplication:bundleID withOptions:@{}];
        } else {
            return @"系统不支持卸载接口";
        }
    } @catch (NSException *ex) {
        return [NSString stringWithFormat:@"异常：%@", ex.reason ?: ex.name];
    }
    *okOut = ok;
    if (!ok) {
        return err.localizedDescription ?: @"卸载失败";
    }
    return nil;
}

static void TSRepairIfNeeded(void) {
    // Rootfs is read-only while jailed: nothing to do.
    NSString *probe = [NSString stringWithFormat:@"/private/.ts12d_probe_%d", (int)getpid()];
    int fd = open(probe.fileSystemRepresentation, O_CREAT | O_WRONLY | O_TRUNC, 0644);
    if (fd < 0) {
        return;
    }
    close(fd);
    unlink(probe.fileSystemRepresentation);

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *boot = TSBootTimeString();
    if (boot.length > 0) {
        NSString *old = [NSString stringWithContentsOfFile:kMarkPath encoding:NSUTF8StringEncoding error:nil];
        old = [old stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([old isEqualToString:boot]) {
            return;
        }
    } else if ([fm fileExistsAtPath:@"/tmp/.ts12d_repaired"]) {
        return;
    }

    // Give Amethyst a moment to finish its own post-jailbreak steps, then reload installd once.
    sleep(3);
    TSKill(@"installd");
    usleep(400000);
    TSKill(@"mobile_installation_proxy");
    if (boot.length > 0) {
        [[boot stringByAppendingString:@"\n"] writeToFile:kMarkPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        chown(kMarkPath.fileSystemRepresentation, 501, 501);
    } else {
        [@"" writeToFile:@"/tmp/.ts12d_repaired" atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

static void TSRunProc(NSString *path, NSArray<NSString *> *args, BOOL withBaseHook) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm isExecutableFileAtPath:path]) {
        return;
    }
    pid_t pid = 0;
    const char *argv[10];
    int i = 0;
    argv[i++] = path.UTF8String;
    for (NSString *a in args) {
        if (i >= 9) {
            break;
        }
        argv[i++] = a.UTF8String;
    }
    argv[i] = NULL;
    char *envp[4];
    int e = 0;
    envp[e++] = (char *)"PATH=/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin";
    envp[e++] = (char *)"HOME=/var/mobile";
    if (withBaseHook && [fm fileExistsAtPath:@"/usr/lib/base_hook.dylib"]) {
        envp[e++] = (char *)"DYLD_INSERT_LIBRARIES=/usr/lib/base_hook.dylib";
    }
    envp[e] = NULL;
    if (posix_spawn(&pid, path.UTF8String, NULL, NULL, (char *const *)argv, envp) == 0 && pid > 0) {
        int st = 0;
        waitpid(pid, &st, 0);
    }
}

static void TSRefreshIconCache(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm isExecutableFileAtPath:@"/usr/bin/uicache"]) {
        // Same way Amethyst itself refreshes the icon cache (uicache --all with the jailbreak base hook).
        TSRunProc(@"/usr/bin/uicache", @[@"--all"], YES);
    } else {
        TSKill(@"SpringBoard");
    }
}

static void TSProcessJobs(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:kSpoolDir error:nil];
    for (NSString *name in entries) {
        if ([name hasPrefix:@"."]) {
            continue;
        }
        NSString *jobDir = [kSpoolDir stringByAppendingPathComponent:name];
        NSString *reqPath = [jobDir stringByAppendingPathComponent:@"request.plist"];
        NSString *resPath = [jobDir stringByAppendingPathComponent:@"result.plist"];
        NSString *ackPath = [jobDir stringByAppendingPathComponent:@"ack.plist"];

        if ([fm fileExistsAtPath:resPath]) {
            // Finished job: remove leftovers older than one hour (in case the app never cleaned up).
            NSDictionary *attrs = [fm attributesOfItemAtPath:resPath error:nil];
            NSDate *mdate = [attrs objectForKey:NSFileModificationDate];
            if (mdate != nil && -[mdate timeIntervalSinceNow] > 3600.0) {
                [fm removeItemAtPath:jobDir error:nil];
            }
            continue;
        }
        NSDictionary *req = [NSDictionary dictionaryWithContentsOfFile:reqPath];
        if (![req isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        if (![fm fileExistsAtPath:ackPath]) {
            [@{@"pid": @(getpid())} writeToFile:ackPath atomically:YES];
        }
        NSString *cmd = [req objectForKey:@"cmd"];
        NSString *message = nil;
        BOOL ok = NO;
        if ([cmd isEqualToString:@"install"]) {
            NSString *ipa = [req objectForKey:@"ipa"];
            if (![ipa isKindOfClass:[NSString class]] || ipa.length == 0) {
                ipa = @"app.ipa";
            }
            NSString *ipaPath = [jobDir stringByAppendingPathComponent:ipa];
            NSString *bid = [req objectForKey:@"bundleIdentifier"];
            if (![bid isKindOfClass:[NSString class]]) {
                bid = @"";
            }
            message = TSInstallIPA(ipaPath, bid, &ok);
        } else if ([cmd isEqualToString:@"uninstall"]) {
            NSString *bid = [req objectForKey:@"bundleIdentifier"];
            message = TSUninstallApp([bid isKindOfClass:[NSString class]] ? bid : @"", &ok);
        } else if ([cmd isEqualToString:@"ping"]) {
            ok = YES;
        } else {
            message = @"未知指令";
        }
        NSDictionary *result = @{@"ok": @(ok), @"message": message ?: @""};
        [result writeToFile:resPath atomically:YES];
        if (ok && [cmd isEqualToString:@"install"]) {
            // Runs after the result is handed back, so the app does not wait for the icon refresh.
            TSRefreshIconCache();
        }
    }
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath:kSpoolDir withIntermediateDirectories:YES attributes:nil error:nil];
        chown(kBaseDir.fileSystemRepresentation, 501, 501);
        chown(kSpoolDir.fileSystemRepresentation, 501, 501);
        chmod(kSpoolDir.fileSystemRepresentation, 0755);
        NSString *pidPath = [kBaseDir stringByAppendingPathComponent:@"trollstore12d.pid"];
        NSString *pidText = [NSString stringWithFormat:@"%d\n", (int)getpid()];
        [pidText writeToFile:pidPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        chown(pidPath.fileSystemRepresentation, 501, 501);
        TSRepairIfNeeded();
        for (;;) {
            @autoreleasepool {
                TSProcessJobs();
            }
            usleep(250 * 1000);
        }
    }
    return 0;
}
