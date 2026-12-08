#import <Foundation/Foundation.h>

@interface TRUpdates : NSObject
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults
                  installedVersion:(NSString *)installedVersion
                   updateAvailable:(void (^)(NSString *version, NSURL *url))updateAvailable;
// Call on the main thread at launch, on wake and when the preference changes.
- (void)reschedule;
@end
