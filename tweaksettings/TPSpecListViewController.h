#import <UIKit/UIKit.h>
#import "TPSpecItem.h"

// Native renderer for standard PreferenceLoader specifier lists (switch / slider / choice list / text field / button).
@interface TPSpecListViewController : UIViewController
- (instancetype)initWithTitle:(NSString *)title items:(NSArray<TPSpecItem *> *)items;
@end
