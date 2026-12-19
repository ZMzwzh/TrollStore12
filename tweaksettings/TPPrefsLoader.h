#import <UIKit/UIKit.h>

// One settings page discovered from /Library/PreferenceBundles or /Library/PreferenceLoader/Preferences.
@interface TPEntry : NSObject
@property (nonatomic, copy) NSString *name;            // row title shown in the list
@property (nonatomic, copy) NSString *detail;          // subtitle (bundle id / source)
@property (nonatomic, copy) NSString *bundlePath;      // .bundle path for bundle based pages (nil for inline plists)
@property (nonatomic, strong) NSArray *inlineItems;    // raw specifier dicts for pure-plist PreferenceLoader pages
@property (nonatomic, assign) BOOL isInline;
@end

@interface TPPrefsLoader : NSObject
+ (NSArray<TPEntry *> *)scanEntries;
// Returns a UINavigationController wrapping the tweak's settings controller, or nil with an error.
+ (UIViewController *)controllerForEntry:(TPEntry *)entry error:(NSError **)error;
@end
