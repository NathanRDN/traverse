#import "Traverse.h"

static NSString *const FullScreenAttribute = @"AXFullScreen";
static BOOL NearRect(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) + fabs(a.origin.y - b.origin.y) < 14
        && fabs(a.size.width - b.size.width) + fabs(a.size.height - b.size.height) < 14;
}

static id AXAttribute(AXUIElementRef element, NSString *attribute) {
    if (!element) return nil;
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(element, (__bridge CFStringRef)attribute, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static AXUIElementRef AXElement(id value) {
    CFTypeRef reference = (__bridge CFTypeRef)value;
    return reference && CFGetTypeID(reference) == AXUIElementGetTypeID() ? (AXUIElementRef)reference : NULL;
}

static NSString *AXString(AXUIElementRef element, NSString *attribute) {
    id value = AXAttribute(element, attribute);
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static BOOL AXFlag(AXUIElementRef element, NSString *attribute) {
    id value = AXAttribute(element, attribute);
    return [value isKindOfClass:NSNumber.class] && [value boolValue];
}

static AXError AXSet(AXUIElementRef element, NSString *name, id value) {
    if (!element) return kAXErrorInvalidUIElement;
    return AXUIElementSetAttributeValue(element, (__bridge CFStringRef)name, (__bridge CFTypeRef)value);
}

static BOOL AXCanSet(AXUIElementRef element, NSString *name) {
    Boolean settable = false;
    return element && AXUIElementIsAttributeSettable(element, (__bridge CFStringRef)name, &settable) == kAXErrorSuccess && settable;
}

static BOOL AXPress(AXUIElementRef window, NSString *attribute) {
    id button = AXAttribute(window, attribute);
    return AXElement(button) && AXUIElementPerformAction(AXElement(button), CFSTR("AXPress")) == kAXErrorSuccess;
}

static CGRect AXFrame(AXUIElementRef element) {
    id position = AXAttribute(element, @"AXPosition");
    id size = AXAttribute(element, @"AXSize");
    CGPoint origin;
    CGSize dimensions;
    if (!position || !size) return CGRectNull;
    CFTypeRef p = (__bridge CFTypeRef)position, s = (__bridge CFTypeRef)size;
    if (CFGetTypeID(p) != AXValueGetTypeID() || CFGetTypeID(s) != AXValueGetTypeID()) return CGRectNull;
    if (!AXValueGetValue((AXValueRef)p, kAXValueCGPointType, &origin)
        || !AXValueGetValue((AXValueRef)s, kAXValueCGSizeType, &dimensions)) return CGRectNull;
    return (CGRect){origin, dimensions};
}

static CGRect QuartzRect(NSRect frame) {
    CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
    return CGRectMake(frame.origin.x, top - NSMaxY(frame), frame.size.width, frame.size.height);
}

static NSRect CocoaRect(CGRect frame) {
    CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
    return NSMakeRect(frame.origin.x, top - CGRectGetMaxY(frame), frame.size.width, frame.size.height);
}

static NSScreen *ScreenForFrame(CGRect frame) {
    NSScreen *best = NSScreen.mainScreen;
    CGFloat greatest = 0;
    for (NSScreen *screen in NSScreen.screens) {
        CGRect overlap = CGRectIntersection(frame, QuartzRect(screen.frame));
        if (CGRectIsNull(overlap)) continue;
        CGFloat area = overlap.size.width * overlap.size.height;
        if (area > greatest) { greatest = area; best = screen; }
    }
    return best;
}

static NSNumber *ScreenID(NSScreen *screen) { return screen.deviceDescription[@"NSScreenNumber"]; }

static void SetOrigin(AXUIElementRef window, CGPoint origin) {
    AXSet(window, @"AXPosition", CFBridgingRelease(AXValueCreate(kAXValueCGPointType, &origin)));
}

static BOOL AXSetFrame(AXUIElementRef window, CGRect goal) {
    // Committing a resize can take longer than the 75 ms used for pointer hit testing.
    AXUIElementSetMessagingTimeout(window, 0.6f);
    CGRect before = AXFrame(window);
    if (CGRectIsEmpty(before) || CGRectIsEmpty(goal)) return NO;
    if (NearRect(before, goal)) return YES;
    if (!AXCanSet(window, @"AXPosition")) return NO;

    NSScreen *destination = ScreenForFrame(goal);
    if (!CGPointEqualToPoint(before.origin, goal.origin)) SetOrigin(window, goal.origin);
    id dimensions = nil;
    if (!CGSizeEqualToSize(before.size, goal.size) && AXCanSet(window, @"AXSize")) {
        CGSize size = goal.size;
        dimensions = CFBridgingRelease(AXValueCreate(kAXValueCGSizeType, &size));
        AXSet(window, @"AXSize", dimensions);
    }

    // Some apps enforce a minimum size or report a timeout after applying the change.
    CGRect actual = AXFrame(window);
    // A window can be clipped to the old display until its origin settles.
    if (dimensions && !CGRectIsEmpty(actual) &&
        (actual.size.width < goal.size.width - 1 || actual.size.height < goal.size.height - 1)) {
        SetOrigin(window, goal.origin);
        AXSet(window, @"AXSize", dimensions);
        actual = AXFrame(window);
    }
    CGPoint origin = goal.origin;
    if (!CGRectIsEmpty(actual) && destination) {
        CGRect area = QuartzRect(destination.visibleFrame);
        if (CGRectContainsRect(area, goal)) {
            origin.x = MAX(CGRectGetMinX(area), MIN(origin.x, CGRectGetMaxX(area) - actual.size.width));
            origin.y = MAX(CGRectGetMinY(area), MIN(origin.y, CGRectGetMaxY(area) - actual.size.height));
        }
    }
    if (CGRectIsEmpty(actual) || !CGPointEqualToPoint(actual.origin, origin)) {
        SetOrigin(window, origin);
        actual = AXFrame(window);
    }
    if (CGRectIsEmpty(actual) || ScreenForFrame(actual) != destination) return NO;
    return NearRect(actual, goal) || !CGRectEqualToRect(actual, before);
}

static CGPoint Pointer(void) {
    CGEventRef event = CGEventCreate(NULL);
    if (!event) return CGPointZero;
    CGPoint point = CGEventGetLocation(event);
    CFRelease(event);
    return point;
}

static NSColor *Accent(void) { return [NSColor colorWithSRGBRed:0.21 green:0.84 blue:0.70 alpha:1.0]; }

@implementation TRTarget
@end

@interface TRPlacement : NSObject
@property(nonatomic, strong) TRTarget *target;
@property(nonatomic) CGRect original;
@property(nonatomic) CGRect applied;
@property(nonatomic) NSInteger action;
@property(nonatomic) NSInteger grid;
@property(nonatomic, strong) NSNumber *screen;
@end
@implementation TRPlacement
@end

@interface TRDividerView : NSView
@property(nonatomic) BOOL vertical;
@property(nonatomic, copy) void (^drag)(CGPoint, BOOL);
@end
@implementation TRDividerView
- (void)drawRect:(NSRect)dirty {
    [[Accent() colorWithAlphaComponent:0.98] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 2, 2) xRadius:8 yRadius:8] fill];
    [[NSColor colorWithSRGBRed:0.06 green:0.13 blue:0.15 alpha:1] setFill];
    CGFloat centerX = NSMidX(self.bounds), centerY = NSMidY(self.bounds);
    for (NSInteger i = -1; i < 2; i++) {
        NSRect dot = NSMakeRect(centerX - 1.5, centerY - 1.5, 3, 3);
        if (self.vertical) dot.origin.y += i * 6;
        else dot.origin.x += i * 6;
        [[NSBezierPath bezierPathWithOvalInRect:dot] fill];
    }
}
- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:self.vertical ? NSCursor.resizeLeftRightCursor : NSCursor.resizeUpDownCursor];
}
- (void)mouseDragged:(NSEvent *)event { if (self.drag) self.drag(Pointer(), NO); }
- (void)mouseUp:(NSEvent *)event { if (self.drag) self.drag(Pointer(), YES); }
@end

