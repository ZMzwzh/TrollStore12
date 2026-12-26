#import "TSAppInfo.h"
#import "TSZipReader.h"
#import <sys/stat.h>

static NSCache *TSIconCache(void) {
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 160;
    });
    return cache;
}

static NSString *TSStringValue(NSDictionary *dict, NSString *key) {
    id v = [dict objectForKey:key];
    return [v isKindOfClass:[NSString class]] ? (NSString *)v : nil;
}

static uint32_t TSInfoBE32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

static uint32_t TSInfoLE32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void TSScanThinMachO(const uint8_t *p, size_t avail, BOOL *hasArm64, BOOL *hasArm64e, BOOL *encrypted) {
    if (avail < 32) {
        return;
    }
    uint32_t magic = TSInfoLE32(p);
    BOOL is64 = (magic == 0xfeedfacf);
    if (!is64 && magic != 0xfeedface) {
        return;
    }
    uint32_t cputype = TSInfoLE32(p + 4);
    if (cputype == 0x0100000c) {
        *hasArm64 = YES;        // arm64: runs on iPhone 6 (A8)
    } else if (cputype == 0x0200000c) {
        *hasArm64e = YES;       // arm64e: only A12 and newer
    }
    if (!is64) {
        return;
    }
    uint32_t ncmds = TSInfoLE32(p + 16);
    size_t off = 32;
    for (uint32_t i = 0; i < ncmds; i++) {
        if (off + 8 > avail) {
            break;
        }
        uint32_t cmd = TSInfoLE32(p + off);
        uint32_t cmdsize = TSInfoLE32(p + off + 4);
        if (cmdsize < 8) {
            break;
        }
        if ((cmd == 0x2C || cmd == 0x21) && off + 20 <= avail) {
            uint32_t cryptid = TSInfoLE32(p + off + 16);
            if (cryptid != 0) {
                *encrypted = YES;
            }
        }
        off += cmdsize;
    }
}

static void TSAnalyzeMachO(NSData *data, BOOL *checked, BOOL *hasArm64, BOOL *hasArm64e, BOOL *encrypted) {
    *checked = NO;
    *hasArm64 = NO;
    *hasArm64e = NO;
    *encrypted = NO;
    if (data.length < 32) {
        return;
    }
    const uint8_t *p = (const uint8_t *)data.bytes;
    size_t len = data.length;
    uint32_t be = TSInfoBE32(p);
    if (be == 0xcafebabe || be == 0xcafebabf) {
        uint32_t n = TSInfoBE32(p + 4);
        *checked = YES;
        if (n > 64) {
            n = 64;
        }
        for (uint32_t i = 0; i < n; i++) {
            size_t e = 8 + (size_t)i * 20;
            if (e + 20 > len) {
                break;
            }
            uint32_t cputype = TSInfoBE32(p + e);
            uint32_t offset = TSInfoBE32(p + e + 8);
            if (cputype == 0x0100000c || cputype == 0x0200000c) {
                if (cputype == 0x0100000c) {
                    *hasArm64 = YES;
                } else {
                    *hasArm64e = YES;
                }
                if ((size_t)offset + 32 <= len) {
                    TSScanThinMachO(p + offset, len - offset, hasArm64, hasArm64e, encrypted);
                }
            }
        }
        return;
    }
    uint32_t le = TSInfoLE32(p);
    if (le == 0xfeedfacf || le == 0xfeedface) {
        *checked = YES;
        TSScanThinMachO(p, len, hasArm64, hasArm64e, encrypted);
    }
}

static void TSFillBinaryInfo(TSAppInfo *ai, NSData *prefix) {
    if (prefix.length < 32) {
        return;
    }
    BOOL checked = NO, hasArm64 = NO, hasArm64e = NO, encrypted = NO;
    TSAnalyzeMachO(prefix, &checked, &hasArm64, &hasArm64e, &encrypted);
    ai.binaryChecked = checked;
    ai.encrypted = encrypted;
    ai.noArm64 = checked && !hasArm64;
    ai.arm64eOnly = checked && !hasArm64 && hasArm64e;
}

static NSArray<NSString *> *TSIconBaseNames(NSDictionary *info) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    id iconsDict = [info objectForKey:@"CFBundleIcons"];
    if ([iconsDict isKindOfClass:[NSDictionary class]]) {
        id primary = [(NSDictionary *)iconsDict objectForKey:@"CFBundlePrimaryIcon"];
        if ([primary isKindOfClass:[NSDictionary class]]) {
            id files = [(NSDictionary *)primary objectForKey:@"CFBundleIconFiles"];
            if ([files isKindOfClass:[NSArray class]]) {
                [names addObjectsFromArray:(NSArray *)files];
            }
        }
    }
    id legacy = [info objectForKey:@"CFBundleIconFiles"];
    if ([legacy isKindOfClass:[NSArray class]]) {
        [names addObjectsFromArray:(NSArray *)legacy];
    }
    NSString *iconName = TSStringValue(info, @"CFBundleIconName");
    if (iconName.length > 0) {
        [names addObject:iconName];
    }
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id n in names) {
        if (![n isKindOfClass:[NSString class]]) {
            continue;
        }
        NSString *s = [(NSString *)n lowercaseString];
        if (s.length > 0 && ![seen containsObject:s]) {
            [seen addObject:s];
            [result addObject:s];
        }
    }
    return result;
}

