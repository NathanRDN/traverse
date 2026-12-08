#import "Traverse.h"
#import "Updates.h"
#import <ServiceManagement/ServiceManagement.h>

static NSColor *Color(CGFloat red, CGFloat green, CGFloat blue) {
    return [NSColor colorWithSRGBRed:red green:green blue:blue alpha:1];
}
static NSColor *Ink(void) { return Color(0.06, 0.13, 0.15); }
static NSColor *Mint(void) { return Color(0.40, 0.94, 0.77); }
static NSColor *Faint(void) { return Color(0.63, 0.73, 0.72); }
static NSColor *Paper(void) { return Color(0.94, 0.97, 0.94); }
static NSColor *Slate(void) { return Color(0.10, 0.20, 0.22); }

static NSTextField *Label(NSView *view, NSString *text, NSRect frame, CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *field = [NSTextField labelWithString:text];
    field.frame = frame;
    field.font = [NSFont systemFontOfSize:size weight:weight];
    field.textColor = color;
    field.lineBreakMode = NSLineBreakByTruncatingTail;
    [view addSubview:field];
    return field;
}

static NSView *Card(NSView *view, NSRect frame, NSColor *color, CGFloat radius) {
    NSView *card = [[NSView alloc] initWithFrame:frame];
    card.wantsLayer = YES;
    card.layer.cornerRadius = radius;
    card.layer.backgroundColor = color.CGColor;
    [view addSubview:card];
    return card;
}

@interface TRDiagram : NSView
@property(nonatomic) NSInteger grid;
@property(nonatomic) BOOL compass;
@end

@implementation TRDiagram
- (void)drawRect:(NSRect)dirty {
    if (self.compass) {
        CGFloat cx = NSMidX(self.bounds), cy = NSMidY(self.bounds) + 2;
        NSRect screen = NSMakeRect(cx - 36, cy - 25, 72, 50);
        [[Mint() colorWithAlphaComponent:0.23] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:screen xRadius:9 yRadius:9] fill];
        [Mint() setStroke];
        NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:screen xRadius:9 yRadius:9];
        path.lineWidth = 1.5;
        [path stroke];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(cx - 28, cy + 14, 56, 4) xRadius:2 yRadius:2] fill];
        NSArray<NSString *> *arrows = @[@"↑", @"↗", @"→", @"↘", @"↓", @"↙", @"←", @"↖"];
        NSDictionary *attributes = @{NSFontAttributeName: [NSFont systemFontOfSize:20 weight:NSFontWeightMedium], NSForegroundColorAttributeName: Mint()};
        for (NSInteger index = 0; index < 8; index++) {
            CGFloat theta = M_PI_2 - index * M_PI_4;
            NSSize size = [arrows[index] sizeWithAttributes:attributes];
            [arrows[index] drawAtPoint:NSMakePoint(cx + 101 * cos(theta) - size.width / 2,
                                                     cy + 70 * sin(theta) - size.height / 2) withAttributes:attributes];
        }
        return;
    }
    NSInteger cols = self.grid == 2 ? 2 : 3;
    NSInteger rows = self.grid == 4 ? 3 : 2;
    NSRect area = NSInsetRect(self.bounds, 8, 8);
    CGFloat margin = 4;
    CGFloat width = (area.size.width - (cols - 1) * margin) / cols;
    CGFloat height = (area.size.height - (rows - 1) * margin) / rows;
    for (NSInteger row = 0; row < rows; row++) {
        for (NSInteger col = 0; col < cols; col++) {
            NSColor *color = (!row && !col) ? Mint() : [Mint() colorWithAlphaComponent:0.31];
            [color setFill];
            NSRect tile = NSMakeRect(area.origin.x + col * (width + margin),
                                    NSMaxY(area) - (row + 1) * height - row * margin, width, height);
            [[NSBezierPath bezierPathWithRoundedRect:tile xRadius:5 yRadius:5] fill];
        }
    }
}
@end

@interface TRApp : NSObject <NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate>
@end