@implementation TRWindowManager {
    AXUIElementRef _system;
    NSMutableArray<TRPlacement *> *_placements;
    NSMutableDictionary<NSNumber *, NSValue *> *_cuts;
    NSMutableArray<NSPanel *> *_dividers;
    NSPanel *_preview;
    __weak NSScreen *_previewScreen;
    CGRect _previewFrame;
    BOOL _movingToSpace;
}

- (instancetype)init {
    if ((self = [super init])) {
        _system = AXUIElementCreateSystemWide();
        AXUIElementSetMessagingTimeout(_system, 0.075f);
        _placements = [NSMutableArray array];
        _cuts = [NSMutableDictionary dictionary];
        _dividers = [NSMutableArray array];
        _grid = 2;
        _previewEnabled = YES;
    }
    return self;
}
- (void)dealloc { if (_system) CFRelease(_system); }

- (TRCuts)cutsForScreen:(NSScreen *)screen {
    TRCuts cuts = tr_default_cuts();
    if (screen) [_cuts[ScreenID(screen)] getValue:&cuts size:sizeof(cuts)];
    return cuts;
}

- (TRTarget *)windowTarget:(id)object point:(CGPoint)point {
    AXUIElementRef element = AXElement(object);
    if (!element || ![AXString(element, @"AXRole") isEqualToString:@"AXWindow"]) return nil;
    NSString *subrole = AXString(element, @"AXSubrole");
    if (subrole && ![subrole isEqualToString:@"AXStandardWindow"] && ![subrole isEqualToString:@"AXDialog"]) return nil;
    pid_t pid = 0;
    AXUIElementGetPid(element, &pid);
    if (!pid || pid == NSProcessInfo.processInfo.processIdentifier) return nil;

    TRTarget *target = [TRTarget new];
    target.element = object;
    target.pid = pid;
    target.anchor = point;
    target.surface = TRWindowSurface;
    return target;
}

