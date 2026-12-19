#import <UIKit/UIKit.h>

static inline UIColor *TSColor(uint32_t v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0
                           alpha:1.0];
}

// TrollStore-style light appearance (system grouped background, white cards, system blue accent).
#define TS_BG         TSColor(0xF2F2F7)
#define TS_CARD       [UIColor whiteColor]
#define TS_CARD_HL    TSColor(0xE9E9EE)
#define TS_SUBTEXT    TSColor(0x8E8E93)
#define TS_SEPARATOR  TSColor(0xE5E5EA)
#define TS_BLUE       TSColor(0x007AFF)
#define TS_RED        TSColor(0xFF3B30)
#define TS_ORANGE     TSColor(0xFF9500)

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

// Section header / footer label used by the grouped card tables.
static inline UILabel *TSMakeSectionLabel(NSString *text, CGFloat fontSize) {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.text = text;
    l.font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightRegular];
    l.textColor = TS_SUBTEXT;
    l.numberOfLines = 0;
    return l;
}

extern NSString *const TSIPAsChangedNotification;
extern NSString *const TSImportURLNotification;
