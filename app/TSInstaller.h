#import <Foundation/Foundation.h>

@interface TSInstaller : NSObject
+ (instancetype)shared;

// Installs an IPA through LSApplicationWorkspace -> installd (signature bypass provided by the bundled AppSync dylib).
- (BOOL)installIPAAtPath:(NSString *)path bundleIdentifier:(NSString *)bundleID error:(NSError **)error;
- (BOOL)openBundleIdentifier:(NSString *)bundleID;
- (BOOL)uninstallBundleIdentifier:(NSString *)bundleID error:(NSError **)error;
@end
