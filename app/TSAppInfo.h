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
// Mach-O header inspection of the main executable (to warn about IPAs that would crash on launch).
@property (nonatomic, assign) BOOL binaryChecked;
@property (nonatomic, assign) BOOL encrypted;   // App Store encrypted (cryptid != 0) - needs a decrypted IPA
@property (nonatomic, assign) BOOL noArm64;     // binary has no arm64 (0x0100000c) slice - cannot run on iPhone 6
@property (nonatomic, assign) BOOL arm64eOnly;  // binary only has arm64e (needs A12 or newer)

// Reads name / bundle id / version / icon straight out of the IPA without extracting it.
+ (instancetype)infoForIPAAtPath:(NSString *)path;

// Scans /var/containers/Bundle/Application (all apps installed by the user).
+ (NSArray<TSAppInfo *> *)installedUserApps;
+ (instancetype)infoForAppBundleAtPath:(NSString *)appPath;
@end
