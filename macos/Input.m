#import "Traverse.h"
#import <Carbon/Carbon.h>

static int Mode(CGEventFlags flags) {
    BOOL shift = (flags & kCGEventFlagMaskShift) != 0;
    BOOL control = (flags & kCGEventFlagMaskControl) != 0;
    if (control) return shift ? 4 : 3;
    if (shift) return 2;
    return (flags & kCGEventFlagMaskAlternate) ? 1 : 0;
}

@interface TRInput ()
- (CGEventRef)consumeScroll:(CGEventRef)event;
- (CGEventRef)consumeShortcut:(CGEventRef)event;
- (void)handleHotKey:(UInt32)identifier;
- (void)reenableTap;
@end

static CGEventRef EventTap(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *owner) {
    @autoreleasepool {
        TRInput *input = (__bridge TRInput *)owner;
        if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
            [input reenableTap];
            return event;
        }
        if (type == kCGEventKeyDown) return [input consumeShortcut:event];
        return [input consumeScroll:event];
    }
}

@implementation TRInput {
    TRWindowManager *_manager;
    CFMachPortRef _tap;
    CFRunLoopSourceRef _tapSource;
    id _magnifyMonitor;
    TRMotion *_motion;
    TRTarget *_scrollTarget;
    TRTarget *_pinchTarget;
    NSInteger _scrollAction;
    int _scrollMode;
    BOOL _invertHorizontal;
    BOOL _invertVertical;
    BOOL _scrollUsesPhases;
    BOOL _ignoredScroll;
    BOOL _eatMomentum;
    CGFloat _magnification;
    BOOL _pinchCommitted;
    NSTimeInterval _lastMagnify;
    NSTimeInterval _lastScroll;
    dispatch_source_t _scrollIdle;
    NSUInteger _previewGeneration;
}

- (instancetype)initWithManager:(TRWindowManager *)manager {
    if ((self = [super init])) {
        _manager = manager;
        _motion = tr_motion_new();
        _swipes = _pinches = _dock = _shortcuts = YES;
        _scrollIdle = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        __weak typeof(self) weakSelf = self;
        dispatch_source_set_event_handler(_scrollIdle, ^{ [weakSelf finishScroll:YES]; });
        dispatch_activate(_scrollIdle);
    }
    return self;
}

- (BOOL)monitoring { return _tap && CGEventTapIsEnabled(_tap); }

- (void)dealloc {
    dispatch_source_cancel(_scrollIdle);
    tr_motion_free(_motion);
}

- (void)reenableTap {
    [self finishScroll:NO];
    if (_tap) CGEventTapEnable(_tap, true);
}

- (BOOL)start {
    if (!AXIsProcessTrusted()) return NO;
    if (self.monitoring) return YES;
    if (!_tap) {
        _tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault,
                                CGEventMaskBit(kCGEventScrollWheel) | CGEventMaskBit(kCGEventKeyDown), EventTap, (__bridge void *)self);
        if (_tap) {
            _tapSource = CFMachPortCreateRunLoopSource(NULL, _tap, 0);
            CFRunLoopAddSource(CFRunLoopGetMain(), _tapSource, kCFRunLoopCommonModes);
        }
    }
    if (!_magnifyMonitor) {
        __weak typeof(self) weakSelf = self;
        _magnifyMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskMagnify handler:^(NSEvent *event) {
            [weakSelf magnify:event];
        }];
    }
    if (_tap) CGEventTapEnable(_tap, true);
    return self.monitoring;
}

- (void)stop {
    [self finishScroll:NO];
    _pinchTarget = nil;
    if (_magnifyMonitor) { [NSEvent removeMonitor:_magnifyMonitor]; _magnifyMonitor = nil; }
    if (_tap) {
        CGEventTapEnable(_tap, false);
        CFRunLoopRemoveSource(CFRunLoopGetMain(), _tapSource, kCFRunLoopCommonModes);
        CFRelease(_tapSource);
        CFMachPortInvalidate(_tap);
        CFRelease(_tap);
        _tapSource = NULL;
        _tap = NULL;
    }
}

