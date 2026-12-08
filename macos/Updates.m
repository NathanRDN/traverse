#import "Updates.h"

static NSString *const ReleasesURL = @"https://github.com/NathanRDN/traverse/releases/";
static NSTimeInterval const Week = 7 * 24 * 60 * 60;

static BOOL IsStableVersion(NSString *version) {
    NSArray *parts = [version componentsSeparatedByString:@"."];
    if (parts.count != 3 || version.length > 32) return NO;
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    for (NSString *part in parts) {
        if (!part.length || (part.length > 1 && [part hasPrefix:@"0"]) ||
            [part rangeOfCharacterFromSet:invalid].location != NSNotFound) return NO;
    }
    return YES;
}

// A HEAD request yields the latest tag without loading a networking stack into Traverse.
static NSString *LatestVersion(void) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/curl"];
    task.arguments = @[@"--disable", @"--silent", @"--head", @"--max-time", @"15",
                       @"--output", @"/dev/null", @"--write-out", @"%{http_code} %{redirect_url}",
                       [ReleasesURL stringByAppendingString:@"latest"]];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    if (![task launchAndReturnError:nil]) return nil;
    NSData *data = [pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    if (task.terminationStatus != 0) return nil;
    NSString *result = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSString *prefix = [NSString stringWithFormat:@"302 %@tag/v", ReleasesURL];
    if (![result hasPrefix:prefix]) return nil;
    NSString *version = [result substringFromIndex:prefix.length];
    return IsStableVersion(version) ? version : nil;
}

@implementation TRUpdates {
    NSUserDefaults *_defaults;
    NSString *_installedVersion;
    void (^_updateAvailable)(NSString *, NSURL *);
    NSTimer *_timer;
}

- (instancetype)initWithDefaults:(NSUserDefaults *)defaults
                  installedVersion:(NSString *)installedVersion
                   updateAvailable:(void (^)(NSString *, NSURL *))updateAvailable {
    if ((self = [super init])) {
        _defaults = defaults;
        _installedVersion = [installedVersion copy];
        _updateAvailable = [updateAvailable copy];
    }
    return self;
}

- (void)reschedule {
    [_timer invalidate];
    _timer = nil;
    if (![_defaults boolForKey:@"WeeklyUpdates"]) return;

    NSDate *now = NSDate.date;
    NSDate *last = [_defaults objectForKey:@"LastUpdateAttempt"];
    if (![last isKindOfClass:NSDate.class] || [now timeIntervalSinceDate:last] >= Week) {
        // Record attempts before starting I/O so offline launches also respect the weekly limit.
        last = now;
        [_defaults setObject:last forKey:@"LastUpdateAttempt"];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            NSString *version = LatestVersion();
            if (!version) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                if ([self->_defaults boolForKey:@"WeeklyUpdates"] && IsStableVersion(self->_installedVersion) &&
                    [version compare:self->_installedVersion options:NSNumericSearch] == NSOrderedDescending) {
                    NSURL *url = [NSURL URLWithString:[ReleasesURL stringByAppendingFormat:@"tag/v%@", version]];
                    self->_updateAvailable(version, url);
                }
            });
        });
    } else if ([last compare:now] == NSOrderedDescending) {
        last = now;
        [_defaults setObject:last forKey:@"LastUpdateAttempt"];
    }

    __weak typeof(self) weakSelf = self;
    _timer = [[NSTimer alloc] initWithFireDate:[last dateByAddingTimeInterval:Week] interval:0 repeats:NO block:^(NSTimer *timer) {
        [weakSelf reschedule];
    }];
    _timer.tolerance = 300;
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSDefaultRunLoopMode];
}
@end
