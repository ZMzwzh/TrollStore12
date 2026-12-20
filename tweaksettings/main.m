#import <UIKit/UIKit.h>
#import "TPAppDelegate.h"

static void TPHandleUncaughtException(NSException *exception) {
    NSString *text = [NSString stringWithFormat:@"%@\n%@\n%@", exception.name ?: @"", exception.reason ?: @"", [exception.callStackSymbols componentsJoinedByString:@"\n"]];
    [text writeToFile:@"/tmp/ts12_last_crash.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSSetUncaughtExceptionHandler(&TPHandleUncaughtException);
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([TPAppDelegate class]));
    }
}
