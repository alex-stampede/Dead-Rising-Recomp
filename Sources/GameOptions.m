#import <AppKit/AppKit.h>
#import <stdlib.h>
#import <QuartzCore/QuartzCore.h>
#import "GameLanguage.h"

static const NSNotificationName DROptionsVisibility = @"DROptionsVisibility";
__attribute__((visibility("default"))) void DRNotifyOptionsVisible(bool visible) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:DROptionsVisibility
                                                           object:@(visible)];
    });
}

static NSString *const DRPreferences = @"local.deadrising.launcher";

@interface DRGameOptions : NSObject <NSWindowDelegate>
@property NSPanel *panel;
@property NSButton *entryButton;
@property BOOL nativeOptionsVisible;
@property NSPopUpButton *language;
@property NSPopUpButton *resolution;
@property NSPopUpButton *scale;
@property NSPopUpButton *antialiasing;
@property NSArray<NSButton *> *toggles;
@property NSTextField *message;
@end

@implementation DRGameOptions

+ (void)load {
    dispatch_async(dispatch_get_main_queue(), ^{
        static DRGameOptions *options;
        options = [DRGameOptions new];
        [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
            if (event.keyCode != 96) return event; // F5
            if (!event.isARepeat) [options open:nil];
            return nil;
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidBecomeKeyNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [options installMenu];
            }];
        [NSNotificationCenter.defaultCenter addObserverForName:DROptionsVisibility
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                options.nativeOptionsVisible = [note.object boolValue];
                [options refreshEntry];
            }];
        [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResizeNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [options refreshEntry];
            }];
        [options installMenu];
    });
}

- (void)refreshEntry {
    if (!self.nativeOptionsVisible) {
        [self.entryButton removeFromSuperview];
        self.entryButton = nil;
        return;
    }
    NSWindow *window = NSApp.mainWindow ?: NSApp.keyWindow;
    NSView *view = window.contentView;
    if (!view || window == self.panel) return;
    if (!self.entryButton || self.entryButton.superview != view) {
        [self.entryButton removeFromSuperview];
        self.entryButton = [NSButton buttonWithTitle:DRText(0) target:self action:@selector(open:)];
        self.entryButton.bordered = NO;
        self.entryButton.wantsLayer = YES;
        self.entryButton.layer.backgroundColor = [NSColor colorWithWhite:0 alpha:0.8].CGColor;
        self.entryButton.layer.borderColor = [NSColor colorWithRed:0.72 green:0.62 blue:0.13 alpha:1].CGColor;
        self.entryButton.layer.borderWidth = 1.5;
        self.entryButton.attributedTitle = [[NSAttributedString alloc] initWithString:DRText(0)
            attributes:@{NSForegroundColorAttributeName: NSColor.whiteColor,
                         NSFontAttributeName: [NSFont systemFontOfSize:13 weight:NSFontWeightHeavy]}];
        [view addSubview:self.entryButton positioned:NSWindowAbove relativeTo:nil];
    }
    CGFloat width = MIN(176, NSWidth(view.bounds) * 0.32);
    CGFloat top = NSHeight(view.bounds) * 0.075;
    CGFloat y = view.isFlipped ? top : NSHeight(view.bounds) - top - 28;
    self.entryButton.frame = NSMakeRect(NSWidth(view.bounds) * 0.875 - width, y, width, 28);
    self.entryButton.hidden = self.panel.isVisible;
}

- (void)installMenu {
    NSMenu *mainMenu = NSApp.mainMenu;
    if (!mainMenu || [mainMenu itemWithTitle:DRText(1)]) return;
    NSMenuItem *root = [[NSMenuItem alloc] initWithTitle:DRText(1) action:nil keyEquivalent:@""];
    NSMenu *submenu = [[NSMenu alloc] initWithTitle:DRText(1)];
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:DRText(2)
        action:@selector(open:) keyEquivalent:@""];
    item.target = self;
    [submenu addItem:item];
    [submenu addItem:NSMenuItem.separatorItem];
    NSArray<NSArray<NSString *> *> *links = @[
        @[DRText(18), @"Controls.toml"], @[DRText(19), @"UserData"],
        @[DRText(20), @"Logs"]
    ];
    for (NSArray<NSString *> *link in links) {
        NSMenuItem *shortcut = [[NSMenuItem alloc] initWithTitle:link[0]
            action:@selector(openData:) keyEquivalent:@""];
        shortcut.target = self;
        shortcut.representedObject = link[1];
        [submenu addItem:shortcut];
    }
    root.submenu = submenu;
    [mainMenu addItem:root];
}