static NSString *TSSelectIconFile(NSArray<NSString *> *fileNames, NSDictionary *info) {
    NSMutableDictionary<NSString *, NSString *> *byLower = [NSMutableDictionary dictionary];
    for (NSString *f in fileNames) {
        if (![f isKindOfClass:[NSString class]]) {
            continue;
        }
        if ([[f.pathExtension lowercaseString] isEqualToString:@"png"]) {
            [byLower setObject:f forKey:[f lowercaseString]];
        }
    }
    if (byLower.count == 0) {
        return nil;
    }
    NSArray<NSString *> *bases = TSIconBaseNames(info);
    for (NSInteger i = (NSInteger)bases.count - 1; i >= 0; i--) {
        NSString *base = bases[(NSUInteger)i];
        NSArray<NSString *> *suffixes = @[@"@2x.png", @"@3x.png", @".png"];
        for (NSString *suffix in suffixes) {
            NSString *cand = [base stringByAppendingString:suffix];
            NSString *hit = [byLower objectForKey:cand];
            if (hit != nil) {
                return hit;
            }
        }
    }
    NSString *best = nil;
    int bestScore = -1000;
    for (NSString *low in byLower) {
        if (![low containsString:@"icon"]) {
            continue;
        }
        int score = 0;
        if ([low containsString:@"60x60@2x"]) {
            score += 120;
        } else if ([low containsString:@"60x60@3x"]) {
            score += 110;
        } else if ([low containsString:@"60x60"]) {
            score += 100;
        } else if ([low containsString:@"@2x"]) {
            score += 60;
        } else if ([low containsString:@"@3x"]) {
            score += 55;
        }
        if ([low hasPrefix:@"appicon"]) {
            score += 30;
        }
        if ([low containsString:@"small"] || [low containsString:@"settings"] || [low containsString:@"notification"] ||
            [low containsString:@"spotlight"] || [low containsString:@"20x20"] || [low containsString:@"29x29"] ||
            [low containsString:@"40x40"]) {
            score -= 80;
        }
        if (score > bestScore) {
            bestScore = score;
            best = [byLower objectForKey:low];
        }
    }
    return best;
}

