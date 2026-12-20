#import <UIKit/UIKit.h>

// One specifier dict from a PreferenceLoader / PreferenceBundle plist (Root.plist or inline items).
@interface TPSpecItem : NSObject
@property (nonatomic, copy) NSString *cell;          // PSGroupCell / PSSwitchCell / PSSliderCell / PSListItemsController / PSLinkListCell / PSTextFieldCell / PSEditTextCell / PSButtonCell
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *footerText;
@property (nonatomic, copy) NSString *prefKey;
@property (nonatomic, copy) NSString *domain;
@property (nonatomic, strong) id defaultValue;
@property (nonatomic, copy) NSArray *validValues;
@property (nonatomic, copy) NSArray *validTitles;
@property (nonatomic, assign) double minValue;
@property (nonatomic, assign) double maxValue;
@property (nonatomic, assign) BOOL hasMinMax;
@property (nonatomic, copy) NSString *placeholder;
@property (nonatomic, copy) NSString *action;
@property (nonatomic, assign) BOOL isGroup;

// Parses a plist whose root is either an array of specifier dicts or a dict with an "items" array.
+ (NSArray<TPSpecItem *> *)itemsFromPlistAtPath:(NSString *)path fallbackDomain:(NSString *)fallbackDomain title:(NSString **)outTitle error:(NSError **)error;
// Parses a raw array of specifier dicts (inline PreferenceLoader entries).
+ (NSArray<TPSpecItem *> *)itemsFromArray:(NSArray *)rawItems fallbackDomain:(NSString *)fallbackDomain error:(NSError **)error;

// CFPreferences read / write for a specifier (domain = "defaults", key = "key").
- (id)currentValue;
- (void)writeValue:(id)value;
- (BOOL)currentBoolValue;
- (NSString *)currentStringValue;
- (double)currentDoubleValue;
- (NSString *)currentChoiceTitle;
- (NSArray<NSString *> *)choiceTitles;
@end