- (TRTarget *)dockTarget:(id)object point:(CGPoint)point {
    AXUIElementRef element = AXElement(object);
    if (![AXString(element, @"AXSubrole") isEqualToString:@"AXApplicationDockItem"]) return nil;
    id url = AXAttribute(element, @"AXURL");
    NSString *name = AXString(element, @"AXTitle");
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if (app.processIdentifier == NSProcessInfo.processInfo.processIdentifier) continue;
        if (![app.bundleURL isEqual:url] && ![app.localizedName isEqualToString:name]) continue;
        TRTarget *target = [TRTarget new];
        target.element = object;
        target.application = app;
        target.pid = app.processIdentifier;
        target.anchor = point;
        target.surface = TRDockSurface;
        return target;
    }
    return nil;
}

- (NSDictionary *)topWindowAtPoint:(CGPoint)point {
    NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    for (NSDictionary *window in windows) {
        if ([window[(__bridge NSString *)kCGWindowLayer] intValue] != 0
            || [window[(__bridge NSString *)kCGWindowAlpha] doubleValue] < 0.05) continue;
        CGRect frame;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)window[(__bridge NSString *)kCGWindowBounds], &frame)
            || !CGRectContainsPoint(frame, point)) continue;
        return window;
    }
    return nil;
}

- (TRTarget *)targetAtPoint:(CGPoint)point anywhere:(BOOL)anywhere dock:(BOOL)dock menu:(BOOL)menu {
    BOOL onMenu = NO, onDock = NO;
    for (NSScreen *screen in NSScreen.screens) {
        CGRect frame = QuartzRect(screen.frame), usable = QuartzRect(screen.visibleFrame);
        if (!CGRectContainsPoint(frame, point)) continue;
        onMenu = menu && point.y < CGRectGetMinY(usable);
        onDock = dock && (point.y >= CGRectGetMaxY(usable) || point.x < CGRectGetMinX(usable) || point.x >= CGRectGetMaxX(usable));
        break;
    }
    if (onMenu && !anywhere) {
        TRTarget *target = [TRTarget new];
        target.surface = TRMenuSurface;
        target.anchor = point;
        return target;
    }

    NSDictionary *top = [self topWindowAtPoint:point];
    CGRect topFrame = CGRectNull;
    pid_t pid = [top[(__bridge NSString *)kCGWindowOwnerPID] intValue];
    if (top) CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)top[(__bridge NSString *)kCGWindowBounds], &topFrame);
    BOOL titleBand = !CGRectIsNull(topFrame) && point.y - topFrame.origin.y <= 37.0;
    // Auto-hidden Dock icons can overlap a visible window. Check in edge lanes only.
    if (dock && !onDock && !anywhere) {
        NSScreen *screen = ScreenForFrame(CGRectMake(point.x, point.y, 1, 1));
        CGRect frame = QuartzRect(screen.frame);
        onDock = point.y >= CGRectGetMaxY(frame) - 85.0 || point.x <= CGRectGetMinX(frame) + 60.0
            || point.x >= CGRectGetMaxX(frame) - 60.0;
    }
    if (!anywhere && !titleBand && !onDock) return nil;
    if (pid == NSProcessInfo.processInfo.processIdentifier && !onDock) return nil;

    CFTypeRef hit = NULL;
    AXUIElementCopyElementAtPosition(_system, (float)point.x, (float)point.y, (AXUIElementRef *)&hit);
    id item = CFBridgingRelease(hit);
    if (onDock) {
        id current = item;
        for (int level = 0; level < 4 && AXElement(current); level++) {
            TRTarget *dockTarget = [self dockTarget:current point:point];
            if (dockTarget) return dockTarget;
            current = AXAttribute(AXElement(current), @"AXParent");
        }
    }
    if (!titleBand && !anywhere) return nil;
    AXUIElementRef hitElement = AXElement(item);
    NSString *role = AXString(hitElement, @"AXRole");
    if (!anywhere && ([role isEqualToString:@"AXTextField"] || [role isEqualToString:@"AXSearchField"]
                     || [role isEqualToString:@"AXMenuButton"] || [role isEqualToString:@"AXRadioButton"])) return nil;
    id window = [role isEqualToString:@"AXWindow"] ? item : AXAttribute(hitElement, @"AXWindow");
    for (int level = 0; !window && level < 6 && hitElement; level++) {
        item = AXAttribute(hitElement, @"AXParent");
        hitElement = AXElement(item);
        if ([AXString(hitElement, @"AXRole") isEqualToString:@"AXWindow"]) window = item;
    }
    TRTarget *target = [self windowTarget:window point:point];
    if (target && (!pid || target.pid == pid)) {
        CGRect frame = AXFrame(AXElement(target.element));
        if (CGRectContainsPoint(frame, point) && (anywhere || point.y - frame.origin.y <= 37.0)) return target;
    }

    if (!pid || CGRectIsNull(topFrame)) return nil;
    id app = CFBridgingRelease(AXUIElementCreateApplication(pid));
    AXUIElementSetMessagingTimeout(AXElement(app), 0.075f);
    NSArray *windows = AXAttribute(AXElement(app), @"AXWindows");
    if (![windows isKindOfClass:NSArray.class]) return nil;
    for (id object in windows) {
        if (!NearRect(AXFrame(AXElement(object)), topFrame)) continue;
        return [self windowTarget:object point:point];
    }
    return nil;
}

