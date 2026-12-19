#import <UIKit/UIKit.h>
#import "TPPrefsLoader.h"

@interface TPEntryCell : UITableViewCell
@property (nonatomic, assign) NSInteger position; // 0 single, 1 top, 2 middle, 3 bottom
- (void)configureWithEntry:(TPEntry *)entry;
@end
