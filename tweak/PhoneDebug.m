#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <math.h>

// Diagnostic-only preview: no networking, credentials, hooks or playback changes. Only local launch marker is written.
static NSString *MMPString(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : @"(not available)";
}
static NSString *MMPNumber(id value) {
    if (![value isKindOfClass:NSNumber.class] || !isfinite([value doubleValue]))
        return @"(not available)";
    return [NSString stringWithFormat:@"%.2f", [value doubleValue]];
}
static NSDictionary *MMPInfo(void) {
    return MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo ?: @{};
}
static NSString *MMPReport(NSDictionary *info) {
    id rate = info[MPNowPlayingInfoPropertyPlaybackRate];
    NSString *state = @"Unknown — no rate";
    if (!info.count) state = @"No metadata";
    else if ([rate isKindOfClass:NSNumber.class] && isfinite([rate doubleValue]))
        state = [rate doubleValue] > 0 ? @"Playing" : @"Paused / stopped";
    id artwork = info[MPMediaItemPropertyArtwork];
    NSString *art = [artwork isKindOfClass:MPMediaItemArtwork.class]
        ? @"Available (local artwork object)" : @"Not available";
    NSArray *keys = [[info allKeys] sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        return [[a description] compare:[b description]];
    }];
    return [NSString stringWithFormat:
        @"MaxMusic Presence Debug 0.1.2\n"
         "Mode: local-only (no relay or Discord)\n"
         "Sample: %@\n"
         "iOS: %@\n"
         "App bundle: %@\n"
         "App version: %@\n\n"
         "State: %@\n"
         "Title: %@\n"
         "Artist: %@\n"
         "Album: %@\n"
         "Position (raw seconds): %@\n"
         "Duration (seconds): %@\n"
         "Playback rate: %@\n"
         "Artwork: %@\n"
         "External content ID: %@\n"
         "Metadata keys: %@\n\n"
         "Position is the raw Now Playing value, not an extrapolated clock. External content ID is not a verified video ID.",
        NSDate.date, UIDevice.currentDevice.systemVersion, NSBundle.mainBundle.bundleIdentifier ?: @"Unknown",
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"Unknown",
        state, MMPString(info[MPMediaItemPropertyTitle]), MMPString(info[MPMediaItemPropertyArtist]),
        MMPString(info[MPMediaItemPropertyAlbumTitle]), MMPNumber(info[MPNowPlayingInfoPropertyElapsedPlaybackTime]),
        MMPNumber(info[MPMediaItemPropertyPlaybackDuration]), MMPNumber(rate), art,
        MMPString(info[MPNowPlayingInfoPropertyExternalContentIdentifier]), [keys componentsJoinedByString:@", "]];
}

@interface MMPPreviewController : UIViewController
@property(nonatomic,strong) UITextView *report;
@property(nonatomic,strong) NSTimer *timer;
@end
@implementation MMPPreviewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Music Presence Debug";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Copy" style:UIBarButtonItemStylePlain target:self action:@selector(copySnapshot)];
    self.report = [[UITextView alloc] init];
    self.report.editable = NO;
    self.report.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    self.report.textColor = UIColor.labelColor;
    self.report.backgroundColor = UIColor.systemBackgroundColor;
    self.report.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.report];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.report.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [self.report.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [self.report.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [self.report.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8]
    ]];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refresh];
    __weak MMPPreviewController *weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refresh];
    }];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self.timer invalidate];
    self.timer = nil;
}
- (void)refresh {
    NSString *text = MMPReport(MMPInfo());
    CGPoint offset = self.report.contentOffset;
    self.report.text = text;
    [self.report setContentOffset:offset animated:NO];
}
- (void)copySnapshot {
    [self refresh];
    UIPasteboard.generalPasteboard.string = self.report.text;
    self.navigationItem.rightBarButtonItem.title = @"Copied";
    __weak MMPPreviewController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        weakSelf.navigationItem.rightBarButtonItem.title = @"Copy";
    });
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

