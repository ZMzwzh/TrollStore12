#import "TSAppCell.h"
#import "TSTheme.h"
#import <QuartzCore/QuartzCore.h>

@interface TSAppCell ()
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *actionButton;
@property (nonatomic, strong) UILabel *chevronLabel;
@property (nonatomic, strong) UIView *separator;
@property (nonatomic, copy) TSActionBlock actionBlock;
@property (nonatomic, assign) BOOL hasButton;
@property (nonatomic, assign) BOOL hasChevron;
@end

@implementation TSAppCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.backgroundColor = TS_CARD;
        _cardView.layer.cornerRadius = 11.0;
        _cardView.layer.masksToBounds = YES;
        [self.contentView addSubview:_cardView];

        _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.layer.cornerRadius = 10.0;
        _iconView.clipsToBounds = YES;
        _iconView.backgroundColor = TSColor(0xE9E9EE);
        [_cardView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightRegular];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_cardView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _subtitleLabel.textColor = TS_SUBTEXT;
        _subtitleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [_cardView addSubview:_subtitleLabel];

        _actionButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _actionButton.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        [_actionButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _actionButton.backgroundColor = TS_BLUE;
        _actionButton.layer.cornerRadius = 15.0;
        [_actionButton addTarget:self action:@selector(actionTapped) forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_actionButton];

        _chevronLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _chevronLabel.text = @"›";
        _chevronLabel.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightMedium];
        _chevronLabel.textColor = TSColor(0xC7C7CC);
        _chevronLabel.textAlignment = NSTextAlignmentCenter;
        _chevronLabel.hidden = YES;
        [_cardView addSubview:_chevronLabel];

        _separator = [[UIView alloc] initWithFrame:CGRectZero];
        _separator.backgroundColor = TS_SEPARATOR;
        [_cardView addSubview:_separator];

        _position = TSCellPositionSingle;
    }
    return self;
}

- (void)configureWithInfo:(TSAppInfo *)info
              buttonTitle:(NSString *)buttonTitle
                  chevron:(BOOL)chevron
              actionBlock:(TSActionBlock)block {
    self.iconView.image = info.icon ?: [UIImage imageNamed:@"PlaceholderIcon"];
    self.titleLabel.text = info.name;

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (info.bundleIdentifier.length > 0) {
        [parts addObject:info.bundleIdentifier];
    }
    if (info.version.length > 0) {
        [parts addObject:[@"v" stringByAppendingString:info.version]];
    }
    if (info.fileSize > 0) {
        [parts addObject:TSFormatSize(info.fileSize)];
    }
    BOOL warn = NO;
    if (TSRequiresNewerOS(info.minimumOS)) {
        warn = YES;
        [parts addObject:[NSString stringWithFormat:@"需 iOS %@", info.minimumOS]];
    }
    if (info.encrypted) {
        warn = YES;
        [parts addObject:@"未解密·启动会闪退"];
    } else if (info.noArm64) {
        warn = YES;
        [parts addObject:info.arm64eOnly ? @"仅 arm64e·不兼容" : @"无 arm64·不兼容"];
    }
    self.subtitleLabel.text = [parts componentsJoinedByString:@" · "];
    self.subtitleLabel.textColor = warn ? TS_ORANGE : TS_SUBTEXT;

    self.hasButton = buttonTitle.length > 0;
    self.hasChevron = chevron && !self.hasButton;
    self.actionBlock = block;
    [self.actionButton setTitle:buttonTitle ?: @"" forState:UIControlStateNormal];
    [self setNeedsLayout];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.actionBlock = nil;
    self.iconView.image = nil;
    self.cardView.backgroundColor = TS_CARD;
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.cardView.backgroundColor = highlighted ? TS_CARD_HL : TS_CARD;
}

- (void)actionTapped {
    if (self.actionBlock != nil) {
        self.actionBlock();
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    self.cardView.frame = CGRectMake(16.0, 0.0, W - 32.0, H);
    CGFloat cardW = W - 32.0;

    self.iconView.frame = CGRectMake(12.0, (H - 44.0) / 2.0, 44.0, 44.0);

    CGFloat contentRight = cardW - 12.0;
    if (self.hasButton) {
        self.actionButton.hidden = NO;
        self.chevronLabel.hidden = YES;
        self.actionButton.frame = CGRectMake(cardW - 12.0 - 64.0, (H - 30.0) / 2.0, 64.0, 30.0);
        contentRight = cardW - 12.0 - 64.0 - 10.0;
    } else if (self.hasChevron) {
        self.actionButton.hidden = YES;
        self.chevronLabel.hidden = NO;
        self.chevronLabel.frame = CGRectMake(cardW - 12.0 - 12.0, (H - 28.0) / 2.0, 12.0, 28.0);
        contentRight = cardW - 12.0 - 12.0 - 4.0;
    } else {
        self.actionButton.hidden = YES;
        self.chevronLabel.hidden = YES;
    }

    CGFloat tx = 12.0 + 44.0 + 12.0;
    CGFloat tw = MAX(10.0, contentRight - tx);
    self.titleLabel.frame = CGRectMake(tx, H / 2.0 - 20.0, tw, 21.0);
    self.subtitleLabel.frame = CGRectMake(tx, H / 2.0 + 2.0, tw, 16.0);

    self.separator.hidden = (self.position == TSCellPositionBottom || self.position == TSCellPositionSingle);
    self.separator.frame = CGRectMake(tx, H - 0.5, MAX(0.0, cardW - tx), 0.5);

    if (self.position == TSCellPositionTop) {
        self.cardView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    } else if (self.position == TSCellPositionBottom) {
        self.cardView.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    } else if (self.position == TSCellPositionMiddle) {
        self.cardView.layer.maskedCorners = 0;
    } else {
        self.cardView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    }
}

@end
