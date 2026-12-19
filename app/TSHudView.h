#import <UIKit/UIKit.h>

@interface TSHudView : UIView
+ (void)showWithText:(NSString *)text onView:(UIView *)view;
+ (void)hide;
@end
