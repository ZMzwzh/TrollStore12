#import <UIKit/UIKit.h>

static inline UIColor *TSColor(uint32_t v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0
                           alpha:1.0];
}

#define TS_BG         TSColor(0x0F0B1E)
#define TS_BAR        TSColor(0x15102A)
#define TS_CARD       TSColor(0x1B1433)
#define TS_CELL_SEL   TSColor(0x1E1638)
#define TS_ACCENT     TSColor(0x8B6CFF)
#define TS_SUBTEXT    TSColor(0x9C93BD)
#define TS_SEPARATOR  TSColor(0x261E42)
#define TS_WARN       TSColor(0xFFB454)

static inline NSString *TSFormatSize(unsigned long long bytes) {
    if (bytes >= 1073741824ULL) {
        return [NSString stringWithFormat:@"%.2f GB", bytes / 1073741824.0];
    }
    if (bytes >= 1048576ULL) {
        return [NSString stringWithFormat:@"%.1f MB", bytes / 1048576.0];
    }
    if (bytes >= 1024ULL) {
        return [NSString stringWithFormat:@"%.0f KB", bytes / 1024.0];
    }
    return [NSString stringWithFormat:@"%llu B", bytes];
}

// YES when the IPA requires a system newer than this device (iOS 12.5.7).
static inline BOOL TSRequiresNewerOS(NSString *minimumOS) {
    if (minimumOS.length == 0) {
        return NO;
    }
    return [minimumOS compare:@"12.5.7" options:NSNumericSearch] == NSOrderedDescending;
}

extern NSString *const TSIPAsChangedNotification;
