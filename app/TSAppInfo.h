#import <UIKit/UIKit.h>

@interface TSAppInfo : NSObject
@property (nonatomic, copy) NSString *path;              // .ipa path, or .app bundle path for installed apps
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *minimumOS;
@property (nonatomic, assign) unsigned long long fileSize;
@property (nonatomic, assign) NSTimeInterval modificationDate;
@property (nonatomic, strong) UIImage *icon;

// Reads name / bundle id / version / icon straight out of the IPA without extracting it.
+ (instancetype)infoForIPAAtPath:(NSString *)path;

// Scans /var/containers/Bundle/Application (all apps installed by the user).
+ (NSArray<TSAppInfo *> *)installedUserApps;
+ (instancetype)infoForAppBundleAtPath:(NSString *)appPath;
@end