- (CGEventRef)consumeShortcut:(CGEventRef)event {
    if (!_shortcuts) return event;
    const CGEventFlags base = kCGEventFlagMaskCommand | kCGEventFlagMaskAlternate;
    CGEventFlags flags = CGEventGetFlags(event) & (base | kCGEventFlagMaskControl | kCGEventFlagMaskShift);
    if ((flags & base) != base) return event;

    CGKeyCode code = (CGKeyCode)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    const CGKeyCode arrows[] = {kVK_UpArrow, kVK_RightArrow, kVK_DownArrow, kVK_LeftArrow};
    const CGKeyCode wasd[] = {kVK_ANSI_W, kVK_ANSI_D, kVK_ANSI_S, kVK_ANSI_A};
    const CGKeyCode ijkl[] = {kVK_ANSI_I, kVK_ANSI_L, kVK_ANSI_K, kVK_ANSI_J};
    const CGKeyCode *directions = _keys == 1 ? wasd : _keys == 2 ? ijkl : arrows;
    const UInt32 placements[] = {TRFill, TRRight, TRMinimize, TRLeft};
    UInt32 action = 0;
    for (NSUInteger i = 0; i < 4; i++) {
        if (code != directions[i]) continue;
        if (flags == base) action = placements[i];
        if (flags == (base | kCGEventFlagMaskShift)) action = TRScreenUp + (UInt32)i;
        if (flags == (base | kCGEventFlagMaskControl) && (i == 1 || i == 3))
            action = i == 1 ? TRSpaceRight : TRSpaceLeft;
        break;
    }

    if (!action && flags == base) {
        if (code == kVK_ANSI_F) action = TRFullScreen;
        if (code == kVK_ANSI_Z) action = TRRestore;
        if (code == kVK_ANSI_G) action = 900;
    }
    if (!action && (flags == base || flags == (base | kCGEventFlagMaskShift))) {
        const CGKeyCode digits[] = {kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                                    kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9};
        const UInt32 gridPositions[] = {TRTopLeft, TRTop, TRTopRight, TRLeft, TRFill, TRRight,
                                       TRBottomLeft, TRBottom, TRBottomRight};
        for (UInt32 i = 0; i < 9; i++) {
            if (code != digits[i]) continue;
            action = flags == base ? gridPositions[i] : TRGridBase + i;
            break;
        }
    }

    if (!action) return event;
    if (!CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat)) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self handleHotKey:action]; });
    }
    return NULL;
}

- (void)handleHotKey:(UInt32)identifier {
    if (!_shortcuts || !AXIsProcessTrusted()) return;
    if (identifier == 900) { [_manager showDividers]; return; }
    if (identifier >= TRGridBase && _manager.grid == 2) {
        const NSInteger standard[] = {TRTopLeft, TRTop, TRTopRight, TRLeft, TRFill, TRRight, TRBottomLeft, TRBottom, TRBottomRight};
        identifier = (UInt32)standard[identifier - TRGridBase];
    }
    if (identifier >= TRGridBase && _manager.grid == 3 && identifier >= TRGridBase + 6) {
        identifier -= 3;
    }
    [_manager perform:identifier target:[_manager frontTarget]];
}

- (void)finishScroll:(BOOL)commit {
    TRTarget *target = _scrollTarget;
    NSInteger action = _scrollAction;
    if (target) _eatMomentum = YES;
    _scrollTarget = nil;
    _scrollAction = 0;
    _scrollUsesPhases = NO;
    _ignoredScroll = NO;
    _previewGeneration++;
    tr_motion_reset(_motion);
    dispatch_source_set_timer(_scrollIdle, DISPATCH_TIME_FOREVER, DISPATCH_TIME_FOREVER, 0);
    if (!target) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        if (commit && action) [self->_manager perform:action target:target];
        else [self->_manager hidePreview];
    });
}

