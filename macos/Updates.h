#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, TRUpdateResult) {
    TRUpdateCheckFailed,
    TRUpdateCurrent,
    TRUpdateAvailable
};
typedef void (^TRUpdateCompletion)(TRUpdateResult result);

@interface TRUpdates : NSObject
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults
                  installedVersion:(NSString *)installedVersion
                   updateAvailable:(void (^)(NSString *version, NSURL *url))updateAvailable;
// Call on the main thread at launch, on wake and when the preference changes.
- (void)reschedule;
@property(nonatomic, readonly) BOOL manualCheckPending;
- (void)checkNowWithCompletion:(TRUpdateCompletion)completion;
@end
