#import "TPSpecListViewController.h"
#import "TPTheme.h"
#import <objc/runtime.h>

#pragma mark - Row cells

@interface TPSwitchRowCell : UITableViewCell
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UISwitch *switchView;
- (void)configureTitle:(NSString *)title on:(BOOL)on changed:(void (^)(BOOL on))changed;
@end

@implementation TPSwitchRowCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont systemFontOfSize:17.0];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.numberOfLines = 2;
        [self.contentView addSubview:_titleLabel];
        _switchView = [[UISwitch alloc] initWithFrame:CGRectZero];
        _switchView.onTintColor = TS_BLUE;
        [_switchView addTarget:self action:@selector(switchChanged) forControlEvents:UIControlEventValueChanged];
        [self.contentView addSubview:_switchView];
    }
    return self;
}
- (void)configureTitle:(NSString *)title on:(BOOL)on changed:(void (^)(BOOL))changed {
    self.titleLabel.text = title;
    [self.switchView setOn:on animated:NO];
    objc_setAssociatedObject(self, @selector(switchChanged), changed, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [self setNeedsLayout];
}
- (void)switchChanged {
    void (^block)(BOOL) = objc_getAssociatedObject(self, @selector(switchChanged));
    if (block) block(self.switchView.isOn);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width, H = self.contentView.bounds.size.height;
    CGFloat sw = self.switchView.bounds.size.width;
    self.switchView.frame = CGRectMake(W - 16.0 - sw, (H - 31.0) / 2.0, sw, 31.0);
    self.titleLabel.frame = CGRectMake(16.0, 0.0, MAX(10.0, W - 16.0 - sw - 8.0 - 16.0), H);
}
@end

@interface TPSliderRowCell : UITableViewCell
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UISlider *slider;
@end

@implementation TPSliderRowCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont systemFontOfSize:16.0];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.numberOfLines = 2;
        [self.contentView addSubview:_titleLabel];
        _slider = [[UISlider alloc] initWithFrame:CGRectZero];
        _slider.minimumTrackTintColor = TS_BLUE;
        _slider.continuous = NO;
        [_slider addTarget:self action:@selector(sliderChanged) forControlEvents:UIControlEventValueChanged];
        [self.contentView addSubview:_slider];
    }
    return self;
}
- (void)configureTitle:(NSString *)title value:(double)value min:(double)mn max:(double)mx changed:(void (^)(double v))changed {
    self.titleLabel.text = title;
    self.slider.minimumValue = mn;
    self.slider.maximumValue = mx > mn ? mx : mn + 1.0;
    self.slider.value = value;
    objc_setAssociatedObject(self, @selector(sliderChanged), changed, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [self setNeedsLayout];
}
- (void)sliderChanged {
    void (^block)(double) = objc_getAssociatedObject(self, @selector(sliderChanged));
    if (block) block((double)self.slider.value);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width, H = self.contentView.bounds.size.height;
    CGFloat titleW = MIN(190.0, W * 0.48);
    self.titleLabel.frame = CGRectMake(16.0, 0.0, titleW, H);
    self.slider.frame = CGRectMake(16.0 + titleW + 10.0, (H - 30.0) / 2.0, MAX(80.0, W - (16.0 + titleW + 10.0) - 16.0), 30.0);
}
@end

@interface TPListRowCell : UITableViewCell
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *valueLabel;
- (void)configureTitle:(NSString *)title value:(NSString *)value;
@end

@implementation TPListRowCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont systemFontOfSize:17.0];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLabel];
        _valueLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _valueLabel.font = [UIFont systemFontOfSize:16.0];
        _valueLabel.textColor = TS_SUBTEXT;
        _valueLabel.textAlignment = NSTextAlignmentRight;
        _valueLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_valueLabel];
    }
    return self;
}
- (void)configureTitle:(NSString *)title value:(NSString *)value {
    self.titleLabel.text = title;
    self.valueLabel.text = value;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width, H = self.contentView.bounds.size.height;
    CGFloat maxValueW = W * 0.46;
    CGSize sz = [self.valueLabel sizeThatFits:CGSizeMake(maxValueW, H)];
    CGFloat vw = MIN(sz.width, maxValueW);
    self.valueLabel.frame = CGRectMake(W - 8.0 - vw, 0.0, vw, H);
    self.titleLabel.frame = CGRectMake(16.0, 0.0, MAX(10.0, W - 16.0 - vw - 16.0), H);
}
@end

