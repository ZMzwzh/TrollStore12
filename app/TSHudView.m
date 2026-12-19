#import "TSHudView.h"
#import "TSTheme.h"

static TSHudView *gHud = nil;

@interface TSHudView ()
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIView *card;
+ (void)hideNow;
@end

@implementation TSHudView

+ (void)hideNow {
    if (gHud != nil) {
        [gHud.spinner stopAnimating];
        [gHud removeFromSuperview];
        gHud = nil;
    }
}

+ (void)showWithText:(NSString *)text onView:(UIView *)view {
    void (^block)(void) = ^{
        [self hideNow];
        if (view == nil) {
            return;
        }
        TSHudView *hud = [[TSHudView alloc] initWithFrame:view.bounds];
        hud.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        hud.label.text = text;
        [hud.spinner startAnimating];
        [view addSubview:hud];
        gHud = hud;
    };
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

+ (void)hide {
    void (^block)(void) = ^{
        [self hideNow];
    };
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.58];
        self.userInteractionEnabled = YES;

        _card = [[UIView alloc] initWithFrame:CGRectZero];
        _card.backgroundColor = TSColor(0x241A44);
        _card.layer.cornerRadius = 16.0;
        [self addSubview:_card];

        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
        _spinner.color = [UIColor whiteColor];
        [_card addSubview:_spinner];

        _label = [[UILabel alloc] initWithFrame:CGRectZero];
        _label.textColor = [UIColor whiteColor];
        _label.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.numberOfLines = 2;
        [_card addSubview:_label];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = 232.0;
    CGFloat h = 136.0;
    self.card.frame = CGRectMake((self.bounds.size.width - w) / 2.0, (self.bounds.size.height - h) / 2.0 - 30.0, w, h);
    self.spinner.center = CGPointMake(w / 2.0, 48.0);
    self.label.frame = CGRectMake(14.0, 84.0, w - 28.0, 42.0);
}

@end
