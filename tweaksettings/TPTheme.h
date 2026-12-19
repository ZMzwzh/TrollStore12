#import <UIKit/UIKit.h>

static inline UIColor *TSColor(uint32_t v) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0
                           alpha:1.0];
}

#define TS_BG         TSColor(0xF2F2F7)
#define TS_CARD       [UIColor whiteColor]
#define TS_CARD_HL    TSColor(0xE9E9EE)
#define TS_SUBTEXT    TSColor(0x8E8E93)
#define TS_SEPARATOR  TSColor(0xE5E5EA)
#define TS_BLUE       TSColor(0x007AFF)
#define TS_ORANGE     TSColor(0xFF9500)

static inline UILabel *TSMakeSectionLabel(NSString *text, CGFloat fontSize) {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.text = text;
    l.font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightRegular];
    l.textColor = TS_SUBTEXT;
    l.numberOfLines = 0;
    return l;
}