@interface TPTextRowCell : UITableViewCell <UITextFieldDelegate>
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UITextField *textField;
@end

@implementation TPTextRowCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont systemFontOfSize:17.0];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLabel];
        _textField = [[UITextField alloc] initWithFrame:CGRectZero];
        _textField.font = [UIFont systemFontOfSize:16.0];
        _textField.textColor = TS_BLUE;
        _textField.textAlignment = NSTextAlignmentRight;
        _textField.returnKeyType = UIReturnKeyDone;
        _textField.autocorrectionType = UITextAutocorrectionTypeNo;
        _textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        _textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        _textField.delegate = self;
        [_textField addTarget:self action:@selector(textChanged) forControlEvents:UIControlEventEditingDidEnd | UIControlEventEditingDidEndOnExit];
        [self.contentView addSubview:_textField];
    }
    return self;
}
- (void)configureTitle:(NSString *)title text:(NSString *)text placeholder:(NSString *)placeholder changed:(void (^)(NSString *text))changed {
    self.titleLabel.text = title;
    self.textField.text = text;
    self.textField.placeholder = placeholder;
    objc_setAssociatedObject(self, @selector(textChanged), changed, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [self setNeedsLayout];
}
- (void)focus {
    [self.textField becomeFirstResponder];
}
- (void)textChanged {
    void (^block)(NSString *) = objc_getAssociatedObject(self, @selector(textChanged));
    if (block) block(self.textField.text ?: @"");
}
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width, H = self.contentView.bounds.size.height;
    CGFloat titleW = MIN(170.0, W * 0.44);
    self.titleLabel.frame = CGRectMake(16.0, 0.0, titleW, H);
    self.textField.frame = CGRectMake(16.0 + titleW + 10.0, 0.0, MAX(80.0, W - (16.0 + titleW + 10.0) - 12.0), H);
}
@end

@interface TPButtonRowCell : UITableViewCell
@property (nonatomic, strong) UILabel *buttonLabel;
- (void)configureTitle:(NSString *)title;
@end

@implementation TPButtonRowCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _buttonLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _buttonLabel.font = [UIFont systemFontOfSize:17.0];
        _buttonLabel.textColor = TS_BLUE;
        _buttonLabel.textAlignment = NSTextAlignmentCenter;
        _buttonLabel.numberOfLines = 2;
        [self.contentView addSubview:_buttonLabel];
    }
    return self;
}
- (void)configureTitle:(NSString *)title {
    self.buttonLabel.text = title;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.buttonLabel.frame = CGRectInset(self.contentView.bounds, 12.0, 4.0);
}
@end

#pragma mark - Choice sub page

@interface TPChoiceViewController : UITableViewController
@property (nonatomic, strong) NSArray<NSString *> *titles;
@property (nonatomic, assign) NSInteger selectedIndex;
@property (nonatomic, copy) void (^onSelect)(NSInteger index);
@end

@implementation TPChoiceViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = TS_BG;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorColor = TS_SEPARATOR;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.titles.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"choice";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
        cell.backgroundColor = [UIColor whiteColor];
        cell.textLabel.font = [UIFont systemFontOfSize:17.0];
        cell.textLabel.textColor = [UIColor blackColor];
        cell.textLabel.numberOfLines = 2;
    }
    cell.textLabel.text = self.titles[(NSUInteger)indexPath.row];
    cell.accessoryType = (indexPath.row == self.selectedIndex) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSInteger idx = indexPath.row;
    if (idx >= 0 && idx < (NSInteger)self.titles.count) {
        self.selectedIndex = idx;
        [tableView reloadData];
        if (self.onSelect) {
            self.onSelect(idx);
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self.navigationController popViewControllerAnimated:YES];
        });
    }
}
@end

