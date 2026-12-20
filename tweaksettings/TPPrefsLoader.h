#import <UIKit/UIKit.h>

// One settings page discovered from /Library/PreferenceBundles or /Library/PreferenceLoader/Preferences.
@interface TPEntry : NSObject
@property (nonatomic, copy) NSString *name;            // row title shown in the list
@property (nonatomic, copy) NSString *detail;          // subtitle (bundle id / source)
@property (nonatomic, copy) NSString *bundlePath;      // .bundle path for bundle based pages (nil for inline plists)
@property (nonatomic, copy) NSString *plistPath;       // Root.plist inside the bundle (nil if missing)
@property (nonatomic, copy) NSString *fallbackDomain;  // preference domain guessed from the bundle id
@property (nonatomic, strong) NSArray *inlineItems;    // raw specifier dicts for pure-plist PreferenceLoader pages
@property (nonatomic, assign) BOOL isInline;
@property (nonatomic, assign) BOOL supported;          // has a renderable plist
@end

@interface TPPrefsLoader : NSObject
+ (NSArray<TPEntry *> *)scanEntries;
// Builds a native settings UI (inside its own navigation controller) for the entry, or returns nil with an error.
+ (UIViewController *)controllerForEntry:(TPEntry *)entry error:(NSError **)error;
@end