- (TRTarget *)frontTarget {
    NSRunningApplication *application = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!application || application.processIdentifier == NSProcessInfo.processInfo.processIdentifier) return nil;
    id app = CFBridgingRelease(AXUIElementCreateApplication(application.processIdentifier));
    AXUIElementSetMessagingTimeout(AXElement(app), 0.12f);
    AXUIElementRef element = AXElement(app);
    id window = AXAttribute(element, @"AXFocusedWindow") ?: AXAttribute(element, @"AXMainWindow");
    if (!window) {
        NSArray *windows = AXAttribute(element, @"AXWindows");
        if ([windows isKindOfClass:NSArray.class]) {
            for (id object in windows) {
                if (!AXFlag(AXElement(object), @"AXMinimized") && [self windowTarget:object point:CGPointZero]) {
                    window = object;
                    break;
                }
            }
        }
    }
    return [self windowTarget:window point:Pointer()];
}

- (CGRect)destination:(NSInteger)action target:(TRTarget *)target screen:(NSScreen **)chosen {
    if (target.surface != TRWindowSurface) return CGRectNull;
    CGRect original = AXFrame(AXElement(target.element));
    if (CGRectIsNull(original)) return CGRectNull;
    NSScreen *source = ScreenForFrame(original);
    if (!source) return CGRectNull;
    if (chosen) *chosen = source;
    CGRect sourceArea = QuartzRect(source.visibleFrame);

    if (action >= TRScreenUp && action <= TRScreenLeft) {
        NSArray<NSScreen *> *screens = NSScreen.screens;
        if (screens.count < 2) return CGRectNull;
        TRRect frames[screens.count];
        for (NSUInteger i = 0; i < screens.count; i++) frames[i] = TRFromCGRect(QuartzRect(screens[i].frame));
        int index = tr_neighbor(TRFromCGRect(QuartzRect(source.frame)), frames, screens.count, (int)action);
        if (index < 0) return CGRectNull;
        if (chosen) *chosen = screens[index];
        return TRToCGRect(tr_project_frame(TRFromCGRect(original), TRFromCGRect(sourceArea),
                           TRFromCGRect(QuartzRect(screens[index].visibleFrame))));
    }
    CGRect goal = TRToCGRect(tr_grid_frame(TRFromCGRect(sourceArea), (int)action, (int)self.grid, self.gap,
                                           [self cutsForScreen:source]));
    return CGRectIsEmpty(goal) ? CGRectNull : goal;
}