static TSAppInfo *TSInfoFromPlist(NSDictionary *info, NSString *path) {
    if (![info isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    TSAppInfo *ai = [[TSAppInfo alloc] init];
    ai.path = path;
    NSString *bid = TSStringValue(info, @"CFBundleIdentifier");
    ai.bundleIdentifier = bid ?: @"";
    NSString *name = TSStringValue(info, @"CFBundleDisplayName");
    if (name.length == 0) {
        name = TSStringValue(info, @"CFBundleName");
    }
    if (name.length == 0) {
        name = bid.length > 0 ? bid : [path.lastPathComponent stringByDeletingPathExtension];
    }
    ai.name = name;
    NSString *ver = TSStringValue(info, @"CFBundleShortVersionString");
    if (ver.length == 0) {
        ver = TSStringValue(info, @"CFBundleVersion");
    }
    ai.version = ver ?: @"";
    ai.minimumOS = TSStringValue(info, @"MinimumOSVersion") ?: @"";
    return ai;
}

@implementation TSAppInfo

+ (instancetype)infoForIPAAtPath:(NSString *)path {
    if (path.length == 0) {
        return nil;
    }
    TSZipReader *zip = [[TSZipReader alloc] initWithPath:path];
    if (zip == nil) {
        return nil;
    }
    TSZipEntry *infoEntry = nil;
    NSString *appDir = nil;
    for (TSZipEntry *e in zip.entries) {
        NSArray<NSString *> *c = [e.name pathComponents];
        if (c.count == 3 && [c[0] isEqualToString:@"Payload"] && [c[2] isEqualToString:@"Info.plist"]) {
            infoEntry = e;
            appDir = [NSString stringWithFormat:@"Payload/%@", c[1]];
            break;
        }
    }
    if (infoEntry == nil || appDir == nil) {
        return nil;
    }
    NSData *plistData = [zip dataForEntry:infoEntry maxSize:3 * 1024 * 1024];
    if (plistData == nil) {
        return nil;
    }
    id obj = [NSPropertyListSerialization propertyListWithData:plistData options:0 format:NULL error:NULL];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary *info = (NSDictionary *)obj;
    TSAppInfo *ai = TSInfoFromPlist(info, path);
    if (ai == nil) {
        return nil;
    }

    struct stat st;
    if (stat(path.fileSystemRepresentation, &st) == 0) {
        ai.fileSize = (unsigned long long)st.st_size;
        ai.modificationDate = (NSTimeInterval)st.st_mtimespec.tv_sec;
    }

    // Inspect the main executable header: detect App Store encrypted IPAs and missing arm64 slices.
    NSString *exeName = TSStringValue(info, @"CFBundleExecutable");
    if (exeName.length > 0) {
        TSZipEntry *exeEntry = [zip entryNamed:[appDir stringByAppendingPathComponent:exeName]];
        if (exeEntry != nil) {
            NSData *exePrefix = [zip prefixOfEntry:exeEntry maxBytes:256 * 1024];
            TSFillBinaryInfo(ai, exePrefix);
        }
    }

    NSString *prefix = [appDir stringByAppendingString:@"/"];
    NSMutableArray<NSString *> *topFiles = [NSMutableArray array];
    for (TSZipEntry *e in zip.entries) {
        if ([e.name hasPrefix:prefix]) {
            NSString *rest = [e.name substringFromIndex:prefix.length];
            if (rest.length > 0 && ![rest containsString:@"/"] && [[rest.pathExtension lowercaseString] isEqualToString:@"png"]) {
                [topFiles addObject:rest];
            }
        }
    }
    NSString *iconFile = TSSelectIconFile(topFiles, info);
    if (iconFile.length > 0) {
        NSString *key = [NSString stringWithFormat:@"ipa|%@|%@|%lld", path, iconFile, (long long)ai.fileSize];
        UIImage *cached = [TSIconCache() objectForKey:key];
        if (cached != nil) {
            ai.icon = cached;
        } else {
            TSZipEntry *iconEntry = [zip entryNamed:[prefix stringByAppendingString:iconFile]];
            NSData *iconData = [zip dataForEntry:iconEntry maxSize:4 * 1024 * 1024];
            if (iconData != nil) {
                ai.icon = [UIImage imageWithData:iconData];
                if (ai.icon != nil) {
                    [TSIconCache() setObject:ai.icon forKey:key];
                }
            }
        }
    }
    return ai;
}

+ (instancetype)infoForAppBundleAtPath:(NSString *)appPath {
    if (appPath.length == 0) {
        return nil;
    }
    NSString *plistPath = [appPath stringByAppendingPathComponent:@"Info.plist"];
    NSData *data = [NSData dataWithContentsOfFile:plistPath options:NSDataReadingMappedIfSafe error:nil];
    if (data == nil) {
        return nil;
    }
    id obj = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary *info = (NSDictionary *)obj;
    TSAppInfo *ai = TSInfoFromPlist(info, appPath);
    if (ai == nil) {
        return nil;
    }
    NSString *bundleExe = TSStringValue(info, @"CFBundleExecutable");
    if (bundleExe.length > 0) {
        NSString *exePath = [appPath stringByAppendingPathComponent:bundleExe];
        NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:exePath];
        if (fh != nil) {
            NSData *exePrefix = nil;
            @try {
                exePrefix = [fh readDataOfLength:256 * 1024];
            } @catch (NSException *ex) {
                exePrefix = nil;
            }
            [fh closeFile];
            TSFillBinaryInfo(ai, exePrefix);
        }
    }

    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:appPath error:nil];
    NSString *iconFile = TSSelectIconFile(files, info);
    if (iconFile.length > 0) {
        NSString *iconPath = [appPath stringByAppendingPathComponent:iconFile];
        struct stat st;
        long long mtime = 0;
        if (stat(iconPath.fileSystemRepresentation, &st) == 0) {
            mtime = (long long)st.st_mtimespec.tv_sec;
        }
        NSString *key = [NSString stringWithFormat:@"app|%@|%@|%lld", appPath, iconFile, mtime];
        UIImage *cached = [TSIconCache() objectForKey:key];
        if (cached != nil) {
            ai.icon = cached;
        } else {
            NSData *iconData = [NSData dataWithContentsOfFile:iconPath options:NSDataReadingMappedIfSafe error:nil];
            if (iconData != nil) {
                ai.icon = [UIImage imageWithData:iconData];
                if (ai.icon != nil) {
                    [TSIconCache() setObject:ai.icon forKey:key];
                }
            }
        }
    }
    return ai;
}

+ (NSArray<TSAppInfo *> *)installedUserApps {
    NSMutableArray<TSAppInfo *> *result = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *root = @"/var/containers/Bundle/Application";
    NSArray<NSString *> *subs = [fm contentsOfDirectoryAtPath:root error:nil];
    for (NSString *sub in subs) {
        if ([sub hasPrefix:@"."]) {
            continue;
        }
        NSString *subPath = [root stringByAppendingPathComponent:sub];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:subPath isDirectory:&isDir] || !isDir) {
            continue;
        }
        NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:subPath error:nil];
        for (NSString *item in items) {
            if (![[item.pathExtension lowercaseString] isEqualToString:@"app"]) {
                continue;
            }
            TSAppInfo *ai = [self infoForAppBundleAtPath:[subPath stringByAppendingPathComponent:item]];
            if (ai.bundleIdentifier.length > 0) {
                [result addObject:ai];
            }
            break;
        }
    }
    [result sortUsingComparator:^NSComparisonResult(TSAppInfo *a, TSAppInfo *b) {
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return result;
}

@end
