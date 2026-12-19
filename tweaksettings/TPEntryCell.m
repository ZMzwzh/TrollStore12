#import "TPEntryCell.h"
#import "TPTheme.h"
#import <QuartzCore/QuartzCore.h>

@interface TPEntryCell ()
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *chevronLabel;
@property (nonatomic, strong) UIView *separator;
@end

@implementation TPEntryCell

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
        _iconView.image = [UIImage imageNamed:@"PrefIcon"];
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

        _chevronLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _chevronLabel.text = @"›";
        _chevronLabel.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightMedium];
        _chevronLabel.textColor = TSColor(0xC7C7CC);
        _chevronLabel.textAlignment = NSTextAlignmentCenter;
        [_cardView addSubview:_chevronLabel];

        _separator = [[UIView alloc] initWithFrame:CGRectZero];
        _separator.backgroundColor = TS_SEPARATOR;
        [_cardView addSubview:_separator];
    }
    return self;
}

- (void)configureWithEntry:(TPEntry *)entry {
    self.titleLabel.text = entry.name;
    self.subtitleLabel.text = entry.detail;
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.cardView.backgroundColor = highlighted ? TS_CARD_HL : TS_CARD;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.cardView.backgroundColor = TS_CARD;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    self.cardView.frame = CGRectMake(16.0, 0.0, W - 32.0, H);
    CGFloat cardW = W - 32.0;

    self.iconView.frame = CGRectMake(12.0, (H - 44.0) / 2.0, 44.0, 44.0);
    self.chevronLabel.frame = CGRectMake(cardW - 12.0 - 12.0, (H - 28.0) / 2.0, 12.0, 28.0);
    CGFloat tx = 12.0 + 44.0 + 12.0;
    CGFloat tw = MAX(10.0, cardW - 12.0 - 12.0 - 4.0 - tx);
    self.titleLabel.frame = CGRectMake(tx, H / 2.0 - 20.0, tw, 21.0);
    self.subtitleLabel.frame = CGRectMake(tx, H / 2.0 + 2.0, tw, 16.0);

    BOOL last = (self.position == 3 || self.position == 0);
    self.separator.hidden = last;
    self.separator.frame = CGRectMake(tx, H - 0.5, MAX(0.0, cardW - tx), 0.5);

    if (self.position == 1) {
        self.cardView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    } else if (self.position == 3) {
        self.cardView.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    } else if (self.position == 2) {
        self.cardView.layer.maskedCorners = 0;
    } else {
        self.cardView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    }
}

@end