- (void)setPreviewEnabled:(BOOL)enabled {
    _previewEnabled = enabled;
    if (!enabled) {
        [self hidePreview];
        _preview = nil;
    }
}

- (void)preview:(NSInteger)action target:(TRTarget *)target {
    if (!self.previewEnabled || !action || AXFlag(AXElement(target.element), FullScreenAttribute)) {
        [self hidePreview]; return;
    }
    NSScreen *screen = nil;
    CGRect frame = [self destination:action target:target screen:&screen];
    if (CGRectIsNull(frame)) { [self hidePreview]; return; }
    if (_preview.visible && _previewScreen == screen && CGRectEqualToRect(_previewFrame, frame)) return;
    if (!_preview) {
        _preview = [[NSPanel alloc] initWithContentRect:NSZeroRect styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:YES];
        _preview.opaque = NO;
        _preview.backgroundColor = NSColor.clearColor;
        _preview.ignoresMouseEvents = YES;
        _preview.level = NSFloatingWindowLevel;
        _preview.collectionBehavior = NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorIgnoresCycle;
        _preview.hasShadow = NO;
        _preview.contentView.wantsLayer = YES;
        _preview.contentView.layer.borderColor = Accent().CGColor;
        _preview.contentView.layer.borderWidth = 2;
        _preview.contentView.layer.cornerRadius = 13;
        _preview.contentView.layer.backgroundColor = [Accent() colorWithAlphaComponent:0.17].CGColor;
    }
    _previewScreen = screen;
    _previewFrame = frame;
    [_preview setFrame:NSInsetRect(CocoaRect(frame), 1, 1) display:YES];
    [_preview orderFrontRegardless];
}
- (void)hidePreview {
    if (_preview.visible) [_preview orderOut:nil];
    _previewScreen = nil;
}

