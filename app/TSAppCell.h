#import <UIKit/UIKit.h>
#import "TSAppInfo.h"

typedef void (^TSActionBlock)(void);

typedef NS_ENUM(NSInteger, TSCellPosition) {
    TSCellPositionSingle = 0,
    TSCellPositionTop,
    TSCellPositionMiddle,
    TSCellPositionBottom
};

// Inset-grouped card row (TrollStore look): white rounded card, app icon, title, subtitle, optional blue button / chevron.
@interface TSAppCell : UITableViewCell
@property (nonatomic, assign) TSCellPosition position;
- (void)configureWithInfo:(TSAppInfo *)info
              buttonTitle:(NSString *)buttonTitle
                  chevron:(BOOL)chevron
              actionBlock:(TSActionBlock)block;
@end