@implementation TRApp {
    TRWindowManager *_manager;
    TRInput *_input;
    TRUpdates *_updates;
    __weak NSButton *_loginButton;
    __weak NSButton *_loginApproval;
    NSStatusItem *_statusItem;
    NSMenu *_menu;
    NSMenuItem *_permissionsItem;
    NSMenuItem *_pausedItem;
    NSMenuItem *_gridItem;
    NSWindow *_settings;
    NSTextField *_statusLabel;
    NSTextField *_footer;
    NSView *_body;
    NSButton *_permissionButton;
    NSTimer *_permissionTimer;
    TRTarget *_menuWindow;
    BOOL _paused;
    NSInteger _tab;
    NSUInteger _messageGeneration;
}

- (NSUserDefaults *)defaults { return NSUserDefaults.standardUserDefaults; }

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSUserDefaults *defaults = self.defaults;
    BOOL previousInversion = [defaults boolForKey:@"Reverse"];
    [defaults registerDefaults:@{
        @"Swipes":@YES, @"Pinches":@YES, @"Dock":@YES, @"MenuBar":@NO,
        @"Shortcuts":@YES, @"Preview":@YES, @"ReverseHorizontal":@(previousInversion), @"ReverseVertical":@NO,
        @"WeeklyUpdates":@YES, @"Grid":@2, @"Gap":@8, @"Keys":@0, @"Paused":@NO
    }];
    _manager = [TRWindowManager new];
    _manager.grid = MAX(2, MIN(4, [defaults integerForKey:@"Grid"]));
    _manager.gap = [defaults doubleForKey:@"Gap"];
    _manager.previewEnabled = [defaults boolForKey:@"Preview"];
    __weak typeof(self) weakSelf = self;
    _manager.feedback = ^(NSString *message) { [weakSelf showMessage:message]; };
    _input = [[TRInput alloc] initWithManager:_manager];
    _input.swipes = [defaults boolForKey:@"Swipes"];
    _input.pinches = [defaults boolForKey:@"Pinches"];
    _input.dock = [defaults boolForKey:@"Dock"];
    _input.menuBar = [defaults boolForKey:@"MenuBar"];
    _input.reverseHorizontal = [defaults boolForKey:@"ReverseHorizontal"];
    _input.reverseVertical = [defaults boolForKey:@"ReverseVertical"];
    _input.keys = [defaults integerForKey:@"Keys"];
    _input.shortcuts = [defaults boolForKey:@"Shortcuts"];
    _paused = [defaults boolForKey:@"Paused"];

    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    _updates = [[TRUpdates alloc] initWithDefaults:defaults installedVersion:version updateAvailable:^(NSString *latest, NSURL *url) {
        [weakSelf offerUpdate:latest url:url];
    }];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(woke:)
                                                          name:NSWorkspaceDidWakeNotification object:nil];
    [_updates reschedule];
    [self createMenu];
    [self refreshPermissions];
    if (![defaults boolForKey:@"HasLaunched"]) {
        [defaults setBool:YES forKey:@"HasLaunched"];
        [self openSettings:nil];
    }
}

- (void)woke:(NSNotification *)notification { [_updates reschedule]; }

- (void)offerUpdate:(NSString *)version url:(NSURL *)url {
    NSAlert *alert = [NSAlert new];
    alert.messageText = [NSString stringWithFormat:@"Traverse %@ est disponible", version];
    alert.informativeText = @"Tu peux consulter les nouveautés et télécharger la mise à jour sur GitHub.";
    [alert addButtonWithTitle:@"Voir la mise à jour"];
    [alert addButtonWithTitle:@"Plus tard"];
    [NSApp activateIgnoringOtherApps:YES];
    if ([alert runModal] == NSAlertFirstButtonReturn) [NSWorkspace.sharedWorkspace openURL:url];
}

- (void)applicationDidBecomeActive:(NSNotification *)notification { [self refreshLogin]; }

- (void)applicationWillTerminate:(NSNotification *)notification {
    [_input stop];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible {
    [self openSettings:nil];
    return YES;
}

- (NSMenuItem *)item:(NSString *)title action:(SEL)action inMenu:(NSMenu *)menu {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:@""];
    item.target = self;
    [menu addItem:item];
    return item;
}