#pragma mark - Spec list controller

@interface TPSpecListViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) NSString *pageTitle;
@property (nonatomic, strong) NSArray<TPSpecItem *> *items;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *sections;
@property (nonatomic, strong) UITableView *tableView;
@end

@implementation TPSpecListViewController

- (instancetype)initWithTitle:(NSString *)title items:(NSArray<TPSpecItem *> *)items {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _pageTitle = [title copy];
        _items = [items copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.pageTitle.length > 0 ? self.pageTitle : @"设置";
    self.view.backgroundColor = TS_BG;

    self.sections = [NSMutableArray array];
    NSMutableDictionary *cur = nil;
    for (TPSpecItem *it in self.items) {
        if (it.isGroup) {
            cur = [NSMutableDictionary dictionary];
            cur[@"rows"] = [NSMutableArray array];
            if (it.label.length > 0) cur[@"header"] = it.label;
            if (it.footerText.length > 0) cur[@"footer"] = it.footerText;
            [self.sections addObject:cur];
        } else {
            if (cur == nil) {
                cur = [NSMutableDictionary dictionary];
                cur[@"rows"] = [NSMutableArray array];
                [self.sections addObject:cur];
            }
            [cur[@"rows"] addObject:it];
        }
    }
    // Drop sections that ended up with no renderable rows.
    NSIndexSet *empty = [self.sections indexesOfObjectsPassingTest:^BOOL(NSDictionary *obj, NSUInteger idx, BOOL *stop) {
        return [(NSArray *)obj[@"rows"] count] == 0;
    }];
    [self.sections removeObjectsAtIndexes:empty];
    // A footer/header on a dropped section belongs to nothing; keep it simple.

    UITableView *tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = TS_BG;
    tv.dataSource = self;
    tv.delegate = self;
    tv.rowHeight = 48.0;
    tv.estimatedRowHeight = 0.0;
    tv.estimatedSectionHeaderHeight = 0.0;
    tv.estimatedSectionFooterHeight = 0.0;
    tv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [tv registerClass:[TPSwitchRowCell class] forCellReuseIdentifier:@"switch"];
    [tv registerClass:[TPSliderRowCell class] forCellReuseIdentifier:@"slider"];
    [tv registerClass:[TPListRowCell class] forCellReuseIdentifier:@"list"];
    [tv registerClass:[TPTextRowCell class] forCellReuseIdentifier:@"text"];
    [tv registerClass:[TPButtonRowCell class] forCellReuseIdentifier:@"button"];
    [self.view addSubview:tv];
    self.tableView = tv;
}

- (NSArray<TPSpecItem *> *)rowsInSection:(NSInteger)section {
    if (section < 0 || section >= (NSInteger)self.sections.count) {
        return @[];
    }
    return self.sections[(NSUInteger)section][@"rows"];
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self rowsInSection:section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[(NSUInteger)section][@"header"];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.sections[(NSUInteger)section][@"footer"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    TPSpecItem *item = [self rowsInSection:indexPath.section][(NSUInteger)indexPath.row];
    NSString *title = item.label.length > 0 ? item.label : item.prefKey;
    __weak typeof(self) weakSelf = self;
    (void)weakSelf;

    if ([item.cell isEqualToString:@"PSSwitchCell"]) {
        TPSwitchRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"switch" forIndexPath:indexPath];
        [cell configureTitle:title on:[item currentBoolValue] changed:^(BOOL on) {
            [item writeValue:@(on)];
        }];
        return cell;
    }
    if ([item.cell isEqualToString:@"PSSliderCell"]) {
        TPSliderRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"slider" forIndexPath:indexPath];
        double mn = item.hasMinMax ? item.minValue : 0.0;
        double mx = item.hasMinMax ? item.maxValue : 1.0;
        [cell configureTitle:title value:[item currentDoubleValue] min:mn max:mx changed:^(double v) {
            [item writeValue:@(v)];
        }];
        return cell;
    }
    if ([item.cell isEqualToString:@"PSListItemsController"] || [item.cell isEqualToString:@"PSLinkListCell"] || [item.cell isEqualToString:@"PSRadioListCell"]) {
        TPListRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"list" forIndexPath:indexPath];
        [cell configureTitle:title value:[item currentChoiceTitle]];
        return cell;
    }
    if ([item.cell isEqualToString:@"PSTextFieldCell"] || [item.cell isEqualToString:@"PSEditTextCell"] || [item.cell isEqualToString:@"PSTextFieldSpecifier"]) {
        TPTextRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"text" forIndexPath:indexPath];
        [cell configureTitle:title text:[item currentStringValue] placeholder:item.placeholder changed:^(NSString *text) {
            [item writeValue:text ?: @""];
        }];
        return cell;
    }
    TPButtonRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"button" forIndexPath:indexPath];
    [cell configureTitle:title];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    TPSpecItem *item = [self rowsInSection:indexPath.section][(NSUInteger)indexPath.row];
    if ([item.cell isEqualToString:@"PSListItemsController"] || [item.cell isEqualToString:@"PSLinkListCell"] || [item.cell isEqualToString:@"PSRadioListCell"]) {
        TPChoiceViewController *vc = [[TPChoiceViewController alloc] initWithStyle:UITableViewStyleGrouped];
        vc.title = item.label.length > 0 ? item.label : @"选择";
        vc.titles = [item choiceTitles];
        NSString *cur = [item currentStringValue];
        NSInteger sel = NSNotFound;
        for (NSUInteger i = 0; i < item.validValues.count; i++) {
            id v = item.validValues[i];
            NSString *s = [v isKindOfClass:[NSString class]] ? (NSString *)v : ([v isKindOfClass:[NSNumber class]] ? [(NSNumber *)v stringValue] : @"");
            if ([s isEqualToString:cur]) {
                sel = (NSInteger)i;
                break;
            }
        }
        vc.selectedIndex = (sel == NSNotFound) ? -1 : sel;
        __weak UITableView *weakTable = tableView;
        NSIndexPath *captured = [indexPath copy];
        vc.onSelect = ^(NSInteger idx) {
            if (idx >= 0 && idx < (NSInteger)item.validValues.count) {
                [item writeValue:item.validValues[(NSUInteger)idx]];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                UITableViewCell *c = [weakTable cellForRowAtIndexPath:captured];
                if ([c isKindOfClass:[TPListRowCell class]]) {
                    [(TPListRowCell *)c configureTitle:(item.label.length > 0 ? item.label : item.prefKey) value:[item currentChoiceTitle]];
                }
            });
        };
        [self.navigationController pushViewController:vc animated:YES];
        return;
    }
    if ([item.cell isEqualToString:@"PSTextFieldCell"] || [item.cell isEqualToString:@"PSEditTextCell"] || [item.cell isEqualToString:@"PSTextFieldSpecifier"]) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        if ([cell isKindOfClass:[TPTextRowCell class]]) {
            [(TPTextRowCell *)cell focus];
        }
        return;
    }
    if ([item.cell isEqualToString:@"PSButtonCell"]) {
        NSString *msg = item.action.length > 0
            ? [NSString stringWithFormat:@"「%@」需要由插件自己的代码执行（动作：%@），独立设置面板不会运行插件代码。\n\n可以改用插件自带的入口完成这个操作，其余开关和选项仍可在这里修改。", item.label, item.action]
            : [NSString stringWithFormat:@"「%@」需要由插件自己的代码执行，独立设置面板不会运行插件代码，请使用插件自带的入口。", item.label];
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"此按钮需在插件内操作" message:msg preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

@end