static NSMutableArray<NSString *> *MMPStages;
static void MMPStage(NSString *stage) {
    @autoreleasepool {
        if (!MMPStages) MMPStages = [NSMutableArray new];
        if ([MMPStages containsObject:stage]) return;
        [MMPStages addObject:stage];
        NSLog(@"[MMPDebug 0.1.2] %@", stage);
        NSURL *docs = [[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
        if (!docs) return;
        NSURL *path = [docs URLByAppendingPathComponent:@"MMPDebug-launch.txt"];
        NSString *report = [NSString stringWithFormat:@"MMPDebug 0.1.2\n%@\n%@\n", NSDate.date, [MMPStages componentsJoinedByString:@"\n"]];
        [report writeToURL:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
}
static UIWindow *MMPWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            (scene.activationState != UISceneActivationStateForegroundActive && scene.activationState != UISceneActivationStateForegroundInactive)) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.rootViewController || window.hidden || window.alpha <= 0 || window.windowLevel != UIWindowLevelNormal) continue;
            if (window.isKeyWindow) return window;
            if (!fallback) fallback = window;
        }
    }
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (!window.rootViewController || window.hidden || window.alpha <= 0 || window.windowLevel != UIWindowLevelNormal) continue;
        if (window.isKeyWindow) return window;
        if (!fallback) fallback = window;
    }
    return fallback;
}
static UIViewController *MMPTop(UIWindow *window) {
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}
static BOOL MMPTarget(void) {
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier.lowercaseString ?: @"";
    return [bundle containsString:@"youtubemusic"] || NSClassFromString(@"YTMAvatarAccountView") != Nil || NSClassFromString(@"YTPlayerViewController") != Nil;
}

@interface MMPDebugLauncher : NSObject
@property(nonatomic,strong) UIButton *button;
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) NSArray<NSLayoutConstraint *> *constraints;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic,assign) BOOL announced;
- (void)attach;
- (void)announce;
- (void)open;
@end
@implementation MMPDebugLauncher
- (void)attach {
    // This probe must be installed in a dedicated guest tweak folder.
    MMPStage(MMPTarget() ? @"YouTube Music identity detected" : @"Guest identity not recognized; continuing diagnostic probe");
    UIWindow *window = MMPWindow();
    if (!window) { MMPStage(@"Waiting for usable window"); return; }
    MMPStage(@"Usable window found");
    if (self.window == window && self.button.superview == window) {
        if (window.subviews.lastObject != self.button) [window bringSubviewToFront:self.button];
        [self announce];
        return;
    }
    if (!self.button) {
        self.button = [UIButton buttonWithType:UIButtonTypeSystem];
        [self.button setTitle:@"RPC Debug" forState:UIControlStateNormal];
        [self.button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        self.button.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        self.button.backgroundColor = [UIColor colorWithRed:0.18 green:0.25 blue:0.46 alpha:0.92];
        self.button.layer.cornerRadius = 16;
        self.button.accessibilityLabel = @"Music Presence Debug";
        self.button.translatesAutoresizingMaskIntoConstraints = NO;
        [self.button addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    }
    [NSLayoutConstraint deactivateConstraints:self.constraints ?: @[]];
    [self.button removeFromSuperview];
    self.window = window;
    [window addSubview:self.button];
    UILayoutGuide *safe = window.safeAreaLayoutGuide;
    self.constraints = @[
        [self.button.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-8],
        [self.button.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor constant:-80],
        [self.button.widthAnchor constraintEqualToConstant:86],
        [self.button.heightAnchor constraintEqualToConstant:34]
    ];
    [NSLayoutConstraint activateConstraints:self.constraints];
    [window bringSubviewToFront:self.button];
    MMPStage(@"Debug button attached");
    [self announce];
}
- (void)announce {
    if (self.announced || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIViewController *top = MMPTop(self.window);
    if (!top || !top.viewIfLoaded.window || top.isBeingPresented || top.isBeingDismissed ||
        [top isKindOfClass:UIAlertController.class]) return;
    self.announced = YES;
    MMPStage(@"Startup alert requested");
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Music Presence loaded"
        message:@"Debug dylib 0.1.2 is running. Open the local diagnostics now or tap RPC Debug later."
        preferredStyle:UIAlertControllerStyleAlert];
    __weak MMPDebugLauncher *weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Open diagnostics" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakSelf open]; });
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Dismiss" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:alert animated:YES completion:^{ MMPStage(@"Startup alert presented"); }];
}
- (void)open {
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed)
        top = top.presentedViewController;
    if (!top || [top isKindOfClass:UIAlertController.class] ||
        ([top isKindOfClass:UINavigationController.class] &&
         [((UINavigationController *)top).topViewController isKindOfClass:MMPPreviewController.class])) return;
    MMPPreviewController *preview = [MMPPreviewController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:preview];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [top presentViewController:nav animated:YES completion:nil];
}
@end

static MMPDebugLauncher *launcher;
__attribute__((constructor)) static void MMPStart(void) {
    MMPStage(@"Dylib constructor ran");
    dispatch_async(dispatch_get_main_queue(), ^{
        MMPStage(@"Main queue started");
        launcher = [MMPDebugLauncher new];
        [launcher attach];
        launcher.timer = [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *timer) {
            [launcher attach];
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { [launcher attach]; }];
    });
}