- (void)createMenu {
    _statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    NSImage *glyph = [NSImage imageWithSystemSymbolName:@"rectangle.split.2x1" accessibilityDescription:@"Traverse"];
    _statusItem.button.image = glyph;
    _statusItem.button.toolTip = @"Traverse";
    _menu = [[NSMenu alloc] initWithTitle:@"Traverse"];
    _menu.delegate = self;
    _menu.autoenablesItems = NO;
    _statusItem.menu = _menu;
    _permissionsItem = [self item:@"Autorisations…" action:@selector(openSettings:) inMenu:_menu];
    _pausedItem = [self item:@"Suspendre les gestes et raccourcis" action:@selector(togglePause:) inMenu:_menu];
    [_menu addItem:NSMenuItem.separatorItem];

    NSMenuItem *positions = [self item:@"Placer la fenêtre" action:NULL inMenu:_menu];
    NSMenu *placement = [[NSMenu alloc] initWithTitle:positions.title];
    placement.autoenablesItems = NO;
    positions.submenu = placement;
    NSArray *names = @[@"Remplir l’écran", @"Moitié gauche", @"Moitié droite", @"Coin haut gauche",
                       @"Coin haut droit", @"Coin bas gauche", @"Coin bas droit", @"Minimiser",
                       @"Moitié haute", @"Moitié basse", @"Plein écran", @"Fermer", @"Restaurer la taille"];
    for (NSInteger index = 0; index < (NSInteger)names.count; index++) {
        [self item:names[index] action:@selector(runAction:) inMenu:placement].tag = index + 1;
    }
    _gridItem = [self item:@"Placer dans la grille" action:NULL inMenu:_menu];
    [self updateGridMenu];
    NSMenuItem *screens = [self item:@"Écrans et bureaux" action:NULL inMenu:_menu];
    NSMenu *screenMenu = [[NSMenu alloc] initWithTitle:screens.title];
    screens.submenu = screenMenu;
    NSArray *screenTitles = @[@"Écran au-dessus", @"Écran à droite", @"Écran en dessous", @"Écran à gauche",
                              @"Bureau précédent", @"Bureau suivant"];
    for (NSInteger i = 0; i < (NSInteger)screenTitles.count; i++) {
        [self item:screenTitles[i] action:@selector(runAction:) inMenu:screenMenu].tag = TRScreenUp + i;
    }
    [self item:@"Ajuster les séparateurs" action:@selector(toggleDividers:) inMenu:_menu];
    [_menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *settings = [self item:@"Réglages…" action:@selector(openSettings:) inMenu:_menu];
    settings.keyEquivalent = @",";
    NSMenuItem *quit = [self item:@"Quitter Traverse" action:@selector(quit:) inMenu:_menu];
    quit.keyEquivalent = @"q";
}

- (void)updateGridMenu {
    NSMenu *gridMenu = [[NSMenu alloc] initWithTitle:_gridItem.title];
    _gridItem.submenu = gridMenu;
    NSInteger cols = _manager.grid == 2 ? 2 : 3;
    NSInteger rows = _manager.grid == 4 ? 3 : 2;
    NSArray *columns = cols == 2 ? @[@"Gauche", @"Droite"] : @[@"Gauche", @"Centre", @"Droite"];
    NSArray *lines = rows == 2 ? @[@"Haut", @"Bas"] : @[@"Haut", @"Milieu", @"Bas"];
    NSInteger corners[] = {TRTopLeft, TRTopRight, TRBottomLeft, TRBottomRight};
    for (NSInteger row = 0; row < rows; row++) {
        for (NSInteger col = 0; col < cols; col++) {
            NSInteger index = row * cols + col;
            NSString *title = [NSString stringWithFormat:@"%@ · %@", lines[row], columns[col]];
            [self item:title action:@selector(runAction:) inMenu:gridMenu].tag = cols == 2 ? corners[index] : TRGridBase + index;
        }
    }
    if (_manager.grid == 3) {
        [gridMenu addItem:NSMenuItem.separatorItem];
        for (NSInteger col = 0; col < cols; col++)
            [self item:[NSString stringWithFormat:@"Colonne %@", [columns[col] lowercaseString]]
                action:@selector(runAction:) inMenu:gridMenu].tag = TRGridBase + 9 + col;
    }
}

- (void)menuWillOpen:(NSMenu *)menu {
    [self refreshPermissions];
    _menuWindow = AXIsProcessTrusted() ? [_manager frontTarget] : nil;
}

- (void)runAction:(NSMenuItem *)sender {
    [_manager perform:sender.tag target:_menuWindow ?: [_manager frontTarget]];
}

- (void)toggleDividers:(id)sender {
    if (AXIsProcessTrusted()) [_manager showDividers];
    else [self openSettings:nil];
}

- (void)quit:(id)sender { [NSApp terminate:sender]; }

- (void)togglePause:(id)sender {
    _paused = !_paused;
    [self.defaults setBool:_paused forKey:@"Paused"];
    if (_paused) {
        [_input stop];
        [_manager hideDividers];
    }
    [self refreshPermissions];
}

- (void)refreshPermissions {
    BOOL trusted = AXIsProcessTrusted();
    BOOL live = !_paused && trusted && [_input start];
    _permissionsItem.hidden = trusted && live;
    _pausedItem.title = _paused ? @"Reprendre les gestes et raccourcis" : @"Suspendre les gestes et raccourcis";
    _statusItem.button.appearsDisabled = !live;
    _statusLabel.stringValue = _paused ? @"En pause" : live ? @"Actif" : @"Accès requis";
    _statusLabel.textColor = live ? Mint() : Faint();
    _permissionButton.hidden = live;
    _permissionButton.title = _paused ? @"Reprendre" : @"Autoriser";
    if (live) { [_permissionTimer invalidate]; _permissionTimer = nil; }
}

- (void)requestPermission:(id)sender {
    if (_paused) { [self togglePause:nil]; return; }
    if (!AXIsProcessTrusted()) {
        NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
        [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
        [self showMessage:@"Active Traverse dans Accessibilité."];
    } else {
        CGRequestListenEventAccess();
        [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"]];
        [self showMessage:@"Active Traverse dans Surveillance de l’entrée, puis relance l’app si macOS le demande."];
    }
    if (!_permissionTimer)
        _permissionTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(permissionTick:) userInfo:nil repeats:YES];
    [self refreshPermissions];
}

- (void)permissionTick:(NSTimer *)timer { [self refreshPermissions]; }
- (void)windowWillClose:(NSNotification *)notification {
    [_permissionTimer invalidate];
    _permissionTimer = nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_settings.visible) return;
        self->_settings = nil;
        self->_statusLabel = nil;
        self->_permissionButton = nil;
        self->_body = nil;
        self->_footer = nil;
    });
}