- (void)openData:(NSMenuItem *)sender {
    NSURL *home = [NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory
                                                      inDomain:NSUserDomainMask appropriateForURL:nil
                                                         create:NO error:nil];
    NSURL *file = [[home URLByAppendingPathComponent:@"Dead Rising Recompiled"]
                   URLByAppendingPathComponent:sender.representedObject];
    if (!file) return;
    if ([sender.representedObject isEqual:@"Controls.toml"]) {
        [NSWorkspace.sharedWorkspace openURL:file];
    } else {
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[file]];
    }
}

- (NSUserDefaults *)preferences {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:DRPreferences];
    [defaults registerDefaults:@{
        @"resolution": @"1280 × 720", @"scale": @1, @"antiAliasing": @"none",
        @"language": @1, @"fullscreen": @YES, @"vsync": @YES, @"mipBase": @YES, @"performanceHUD": @NO
    }];
    return defaults;
}

- (void)open:(id)sender {
    if (self.panel.isVisible) { [self close:nil]; return; }
    NSWindow *game = NSApp.keyWindow ?: NSApp.mainWindow;
    if (!game) return;

    NSStackView *content = [[NSStackView alloc] initWithFrame:NSZeroRect];
    content.orientation = NSUserInterfaceLayoutOrientationVertical;
    content.alignment = NSLayoutAttributeLeading;
    content.spacing = 12;
    self.resolution = [self picker:@[@"1280 × 720", @"1920 × 1080", @"2560 × 1440", @"3840 × 2160"]
                            label:DRText(3) inStack:content];
    self.scale = [self picker:@[DRText(21), DRText(22)] label:DRText(4) inStack:content];
    self.antialiasing = [self picker:@[DRText(11), @"FXAA", DRText(12)] label:DRText(5) inStack:content];

    self.language = [self picker:@[@"English", @"日本語", @"Deutsch", @"Français", @"Español", @"Italiano"]
                            label:DRText(6) inStack:content];
    [self.language selectItemAtIndex:DRActiveLanguage() - 1];
    NSArray<NSString *> *labels = @[DRText(7), DRText(8), DRText(9), DRText(10)];
    NSArray<NSString *> *keys = @[@"fullscreen", @"vsync", @"mipBase", @"performanceHUD"];
    NSMutableArray<NSButton *> *toggles = [NSMutableArray array];
    NSUserDefaults *defaults = self.preferences;
    for (NSUInteger index = 0; index < labels.count; ++index) {
        NSButton *toggle = [NSButton checkboxWithTitle:labels[index] target:nil action:nil];
        toggle.state = [defaults boolForKey:keys[index]] ? NSControlStateValueOn : NSControlStateValueOff;
        [toggles addObject:toggle];
        [content addArrangedSubview:toggle];
    }
    self.toggles = toggles;
    [self.resolution selectItemWithTitle:[defaults stringForKey:@"resolution"]];
    [self.scale selectItemAtIndex:[defaults integerForKey:@"scale"] == 2 ? 1 : 0];
    NSArray *modes = @[@"none", @"fxaa", @"fxaa_extreme"];
    NSUInteger mode = [modes indexOfObject:[defaults stringForKey:@"antiAliasing"]];
    [self.antialiasing selectItemAtIndex:mode == NSNotFound ? 0 : (NSInteger)mode];

    self.message = [NSTextField wrappingLabelWithString:DRText(13)];
    self.message.textColor = NSColor.secondaryLabelColor;
    [content addArrangedSubview:self.message];
    NSButton *save = [NSButton buttonWithTitle:DRText(14) target:self action:@selector(save:)];
    NSButton *close = [NSButton buttonWithTitle:DRText(16) target:self action:@selector(close:)];
    close.keyEquivalent = @"\033";
    NSButton *restart = [NSButton buttonWithTitle:DRText(15) target:self action:@selector(restart:)];
    NSStackView *actions = [NSStackView stackViewWithViews:@[save, restart, close]];
    [content addArrangedSubview:actions];

    NSView *container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 398)];
    container.wantsLayer = YES;
    container.layer.backgroundColor = [NSColor colorWithWhite:0.06 alpha:1].CGColor;
    CALayer *rule = [CALayer layer];
    rule.frame = CGRectMake(0, 394, 500, 4);
    rule.backgroundColor = [NSColor colorWithRed:0.72 green:0.62 blue:0.13 alpha:1].CGColor;
    [container.layer addSublayer:rule];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:22],
        [content.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-22],
        [content.topAnchor constraintEqualToAnchor:container.topAnchor constant:20],
        [content.bottomAnchor constraintLessThanOrEqualToAnchor:container.bottomAnchor constant:-16]
    ]];
    self.panel = [[NSPanel alloc] initWithContentRect:container.frame
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
    self.panel.delegate = self;
    self.panel.title = DRText(0);
    self.panel.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.panel.collectionBehavior = NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.panel.contentView = container;
    self.entryButton.hidden = YES;
    [game beginSheet:self.panel completionHandler:^(__unused NSModalResponse result) {
        self.panel = nil;
        [self refreshEntry];
    }];
}

