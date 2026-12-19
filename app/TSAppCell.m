#import "TSAppCell.h"
#import "TSTheme.h"

@interface TSAppCell ()
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *actionButton;
@property (nonatomic, copy) TSActionBlock actionBlock;
@property (nonatomic, assign) BOOL hasAction;
@end

@implementation TSAppCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = TS_BG;
        self.contentView.backgroundColor = TS_BG;
        self.selectionStyle = UITableViewCellSelectionStyleDefault;
        UIView *sel = [[UIView alloc] initWithFrame:CGRectZero];
        sel.backgroundColor = TS_CELL_SEL;
        self.selectedBackgroundView = sel;

        _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.layer.cornerRadius = 12.0;
        _iconView.clipsToBounds = YES;
        _iconView.backgroundColor = TSColor(0x241C3D);
        [self.contentView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _subtitleLabel.textColor = TS_SUBTEXT;
        _subtitleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self.contentView addSubview:_subtitleLabel];

        _actionButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _actionButton.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        [_actionButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _actionButton.backgroundColor = TS_ACCENT;
        _actionButton.layer.cornerRadius = 15.0;
        [_actionButton addTarget:self action:@selector(actionTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_actionButton];
    }
    return self;
}

- (void)configureWithInfo:(TSAppInfo *)info actionTitle:(NSString *)title actionBlock:(TSActionBlock)block {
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
    self.subtitleLabel.text = [parts componentsJoinedByString:@" · "];
    self.hasAction = title.length > 0;
    self.actionBlock = block;
    self.actionButton.hidden = !self.hasAction;
    [self.actionButton setTitle:title forState:UIControlStateNormal];
    [self setNeedsLayout];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.actionBlock = nil;
    self.iconView.image = nil;
}

- (void)actionTapped {
    if (self.actionBlock != nil) {
        self.actionBlock();
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat H = self.contentView.bounds.size.height;
    CGFloat W = self.contentView.bounds.size.width;
    self.iconView.frame = CGRectMake(16.0, (H - 52.0) / 2.0, 52.0, 52.0);
    CGFloat buttonW = self.hasAction ? 64.0 : 0.0;
    CGFloat rightEdge = W - 16.0 - (self.hasAction ? (buttonW + 12.0) : 0.0);
    self.actionButton.frame = CGRectMake(W - 16.0 - buttonW, (H - 30.0) / 2.0, buttonW, 30.0);
    CGFloat textX = 80.0;
    CGFloat textW = MAX(10.0, rightEdge - textX);
    self.titleLabel.frame = CGRectMake(textX, H / 2.0 - 21.0, textW, 21.0);
    self.subtitleLabel.frame = CGRectMake(textX, H / 2.0 + 2.0, textW, 17.0);
}

@end