- (void)showMessage:(NSString *)message {
    if (_settings.visible) {
        _footer.stringValue = message;
        NSUInteger generation = ++_messageGeneration;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (self->_messageGeneration == generation) [self updateFooter];
        });
    } else {
        _statusItem.button.toolTip = [@"Traverse · " stringByAppendingString:message];
    }
}

- (void)updateFooter {
    BOOL swish = NO;
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if ([app.localizedName isEqualToString:@"Swish"]) { swish = YES; break; }
    }
    _footer.stringValue = swish ? @"Swish est ouvert. Quitte-le avant de tester les mêmes gestes." : @"Les gestes et préférences sont traités sur ce Mac.";
}

- (void)openSettings:(id)sender {
    if (!_settings) {
        NSRect bounds = NSMakeRect(0, 0, 672, 522);
        _settings = [[NSWindow alloc] initWithContentRect:bounds styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
        _settings.title = @"Réglages de Traverse";
        _settings.titleVisibility = NSWindowTitleHidden;
        _settings.titlebarAppearsTransparent = YES;
        _settings.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        _settings.backgroundColor = Ink();
        _settings.releasedWhenClosed = NO;
        _settings.delegate = self;
        [_settings center];
        NSView *root = _settings.contentView;
        NSView *icon = Card(root, NSMakeRect(26, 447, 49, 49), Mint(), 14);
        NSImageView *image = [[NSImageView alloc] initWithFrame:NSMakeRect(11, 12, 27, 24)];
        image.image = [NSImage imageWithSystemSymbolName:@"rectangle.split.2x1" accessibilityDescription:nil];
        image.contentTintColor = Ink();
        image.imageScaling = NSImageScaleProportionallyUpOrDown;
        [icon addSubview:image];
        Label(root, @"Traverse", NSMakeRect(89, 469, 250, 30), 28, NSFontWeightSemibold, Paper());
        Label(root, @"Gestes de fenêtre pour macOS", NSMakeRect(91, 448, 316, 17), 13, NSFontWeightRegular, Faint());

        _statusLabel = Label(root, @"", NSMakeRect(535, 474, 107, 18), 13, NSFontWeightSemibold, Mint());
        _statusLabel.alignment = NSTextAlignmentRight;
        _permissionButton = [NSButton buttonWithTitle:@"Autoriser" target:self action:@selector(requestPermission:)];
        _permissionButton.frame = NSMakeRect(552, 440, 94, 27);
        _permissionButton.bezelStyle = NSBezelStyleRounded;
        [root addSubview:_permissionButton];

        NSSegmentedControl *tabs = [NSSegmentedControl segmentedControlWithLabels:@[@"Gestes", @"Grille et clavier", @"Général"]
             trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(selectTab:)];
        tabs.segmentStyle = NSSegmentStyleRounded;
        tabs.frame = NSMakeRect(27, 400, 375, 29);
        [tabs setWidth:123 forSegment:0];
        [tabs setWidth:123 forSegment:1];
        [tabs setWidth:123 forSegment:2];
        tabs.selectedSegment = _tab;
        [root addSubview:tabs];
        _body = [[NSView alloc] initWithFrame:NSMakeRect(26, 47, 620, 338)];
        [root addSubview:_body];
        _footer = Label(root, @"", NSMakeRect(27, 25, 618, 17), 11, NSFontWeightMedium, Faint());
        NSTextField *credit = Label(root, @"Made for People by Augmented Nathan",
                                    NSMakeRect(27, 8, 618, 15), 10, NSFontWeightMedium, Faint());
        credit.alignment = NSTextAlignmentRight;
        [self renderBody];
    }
    [self refreshPermissions];
    [self refreshLogin];
    [self updateFooter];
    [NSApp activateIgnoringOtherApps:YES];
    [_settings makeKeyAndOrderFront:nil];
}

- (void)selectTab:(NSSegmentedControl *)sender {
    _tab = sender.selectedSegment;
    [self renderBody];
}

- (NSButton *)check:(NSString *)title key:(NSString *)key inView:(NSView *)view at:(NSRect)frame {
    NSButton *button = [NSButton checkboxWithTitle:title target:self action:@selector(changeCheck:)];
    button.frame = frame;
    button.identifier = key;
    button.state = [self.defaults boolForKey:key] ? NSControlStateValueOn : NSControlStateValueOff;
    [view addSubview:button];
    return button;
}

- (void)changeCheck:(NSButton *)sender {
    NSString *key = sender.identifier;
    BOOL on = sender.state == NSControlStateValueOn;
    [self.defaults setBool:on forKey:key];
    if ([key isEqualToString:@"Swipes"]) _input.swipes = on;
    else if ([key isEqualToString:@"Pinches"]) _input.pinches = on;
    else if ([key isEqualToString:@"Dock"]) _input.dock = on;
    else if ([key isEqualToString:@"MenuBar"]) _input.menuBar = on;
    else if ([key isEqualToString:@"Shortcuts"]) _input.shortcuts = on;
    else if ([key isEqualToString:@"ReverseHorizontal"]) _input.reverseHorizontal = on;
    else if ([key isEqualToString:@"ReverseVertical"]) _input.reverseVertical = on;
    else if ([key isEqualToString:@"Preview"]) _manager.previewEnabled = on;
    else if ([key isEqualToString:@"WeeklyUpdates"]) [_updates reschedule];
}

- (void)selectGrid:(NSSegmentedControl *)sender {
    _manager.grid = sender.selectedSegment + 2;
    [self.defaults setInteger:_manager.grid forKey:@"Grid"];
    [_manager hideDividers];
    [self updateGridMenu];
    [self renderBody];
}

- (void)selectGap:(NSSegmentedControl *)sender {
    CGFloat gaps[] = {0, 8, 16, 24};
    _manager.gap = gaps[sender.selectedSegment];
    [self.defaults setDouble:_manager.gap forKey:@"Gap"];
}

- (void)selectKeys:(NSSegmentedControl *)sender {
    _input.keys = sender.selectedSegment;
    [self.defaults setInteger:_input.keys forKey:@"Keys"];
}

- (void)changeLogin:(NSButton *)sender {
    NSError *error = nil;
    SMAppService *service = SMAppService.mainAppService;
    BOOL registered = service.status == SMAppServiceStatusEnabled || service.status == SMAppServiceStatusRequiresApproval;
    BOOL ok = registered ? [service unregisterAndReturnError:&error] : [service registerAndReturnError:&error];
    [self refreshLogin];
    if (!ok) [self showMessage:error.localizedDescription ?: @"Déplace Traverse dans Applications et réessaie."];
}

- (void)refreshLogin {
    if (!_loginButton) return;
    SMAppServiceStatus status = SMAppService.mainAppService.status;
    BOOL pending = status == SMAppServiceStatusRequiresApproval;
    _loginButton.state = pending ? NSControlStateValueMixed :
                         status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    _loginApproval.hidden = !pending;
}

- (void)openLoginSettings:(id)sender { [SMAppService openSystemSettingsLoginItems]; }

- (void)line:(NSString *)text in:(NSView *)view y:(CGFloat)y {
    Label(view, text, NSMakeRect(19, y, NSWidth(view.bounds) - 36, 16), 12, NSFontWeightRegular, Faint());
}

- (void)renderBody {
    for (NSView *child in _body.subviews.copy) [child removeFromSuperview];
    if (_tab == 0) {
        NSView *large = Card(_body, NSMakeRect(0, 87, 267, 251), Slate(), 17);
        Label(large, @"Sur la barre de titre", NSMakeRect(18, 213, 230, 21), 17, NSFontWeightSemibold, Paper());
        TRDiagram *diagram = [[TRDiagram alloc] initWithFrame:NSMakeRect(0, 39, 267, 160)];
        diagram.compass = YES;
        [large addSubview:diagram];
        [self line:@"Survole, puis glisse à deux doigts." in:large y:17];

        NSView *list = Card(_body, NSMakeRect(279, 87, 341, 251), Slate(), 17);
        Label(list, @"Fenêtres, écrans et bureaux", NSMakeRect(19, 214, 305, 22), 17, NSFontWeightSemibold, Paper());
        [self check:@"Glissés sur les fenêtres" key:@"Swipes" inView:list at:NSMakeRect(18, 177, 305, 22)];
        [self line:@"← → moitiés   ↖ ↗ ↙ ↘ coins   ↑ remplir   ↓ minimiser" in:list y:155];
        [self check:@"Pincement sur les fenêtres" key:@"Pinches" inView:list at:NSMakeRect(18, 124, 305, 22)];
        [self line:@"Resserre pour fermer, écarte pour le plein écran." in:list y:102];
        [self line:@"↑ puis ← sans lever les doigts : coin haut gauche." in:list y:81];
        [self line:@"⌥ grille · ⇧ écran voisin · ⌃ bureau voisin" in:list y:61];
        [self line:@"⌃⇧ déplacer vers un bureau · Fn partout" in:list y:37];

        NSView *strip = Card(_body, NSMakeRect(0, 0, 620, 75), Slate(), 17);
        [self check:@"Dock" key:@"Dock" inView:strip at:NSMakeRect(18, 44, 113, 22)];
        [self check:@"Barre des menus" key:@"MenuBar" inView:strip at:NSMakeRect(100, 44, 156, 22)];
        [self check:@"Inverser gauche/droite" key:@"ReverseHorizontal" inView:strip at:NSMakeRect(268, 44, 173, 22)];
        [self check:@"Inverser haut/bas" key:@"ReverseVertical" inView:strip at:NSMakeRect(453, 44, 150, 22)];
        [self line:@"Dock : ↑ afficher, ↓ masquer, ← → fenêtres. Barre des menus : ← → bureaux, ↑ Mission Control." in:strip y:16];
        return;
    }

    if (_tab == 2) {
        NSView *card = Card(_body, NSMakeRect(0, 0, 620, 338), Slate(), 17);
        Label(card, @"Placement", NSMakeRect(18, 296, 260, 22), 17, NSFontWeightSemibold, Paper());
        [self check:@"Afficher l’aperçu du placement" key:@"Preview" inView:card at:NSMakeRect(18, 266, 420, 22)];
        [self line:@"Le placement s’applique quand tu lèves les doigts." in:card y:245];

        Label(card, @"Ouverture de session", NSMakeRect(18, 194, 350, 22), 17, NSFontWeightSemibold, Paper());
        NSButton *login = [NSButton checkboxWithTitle:@"Lancer Traverse à l’ouverture de session" target:self action:@selector(changeLogin:)];
        login.frame = NSMakeRect(18, 161, 350, 22);
        login.allowsMixedState = YES;
        [card addSubview:login];
        _loginButton = login;
        NSButton *approval = [NSButton buttonWithTitle:@"Autoriser dans macOS…" target:self action:@selector(openLoginSettings:)];
        approval.frame = NSMakeRect(364, 158, 238, 28);
        [card addSubview:approval];
        _loginApproval = approval;
        [self refreshLogin];

        Label(card, @"Mises à jour", NSMakeRect(18, 92, 260, 22), 17, NSFontWeightSemibold, Paper());
        [self check:@"Vérifier les mises à jour chaque semaine" key:@"WeeklyUpdates" inView:card at:NSMakeRect(18, 60, 420, 22)];
        [self line:@"Traverse te prévient quand une nouvelle version est disponible sur GitHub." in:card y:36];
        return;
    }

    NSView *grid = Card(_body, NSMakeRect(0, 0, 267, 338), Slate(), 17);
    Label(grid, @"Grille", NSMakeRect(18, 300, 225, 22), 17, NSFontWeightSemibold, Paper());
    NSSegmentedControl *gridChoice = [NSSegmentedControl segmentedControlWithLabels:@[@"2 × 2", @"3 × 2", @"3 × 3"]
         trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(selectGrid:)];
    gridChoice.frame = NSMakeRect(18, 259, 231, 29);
    for (NSInteger i = 0; i < 3; i++) [gridChoice setWidth:74 forSegment:i];
    gridChoice.selectedSegment = _manager.grid - 2;
    [grid addSubview:gridChoice];
    TRDiagram *diagram = [[TRDiagram alloc] initWithFrame:NSMakeRect(17, 146, 232, 99)];
    diagram.grid = _manager.grid;
    [grid addSubview:diagram];
    [self line:@"Espacement entre les fenêtres" in:grid y:117];
    NSSegmentedControl *gap = [NSSegmentedControl segmentedControlWithLabels:@[@"0", @"8", @"16", @"24"]
         trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(selectGap:)];
    gap.frame = NSMakeRect(18, 78, 231, 29);
    for (NSInteger i = 0; i < 4; i++) [gap setWidth:55 forSegment:i];
    gap.selectedSegment = MAX(0, MIN(3, (NSInteger)_manager.gap / 8));
    [grid addSubview:gap];

    NSView *keys = Card(_body, NSMakeRect(279, 0, 341, 338), Slate(), 17);
    Label(keys, @"Raccourcis", NSMakeRect(18, 300, 260, 22), 17, NSFontWeightSemibold, Paper());
    [self check:@"Activer les raccourcis globaux" key:@"Shortcuts" inView:keys at:NSMakeRect(18, 260, 300, 22)];
    NSSegmentedControl *keyChoice = [NSSegmentedControl segmentedControlWithLabels:@[@"Flèches", @"WASD", @"IJKL"]
         trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(selectKeys:)];
    keyChoice.frame = NSMakeRect(18, 221, 294, 29);
    for (NSInteger i = 0; i < 3; i++) [keyChoice setWidth:91 forSegment:i];
    keyChoice.selectedSegment = _input.keys;
    [keys addSubview:keyChoice];
    [self line:@"⌥⌘ + direction   Placer ou minimiser" in:keys y:188];
    [self line:@"⇧⌥⌘ + direction   Déplacer vers un écran" in:keys y:161];
    [self line:@"⌥⌘ 1–9   Demi-écrans et coins" in:keys y:134];
    [self line:@"⇧⌥⌘ 1–9   Cases de la grille" in:keys y:107];
    [self line:@"⌥⌘ F   Plein écran     ⌥⌘ Z   Restaurer" in:keys y:80];
    [self line:@"⌥⌘ G   Afficher ou masquer les séparateurs" in:keys y:54];

}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *application = NSApplication.sharedApplication;
        [application setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) TRApp *delegate = [TRApp new];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}