- (TRPlacement *)placementFor:(TRTarget *)target {
    for (TRPlacement *placement in _placements.reverseObjectEnumerator) {
        if (placement.target.pid == target.pid && [placement.target.element isEqual:target.element]) return placement;
    }
    return nil;
}

static void PostMouse(CGEventType type, CGPoint point) {
    CGEventRef event = CGEventCreateMouseEvent(NULL, type, point, kCGMouseButtonLeft);
    if (event) { CGEventPost(kCGHIDEventTap, event); CFRelease(event); }
}

- (BOOL)switchSpace:(BOOL)left {
    if (!CGPreflightPostEventAccess()) return NO;
    CGKeyCode code = left ? 123 : 124;
    for (int i = 0; i < 2; i++) {
        CGEventRef key = CGEventCreateKeyboardEvent(NULL, code, i == 0);
        if (!key) return NO;
        CGEventSetFlags(key, kCGEventFlagMaskControl);
        CGEventPost(kCGHIDEventTap, key);
        CFRelease(key);
    }
    return YES;
}

- (void)moveTarget:(TRTarget *)target toSpaceOnLeft:(BOOL)left {
    if (_movingToSpace || [NSEvent pressedMouseButtons] || !CGPreflightPostEventAccess()) return;
    CGPoint point = target.anchor;
    CGRect frame = AXFrame(AXElement(target.element));
    if (CGRectIsNull(frame) || !CGRectContainsPoint(frame, point) || point.y - frame.origin.y > 28.0
        || point.x - frame.origin.x < 75 || point.x >= CGRectGetMaxX(frame) - 30) {
        if (self.feedback) self.feedback(@"Survole une zone vide de la barre de titre pour déplacer la fenêtre.");
        return;
    }
    _movingToSpace = YES;
    CGPoint oldPointer = Pointer();
    PostMouse(kCGEventLeftMouseDown, point);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 65 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        PostMouse(kCGEventLeftMouseDragged, CGPointMake(point.x + 5, point.y));
        BOOL sent = [self switchSpace:left];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (sent ? 550 : 30) * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            PostMouse(kCGEventLeftMouseUp, CGPointMake(point.x + 5, point.y));
            if (hypot(Pointer().x - point.x, Pointer().y - point.y) < 15) CGWarpMouseCursorPosition(oldPointer);
            self->_movingToSpace = NO;
        });
    });
}

- (BOOL)performDock:(NSInteger)action target:(TRTarget *)target {
    NSRunningApplication *application = target.application;
    if (!application || application.terminated) return NO;
    if (action == TRDockShow) {
        [application unhide];
        return [application activateWithOptions:NSApplicationActivateAllWindows];
    }
    if (action == TRDockHide) return [application hide];
    if (action == TRDockQuit) return [application terminate];

    id app = CFBridgingRelease(AXUIElementCreateApplication(application.processIdentifier));
    AXUIElementRef element = AXElement(app);
    AXUIElementSetMessagingTimeout(element, 0.12f);
    NSArray *windows = AXAttribute(element, @"AXWindows");
    if (![windows isKindOfClass:NSArray.class] || !windows.count) return NO;
    // Keep an order independent of the window server's most-recently-used ordering.
    windows = [windows sortedArrayUsingComparator:^NSComparisonResult(id lhs, id rhs) {
        CGRect a = AXFrame(AXElement(lhs)), b = AXFrame(AXElement(rhs));
        if (a.origin.x != b.origin.x) return a.origin.x < b.origin.x ? NSOrderedAscending : NSOrderedDescending;
        if (a.origin.y != b.origin.y) return a.origin.y < b.origin.y ? NSOrderedAscending : NSOrderedDescending;
        NSString *left = AXString(AXElement(lhs), @"AXTitle") ?: @"";
        return [left compare:AXString(AXElement(rhs), @"AXTitle") ?: @""];
    }];
    NSUInteger focused = [windows indexOfObject:AXAttribute(element, @"AXFocusedWindow") ?: NSNull.null];
    NSUInteger index = action == TRDockPrevious ? windows.count - 1 : 0;
    if (focused != NSNotFound) index = (focused + windows.count + (action == TRDockPrevious ? -1 : 1)) % windows.count;
    [application unhide];
    [application activateWithOptions:0];
    AXUIElementRef selected = AXElement(windows[index]);
    if (AXFlag(selected, @"AXMinimized")) AXSet(selected, @"AXMinimized", @NO);
    return selected && AXUIElementPerformAction(selected, CFSTR("AXRaise")) == kAXErrorSuccess;
}

