#import <UIKit/UIKit.h>
#import "TSAppInfo.h"

typedef void (^TSActionBlock)(void);

@interface TSAppCell : UITableViewCell
- (void)configureWithInfo:(TSAppInfo *)info actionTitle:(NSString *)title actionBlock:(TSActionBlock)block;
@end