- (CGEventRef)consumeScroll:(CGEventRef)event {
    if (!_swipes) return event;
    int64_t phase = CGEventGetIntegerValueField(event, kCGScrollWheelEventScrollPhase);
    int64_t momentum = CGEventGetIntegerValueField(event, kCGScrollWheelEventMomentumPhase);
    if (momentum) return _eatMomentum ? NULL : event;
    if (phase == kCGScrollPhaseMayBegin) return event;

    BOOL continuous = CGEventGetIntegerValueField(event, kCGScrollWheelEventIsContinuous) != 0;
    if (!continuous && !phase) return event;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (phase == kCGScrollPhaseBegan || (!phase && !_scrollUsesPhases && now - _lastScroll > 0.17)) {
        if (_scrollTarget) [self finishScroll:!_scrollUsesPhases];
        _ignoredScroll = NO;
        _eatMomentum = NO;
    }
    _lastScroll = now;
    if (phase == kCGScrollPhaseEnded || phase == kCGScrollPhaseCancelled) {
        BOOL handled = _scrollTarget != nil;
        [self finishScroll:phase == kCGScrollPhaseEnded];
        return handled ? NULL : event;
    }
    if (_ignoredScroll) return event;
    if (!_scrollTarget) {
        CGEventFlags flags = CGEventGetFlags(event);
        BOOL anywhere = (flags & kCGEventFlagMaskSecondaryFn) != 0;
        BOOL command = (flags & kCGEventFlagMaskCommand) != 0;
        if (!command) _scrollTarget = [_manager targetAtPoint:CGEventGetLocation(event) anywhere:anywhere dock:_dock menu:_menuBar];
        if (!_scrollTarget) { _ignoredScroll = YES; return event; }
        _scrollMode = Mode(flags);
        BOOL invertedBySystem = [NSEvent eventWithCGEvent:event].directionInvertedFromDevice;
        _invertHorizontal = invertedBySystem != _reverseHorizontal;
        _invertVertical = invertedBySystem != _reverseVertical;
        _eatMomentum = YES;
    }
    _scrollUsesPhases = _scrollUsesPhases || phase != 0;

    CGFloat dx = (CGFloat)CGEventGetIntegerValueField(event, kCGScrollWheelEventPointDeltaAxis2);
    CGFloat dy = (CGFloat)CGEventGetIntegerValueField(event, kCGScrollWheelEventPointDeltaAxis1);
    // AppKit exposes whether the user's scrolling preference inverted the device deltas.
    if (_invertHorizontal) dx = -dx;
    if (_invertVertical) dy = -dy;
    int direction = tr_motion_add(_motion, dx, dy);
    NSInteger action = tr_action(direction, (int)_scrollTarget.surface, _scrollMode, (int)_manager.grid);
    if (_scrollAction != action) {
        _scrollAction = action;
        if (_manager.previewEnabled) {
            NSUInteger generation = ++_previewGeneration;
            TRTarget *target = _scrollTarget;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self->_previewGeneration == generation) [self->_manager preview:action target:target];
            });
        }
    }
    dispatch_time_t deadline = _scrollUsesPhases ? DISPATCH_TIME_FOREVER
        : dispatch_time(DISPATCH_TIME_NOW, 135 * NSEC_PER_MSEC);
    dispatch_source_set_timer(_scrollIdle, deadline, DISPATCH_TIME_FOREVER, 8 * NSEC_PER_MSEC);
    return NULL;
}

- (void)magnify:(NSEvent *)event {
    if (!_pinches) return;
    NSTimeInterval now = event.timestamp;
    BOOL began = event.phase & NSEventPhaseBegan;
    BOOL ended = event.phase & (NSEventPhaseEnded | NSEventPhaseCancelled);
    if (began || now - _lastMagnify > 0.38) {
        _magnification = 0;
        _pinchTarget = nil;
        _pinchCommitted = NO;
        CGPoint point = event.CGEvent ? CGEventGetLocation(event.CGEvent) : CGPointZero;
        if (!event.CGEvent) {
            NSPoint mouse = NSEvent.mouseLocation;
            point = CGPointMake(mouse.x, NSMaxY(NSScreen.screens.firstObject.frame) - mouse.y);
        }
        BOOL anywhere = (event.modifierFlags & NSEventModifierFlagFunction) != 0;
        _pinchTarget = [_manager targetAtPoint:point anywhere:anywhere dock:_dock menu:NO];
    }
    _lastMagnify = now;
    _magnification += event.magnification;
    if (!ended && !_pinchCommitted && _pinchTarget && fabs(_magnification) > 0.17) {
        _pinchCommitted = YES;
        NSInteger action = _magnification > 0 ? TRFullScreen : TRClose;
        if (_pinchTarget.surface == TRDockSurface) action = _magnification > 0 ? TRDockShow : TRDockQuit;
        TRTarget *target = _pinchTarget;
        dispatch_async(dispatch_get_main_queue(), ^{ [self->_manager perform:action target:target]; });
    }
    if (ended) _pinchTarget = nil;
}
@end