- (void)perform:(NSInteger)action target:(TRTarget *)target {
    [self hidePreview];
    if (!action || !AXIsProcessTrusted()) return;
    BOOL ok = NO;
    if (action == TRSpaceLeft || action == TRSpaceRight) {
        ok = [self switchSpace:action == TRSpaceLeft];
    } else if (action == TRMissionControl) {
        NSURL *url = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.apple.exposelauncher"];
        if (!url) url = [NSURL fileURLWithPath:@"/System/Applications/Mission Control.app"];
        [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:nil];
        return;
    } else if (target.surface == TRDockSurface) {
        ok = [self performDock:action target:target];
    } else if (target.surface == TRWindowSurface) {
        AXUIElementRef element = AXElement(target.element);
        BOOL fullScreen = AXFlag(element, FullScreenAttribute);
        TRPlacement *placement = [self placementFor:target];
        if (action == TRClose || action == TRMinimize || action == TRFullScreen) {
            if (action == TRFullScreen || fullScreen) ok = AXSet(element, FullScreenAttribute, @(!fullScreen)) == kAXErrorSuccess;
            else if (action == TRClose) ok = AXPress(element, @"AXCloseButton");
            else ok = AXSet(element, @"AXMinimized", @YES) == kAXErrorSuccess || AXPress(element, @"AXMinimizeButton");
        } else if (action == TRMoveToSpaceLeft || action == TRMoveToSpaceRight) {
            if (!fullScreen) [self moveTarget:target toSpaceOnLeft:action == TRMoveToSpaceLeft];
            return;
        } else if (action == TRRestore) {
            if (fullScreen) ok = AXSet(element, FullScreenAttribute, @NO) == kAXErrorSuccess;
            else if (placement) {
                ok = AXSetFrame(element, placement.original);
                if (ok) [_placements removeObject:placement];
            }
        } else if (!fullScreen) {
            NSScreen *screen = nil;
            CGRect before = AXFrame(element);
            CGRect goal = [self destination:action target:target screen:&screen];
            if (!CGRectIsNull(goal) && !CGRectIsNull(before)) {
                if (placement && !NearRect(before, placement.applied)) {
                    [_placements removeObject:placement];
                    placement = nil;
                }
                ok = AXSetFrame(element, goal);
                if (ok) {
                    if (!placement) {
                        if (_placements.count >= 40) [_placements removeObjectAtIndex:0];
                        placement = [TRPlacement new];
                        placement.target = target;
                        placement.original = before;
                        [_placements addObject:placement];
                    }
                    placement.applied = AXFrame(element);
                    placement.action = action >= TRScreenUp && action <= TRScreenLeft ? 0 : action;
                    placement.grid = self.grid;
                    placement.screen = ScreenID(screen);
                    if (!NearRect(placement.applied, goal) && self.feedback) self.feedback(@"Cette fenêtre impose une taille minimale.");
                }
            }
        }
    }
    if (!ok && self.feedback) self.feedback(@"Action indisponible pour cette fenêtre ou cet écran.");
}

- (void)hideDividers {
    for (NSPanel *panel in _dividers) [panel orderOut:nil];
    [_dividers removeAllObjects];
}