- (NSPopUpButton *)picker:(NSArray<NSString *> *)values label:(NSString *)label inStack:(NSStackView *)content {
    NSPopUpButton *picker = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [picker addItemsWithTitles:values];
    [picker setAccessibilityLabel:label];
    NSTextField *name = [NSTextField labelWithString:label];
    [name.widthAnchor constraintEqualToConstant:190].active = YES;
    [content addArrangedSubview:[NSStackView stackViewWithViews:@[name, picker]]];
    return picker;
}

- (void)save:(id)sender {
    NSUserDefaults *defaults = self.preferences;
    [defaults setObject:self.resolution.titleOfSelectedItem forKey:@"resolution"];
    [defaults setInteger:self.scale.indexOfSelectedItem + 1 forKey:@"scale"];
    NSArray *modes = @[@"none", @"fxaa", @"fxaa_extreme"];
    [defaults setObject:modes[self.antialiasing.indexOfSelectedItem] forKey:@"antiAliasing"];
    NSArray *keys = @[@"fullscreen", @"vsync", @"mipBase", @"performanceHUD"];
    for (NSUInteger index = 0; index < keys.count; ++index) {
        [defaults setBool:self.toggles[index].state == NSControlStateValueOn forKey:keys[index]];
    }
    [defaults setInteger:self.language.indexOfSelectedItem + 1 forKey:@"language"];
    [defaults synchronize];
    self.message.stringValue = DRText(17);
}

- (void)restart:(id)sender {
    [self save:nil];
    const char *path = getenv("DR_LAUNCHER_PATH");
    NSWindow *game = self.panel.sheetParent;
    if (!path || !game) return;

    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/bin/sh"];
    task.arguments = @[@"-c",
        @"for i in $(/usr/bin/seq 1 45); do "
         "if ! kill -0 \"$1\" 2>/dev/null; then exec /usr/bin/open -F \"$2\" --args --play; fi; "
         "/bin/sleep 1; done; exit 1",
        @"dr-restart", @(NSProcessInfo.processInfo.processIdentifier).stringValue,
        [NSString stringWithUTF8String:path]];
    NSError *error = nil;
    if (![task launchAndReturnError:&error]) {
        self.message.stringValue = error.localizedDescription;
        return;
    }
    [self close:nil];
    [game performClose:nil];
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
    [self close:nil];
    return NO;
}

- (void)close:(id)sender {
    [self.panel.sheetParent endSheet:self.panel];
    [self.panel orderOut:nil];
}
@end