- (void)updateDivider:(NSInteger)kind screen:(NSScreen *)screen pointer:(CGPoint)pointer commit:(BOOL)commit panel:(NSPanel *)panel {
    CGRect area = QuartzRect(screen.visibleFrame);
    TRCuts cuts = [self cutsForScreen:screen];
    BOOL vertical = kind < 3;
    CGFloat value = vertical ? (pointer.x - area.origin.x) / area.size.width : (pointer.y - area.origin.y) / area.size.height;
    double *cutValues[] = {&cuts.middleX, &cuts.firstX, &cuts.secondX, &cuts.middleY, &cuts.firstY, &cuts.secondY};
    double minimum[] = {0.17, 0.15, cuts.firstX + 0.15, 0.17, 0.15, cuts.firstY + 0.15};
    double maximum[] = {0.83, cuts.secondX - 0.15, 0.85, 0.83, cuts.secondY - 0.15, 0.85};
    *cutValues[kind] = fmax(minimum[kind], fmin(maximum[kind], value));
    NSRect frame = panel.frame;
    if (vertical) frame.origin.x = screen.visibleFrame.origin.x + area.size.width * *cutValues[kind] - frame.size.width / 2.0;
    else frame.origin.y = NSMaxY(screen.visibleFrame) - area.size.height * *cutValues[kind] - frame.size.height / 2.0;
    [panel setFrameOrigin:frame.origin];
    if (!commit) return;

    _cuts[ScreenID(screen)] = [NSValue valueWithBytes:&cuts objCType:@encode(TRCuts)];
    for (TRPlacement *placement in _placements.copy) {
        if (![placement.screen isEqual:ScreenID(screen)] || !placement.action) continue;
        AXUIElementRef element = AXElement(placement.target.element);
        if (AXFlag(element, @"AXMinimized") || AXFlag(element, FullScreenAttribute)) continue;
        if (!NearRect(AXFrame(element), placement.applied)) {
            placement.action = 0;
            continue;
        }
        CGRect goal = TRToCGRect(tr_grid_frame(TRFromCGRect(area), (int)placement.action,
                                              (int)placement.grid, self.gap, cuts));
        if (!CGRectIsEmpty(goal) && !NearRect(goal, placement.applied) && AXSetFrame(element, goal)) {
            placement.applied = AXFrame(element);
        }
    }
}

- (void)showDividers {
    if (_dividers.count) { [self hideDividers]; return; }
    for (NSScreen *screen in NSScreen.screens) {
        TRCuts cuts = [self cutsForScreen:screen];
        NSRect bounds = screen.visibleFrame;
        double values[] = {cuts.middleX, cuts.firstX, cuts.secondX, cuts.middleY, cuts.firstY, cuts.secondY};
        for (NSInteger i = 0; i < 6; i++) {
            BOOL vertical = i < 3;
            if ((i == 1 || i == 2) && self.grid == 2) continue;
            if (i > 3 && self.grid != 4) continue;
            CGFloat x = NSMinX(bounds) + NSWidth(bounds) * (vertical ? values[i] : 0.67);
            CGFloat y = NSMaxY(bounds) - NSHeight(bounds) * (vertical ? 0.44 : values[i]);
            NSRect frame = vertical ? NSMakeRect(x - 10, y - 25, 20, 50) : NSMakeRect(x - 25, y - 10, 50, 20);
            NSPanel *panel = [[NSPanel alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:YES];
            panel.opaque = NO;
            panel.backgroundColor = NSColor.clearColor;
            panel.level = NSFloatingWindowLevel;
            panel.collectionBehavior = NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorIgnoresCycle;
            TRDividerView *view = [[TRDividerView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(frame), NSHeight(frame))];
            view.vertical = vertical;
            __weak NSPanel *weakPanel = panel;
            __weak typeof(self) weakSelf = self;
            view.drag = ^(CGPoint point, BOOL done) { [weakSelf updateDivider:i screen:screen pointer:point commit:done panel:weakPanel]; };
            panel.contentView = view;
            [_dividers addObject:panel];
            [panel orderFrontRegardless];
        }
    }
}
@end
