#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <math.h>
#import <mach/mach_time.h>
#import <objc/runtime.h>
#import "PlaybackClock.h"
#import "DirectSDK.h"

static NSString * const HidePausedKey = @"MMP2HidePaused";
static NSUInteger foregroundSamples, backgroundSamples;
static NSDate *lastBackgroundSample;
static NSString *TextField(id value) {
    if (![value isKindOfClass:NSString.class]) return @"";
    NSString *s = value;
    if (s.length > 256) {
        NSRange r = [s rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 250)];
        if (NSMaxRange(r) > 256) return @"";
        return [s substringWithRange:r];
    }
    return s;
}

static NSNumber *Timing(id value, double max) {
    if (![value isKindOfClass:NSNumber.class]) return nil;
    double n = [value doubleValue];
    return isfinite(n) && n >= 0 && n <= max ? @(n) : nil;
}

// Single shared clock for preview and Discord; all access is on the main queue.
static MMPClock playbackClock;
static NSString *clockTrack;
static double ClockNow(void) {
    static mach_timebase_info_data_t base;
    if (!base.denom) mach_timebase_info(&base);
    return (double)mach_continuous_time() * ((double)base.numer / base.denom) / 1e9;
}
static NSNumber *ClockPosition(NSDictionary *info) {
    NSString *title=TextField(info[MPMediaItemPropertyTitle]);
    NSString *identifier=TextField(info[MPNowPlayingInfoPropertyExternalContentIdentifier]);
    NSString *track=identifier.length ? identifier : [NSString stringWithFormat:@"%@|%@",title,TextField(info[MPMediaItemPropertyArtist])];
    NSNumber *raw=Timing(info[MPNowPlayingInfoPropertyElapsedPlaybackTime],86400);
    NSNumber *rate=Timing(info[MPNowPlayingInfoPropertyPlaybackRate],4);
    NSNumber *duration=Timing(info[MPMediaItemPropertyPlaybackDuration],86400);
    if (!title.length || !raw || !rate) { MMPClockReset(&playbackClock); clockTrack=nil; return nil; }
    BOOL changed=![clockTrack isEqualToString:track];
    clockTrack=[track copy];
    double p=MMPClockUpdate(&playbackClock,changed,raw.doubleValue,rate.doubleValue,ClockNow(),duration.doubleValue);
    return isfinite(p)?@(p):nil;
}

static NSDictionary *Snapshot(void) {
    NSDictionary *info = MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    NSString *title = TextField(info[MPMediaItemPropertyTitle]);
    NSNumber *rate = Timing(info[MPNowPlayingInfoPropertyPlaybackRate], 4);
    // Fail closed rather than guess playing when rate is absent.
    if (!title.length || !rate || (rate.doubleValue <= 0 && [NSUserDefaults.standardUserDefaults boolForKey:HidePausedKey])) return @{@"state": @"stopped"};
    NSMutableDictionary *body = [@{@"state": rate.doubleValue > 0 ? @"playing" : @"paused", @"title": title,
        @"artist": TextField(info[MPMediaItemPropertyArtist]),
        @"album": TextField(info[MPMediaItemPropertyAlbumTitle]), @"rate": rate} mutableCopy];
    NSNumber *position = ClockPosition(info);
    NSNumber *duration = Timing(info[MPMediaItemPropertyPlaybackDuration], 86400);
    if (duration.doubleValue > 0) body[@"duration"] = duration;
    if (position && (!body[@"duration"] || position.doubleValue <= duration.doubleValue)) body[@"position"] = position;
    return body;
}

// Call exclusively on the main queue; no overlapping requests or automatic redirects.
static UIWindow *MMPWindow(void);

// Read the same videoDetails thumbnail chain used by YTMusicUltimate.
// Match the active video ID before considering an image. Private selectors
// vary by guest version, so missing properties simply leave video fallback.
static id MMPObjectProperty(id owner, NSString *key) {
    if (![owner respondsToSelector:NSSelectorFromString(key)]) return nil;
    return [owner valueForKey:key];
}
static NSString *MMPCoverCandidate(NSString *track, BOOL small) {
    static __weak UIViewController *player;
    static NSString *lastTrack, *candidate;
    static BOOL lastSmall;
    static double nextCheck;
    double now=NSProcessInfo.processInfo.systemUptime;
    if ([track isEqual:lastTrack] && small==lastSmall && (candidate || now<nextCheck)) return candidate;
    nextCheck=now+4; lastTrack=[track copy]; lastSmall=small; candidate=nil;
    @try {
        if (![track isEqual:MMPObjectProperty(player,@"contentVideoID")]) {
            player=nil;
            UIViewController *root=MMPWindow().rootViewController;
            if (!root) return nil;
            NSMutableArray *queue=[NSMutableArray arrayWithObject:root];
            for (NSUInteger i=0;i<queue.count && i<128;i++) {
                UIViewController *vc=queue[i];
                id current=vc;
                if ([vc isKindOfClass:NSClassFromString(@"YTMWatchViewController")])
                    current=MMPObjectProperty(vc,@"playerViewController");
                if ([current isKindOfClass:NSClassFromString(@"YTPlayerViewController")] &&
                    [track isEqual:MMPObjectProperty(current,@"contentVideoID")]) { player=current; break; }
                [queue addObjectsFromArray:vc.childViewControllers];
                if (vc.presentedViewController) [queue addObject:vc.presentedViewController];
            }
        }
        id items=player;
        for (NSString *key in @[@"playerResponse",@"playerData",@"videoDetails",@"thumbnail",@"thumbnailsArray"])
            items=MMPObjectProperty(items,key);
        if (![items isKindOfClass:NSArray.class]) return nil;
        for (id item in [items reverseObjectEnumerator]) {
            NSString *raw=MMPObjectProperty(item,@"URL");
            if (![raw isKindOfClass:NSString.class] || raw.length>1024) continue;
            // Accept only public, query-free Google artwork URLs with a size suffix.
            NSRange size=[raw rangeOfString:@"^https://lh3[.]googleusercontent[.]com/[A-Za-z0-9_./-]+=w[0-9]+-h[0-9]+(-[A-Za-z0-9_-]+)?$" options:NSRegularExpressionSearch];
            if (size.location==NSNotFound || NSMaxRange(size)!=raw.length) continue;
            NSRange dimensions=[raw rangeOfString:@"=w[0-9]+-h[0-9]+" options:NSRegularExpressionSearch];
            candidate=[raw stringByReplacingCharactersInRange:dimensions withString:small?@"=w320-h320":@"=w640-h640"];
            return candidate;
        }
    } @catch (NSException *exception) { (void)exception; }
    return nil;
}

static void Tick(void) {
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) {
        backgroundSamples++;
        lastBackgroundSample = NSDate.date;
    } else foregroundSamples++;
    // Track anchors even with networking disabled and the preview closed.
    ClockPosition(MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo ?: @{});
    MMPDirectAutoStart();
    if (MMPDirectLiveEnabled()) {
        NSMutableDictionary *direct=[Snapshot() mutableCopy];
        NSString *track=TextField(MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo[MPNowPlayingInfoPropertyExternalContentIdentifier]);
        if (track.length) direct[@"track"]=track; // Candidate YouTube video ID for artwork; validated by the direct adapter.
        if (track.length==11 && [NSUserDefaults.standardUserDefaults boolForKey:@"MMP5Artwork"] && ![direct[@"state"] isEqual:@"stopped"]) {
            NSString *cover=MMPCoverCandidate(track,[NSUserDefaults.standardUserDefaults boolForKey:@"MMP5Saver"]);
            if (cover) direct[@"cover"]=cover;
        }
        MMPDirectTick(direct);
    } else MMPDirectTick(nil);
}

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
    NSString *base = [NSString stringWithFormat:
        @"YTMusic Discord Presence 0.5.3\n"
         "Mode: %@\n"
         "Sample: %@\n"
         "iOS: %@\n"
         "App bundle: %@\n"
         "App version: %@\n\n"
         "State: %@\n"
         "Title: %@\n"
         "Artist: %@\n"
         "Album: %@\n"
         "Position (estimated seconds): %@\n"
         "Position (raw seconds): %@\n"
         "Duration (seconds): %@\n"
         "Playback rate: %@\n"
         "Artwork: %@\n"
         "External content ID: %@\n"
         "Metadata keys: %@\nBackground timer samples: %lu\nForeground timer samples: %lu\nLast background sample: %@\n\n"
         "Estimated position follows the raw Now Playing anchor and playback rate; buffering and missed events may cause drift. External content ID is a candidate video ID; a thumbnail check does not prove track identity.",
        MMPDirectLiveEnabled() ? @"Direct Discord live music" : @"Local preview (no track sharing)", NSDate.date, UIDevice.currentDevice.systemVersion, NSBundle.mainBundle.bundleIdentifier ?: @"Unknown",
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"Unknown",
        state, MMPString(info[MPMediaItemPropertyTitle]), MMPString(info[MPMediaItemPropertyArtist]),
        MMPString(info[MPMediaItemPropertyAlbumTitle]), MMPNumber(ClockPosition(info)), MMPNumber(info[MPNowPlayingInfoPropertyElapsedPlaybackTime]),
        MMPNumber(info[MPMediaItemPropertyPlaybackDuration]), MMPNumber(rate), art,
        MMPString(info[MPNowPlayingInfoPropertyExternalContentIdentifier]), [keys componentsJoinedByString:@", "], (unsigned long)backgroundSamples, (unsigned long)foregroundSamples, lastBackgroundSample ?: @"none"];
    return [base stringByAppendingString:MMPDirectReport()];
}

static NSString *MMTime(NSNumber *v) {
    if (!v) return @"--:--";
    NSInteger seconds = (NSInteger)v.doubleValue;
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds/60), (long)(seconds%60)];
}
@interface MMPPreviewController : UIViewController
@property(nonatomic,strong) UISwitch *sharing, *artworkToggle, *listen, *saver;
@property(nonatomic,strong) UIStackView *advanced;
@property(nonatomic,strong) UITextView *report;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UILabel *artistLabel;
@property(nonatomic,strong) UILabel *progressLabel;
@property(nonatomic,strong) UILabel *statusLabel, *artworkInfo;
@property(nonatomic,strong) UIImageView *art;
@property(nonatomic,strong) UIProgressView *progress;
@property(nonatomic,strong) UISwitch *pauseSwitch;
@property(nonatomic,copy) NSString *artIdentifier;
@end
@implementation MMPPreviewController
- (UILabel *)label:(NSString *)text size:(CGFloat)size bold:(BOOL)bold {
    UILabel *l = [UILabel new]; l.text = text; l.numberOfLines = 2;
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textColor = bold ? UIColor.labelColor : UIColor.secondaryLabelColor;
    return l;
}
- (UIStackView *)switchRow:(NSString *)title toggle:(UISwitch *)toggle {
    UILabel *label = [self label:title size:15 bold:YES];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[label, toggle]];
    row.axis = UILayoutConstraintAxisHorizontal; row.alignment = UIStackViewAlignmentCenter; row.distribution = UIStackViewDistributionEqualSpacing;
    return row;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Music Presence";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    self.art = [UIImageView new]; self.art.contentMode = UIViewContentModeScaleAspectFill; self.art.clipsToBounds = YES;
    self.art.layer.cornerRadius = 10; self.art.backgroundColor = UIColor.secondarySystemBackgroundColor;
    [self.art.widthAnchor constraintEqualToConstant:84].active = YES; [self.art.heightAnchor constraintEqualToConstant:84].active = YES;
    self.titleLabel = [self label:@"No song" size:20 bold:YES]; self.artistLabel = [self label:@"" size:14 bold:NO];
    UIStackView *titles = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleLabel,self.artistLabel]];
    titles.axis = UILayoutConstraintAxisVertical; titles.spacing = 4;
    UIStackView *track = [[UIStackView alloc] initWithArrangedSubviews:@[self.art,titles]];
    track.axis = UILayoutConstraintAxisHorizontal; track.alignment = UIStackViewAlignmentCenter; track.spacing = 12;
    self.progress = [UIProgressView new]; self.progress.progressTintColor = UIColor.systemGreenColor;
    self.progressLabel = [self label:@"" size:13 bold:NO];
    self.artworkInfo=[self label:@"" size:13 bold:NO]; self.artworkInfo.numberOfLines=0;
    self.statusLabel = [self label:@"Local preview" size:13 bold:NO];
    self.pauseSwitch = [UISwitch new]; [self.pauseSwitch addTarget:self action:@selector(pauseChanged) forControlEvents:UIControlEventValueChanged];
    self.sharing=[UISwitch new];
    [self.sharing addTarget:self action:@selector(changeSharing) forControlEvents:UIControlEventValueChanged];
    self.artworkToggle=[UISwitch new]; self.listen=[UISwitch new]; self.saver=[UISwitch new];
    for (UISwitch *toggle in @[self.artworkToggle,self.listen,self.saver])
        [toggle addTarget:self action:@selector(changeOptions) forControlEvents:UIControlEventValueChanged];
    UIButton *more=[UIButton buttonWithType:UIButtonTypeSystem];
    [more setTitle:@"Advanced settings and diagnostics" forState:UIControlStateNormal];
    [more addTarget:self action:@selector(toggleAdvanced:) forControlEvents:UIControlEventTouchUpInside];
    UIButton *account=[UIButton buttonWithType:UIButtonTypeSystem];
    [account setTitle:@"Discord account and application" forState:UIControlStateNormal];
    [account addTarget:self action:@selector(directMenu) forControlEvents:UIControlEventTouchUpInside];
    UIButton *copy=[UIButton buttonWithType:UIButtonTypeSystem];
    [copy setTitle:@"Copy diagnostics" forState:UIControlStateNormal];
    [copy addTarget:self action:@selector(copySnapshot) forControlEvents:UIControlEventTouchUpInside];
    self.report=[UITextView new]; self.report.editable=NO;
    self.report.font=[UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.report.backgroundColor=UIColor.secondarySystemBackgroundColor; self.report.layer.cornerRadius=10;
    [self.report.heightAnchor constraintEqualToConstant:300].active=YES;
    self.advanced=[[UIStackView alloc] initWithArrangedSubviews:@[account,
        copy,self.report]];
    self.advanced.axis=UILayoutConstraintAxisVertical; self.advanced.spacing=12; self.advanced.hidden=YES;
    UILabel *privacy=[self label:@"Shares song, artist, album and timing. Login is saved in Keychain and sharing resumes on launch." size:13 bold:NO];
    privacy.numberOfLines=0;
    UIStackView *header=[[UIStackView alloc] initWithArrangedSubviews:@[track,self.progress,self.progressLabel,
        [self switchRow:@"Share on Discord" toggle:self.sharing],self.statusLabel,privacy,
        [self switchRow:@"Hide when paused" toggle:self.pauseSwitch],
        [self switchRow:@"Show artwork" toggle:self.artworkToggle],
        [self switchRow:@"Use lower-resolution artwork" toggle:self.saver],self.artworkInfo,
        [self switchRow:@"Listen on YouTube Music button" toggle:self.listen],
        more,self.advanced]];
    header.axis=UILayoutConstraintAxisVertical; header.spacing=14; header.translatesAutoresizingMaskIntoConstraints=NO;
    [header setCustomSpacing:4 afterView:self.progress];
    [header setCustomSpacing:24 afterView:self.progressLabel];
    UIScrollView *scroll = [UIScrollView new]; scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll]; [scroll addSubview:header];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor], [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor], [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [header.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:12],
        [header.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],
        [header.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-16],
        [header.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32],
        [header.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-16]
    ]];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated]; [self refresh];
    __weak MMPPreviewController *weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) { [weakSelf refresh]; }];
}
- (void)viewDidDisappear:(BOOL)animated { [super viewDidDisappear:animated]; [self.timer invalidate]; self.timer = nil; }
- (void)refresh {
    NSDictionary *info = MMPInfo(); NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    self.titleLabel.text = MMPString(info[MPMediaItemPropertyTitle]);
    NSString *artist = TextField(info[MPMediaItemPropertyArtist]), *album = TextField(info[MPMediaItemPropertyAlbumTitle]);
    self.artistLabel.text = album.length ? [NSString stringWithFormat:@"%@ · %@", artist, album] : artist;
    NSNumber *position = ClockPosition(info), *duration = Timing(info[MPMediaItemPropertyPlaybackDuration],86400);
    self.progress.progress = duration.doubleValue > 0 ? MIN(1, position.doubleValue/duration.doubleValue) : 0;
    self.progressLabel.text = [NSString stringWithFormat:@"%@ / %@ · estimated playback time", MMTime(position), MMTime(duration)];
    NSString *identity = [NSString stringWithFormat:@"%@|%@|%@", MMPString(info[MPNowPlayingInfoPropertyExternalContentIdentifier]), self.titleLabel.text, artist];
    MPMediaItemArtwork *artwork = info[MPMediaItemPropertyArtwork];
    if (![identity isEqual:self.artIdentifier] || (!self.art.image && [artwork isKindOfClass:MPMediaItemArtwork.class])) {
        self.artIdentifier = identity;
        self.art.image = [artwork isKindOfClass:MPMediaItemArtwork.class] ? [artwork imageWithSize:CGSizeMake(168,168)] : nil;
    }
    self.pauseSwitch.on = [prefs boolForKey:HidePausedKey];
    self.sharing.on=MMPDirectRequested();
    self.artworkToggle.on=[prefs boolForKey:@"MMP5Artwork"]; self.listen.on=[prefs boolForKey:@"MMP5Listen"];
    self.saver.on=[prefs boolForKey:@"MMP5Saver"]; self.saver.enabled=self.artworkToggle.on;
    self.statusLabel.text=MMPDirectSummary();
    self.artworkInfo.text=MMPDirectArtworkSummary();
    self.statusLabel.numberOfLines=0;
    if (self.advanced.hidden) return;
    CGPoint offset = self.report.contentOffset; self.report.text = MMPReport(info); [self.report setContentOffset:offset animated:NO];
}
- (void)toggleAdvanced:(UIButton *)button {
    self.advanced.hidden=!self.advanced.hidden;
    [button setTitle:self.advanced.hidden?@"Advanced settings and diagnostics":@"Hide advanced settings" forState:UIControlStateNormal];
    [self refresh];
}
- (void)changeOptions {
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    [prefs setBool:self.artworkToggle.on forKey:@"MMP5Artwork"];
    [prefs setBool:self.listen.on forKey:@"MMP5Listen"];
    [prefs setBool:self.saver.on forKey:@"MMP5Saver"];
    [self refresh];
}
- (void)changeSharing {
    if (!self.sharing.on) MMPDirectClear();
    else {
        MMPDirectEnableLive();
        if (!MMPDirectSessionActive()) MMPDirectAuthorize();
    }
    [self refresh];
}
- (void)pauseChanged { [NSUserDefaults.standardUserDefaults setBool:self.pauseSwitch.on forKey:HidePausedKey]; }
- (void)directMenu {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Discord account"
        message:@"Connect & enable shares song, artist, album, timing and available YouTube thumbnails. Login is saved in Keychain; sharing resumes automatically until stopped or disconnected." preferredStyle:UIAlertControllerStyleAlert];
    __weak MMPPreviewController *weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Set application ID" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a; [weakSelf directConfigure];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Connect Discord & enable" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){
        (void)a;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.4*NSEC_PER_SEC)),dispatch_get_main_queue(),^{ MMPDirectAuthorize(); [weakSelf refresh]; });
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Disconnect / forget login" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a){ (void)a; MMPDirectDisconnect(); [weakSelf refresh]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)directConfigure {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Discord application ID"
        message:@"Public numeric ID only. Never enter a client secret, password or user token. Disconnect first to change ID; relaunch if SDK was initialized." preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f){
        f.placeholder=@"Application ID"; f.keyboardType=UIKeyboardTypeNumberPad;
        f.text=[NSUserDefaults.standardUserDefaults stringForKey:@"MMP3DiscordApplicationID"];
    }];
    __weak UIAlertController *weakAlert=alert; __weak MMPPreviewController *weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){
        (void)a; NSString *v=weakAlert.textFields.firstObject.text;
        if (MMPDirectValidID(v)) {
            if (![v isEqualToString:[NSUserDefaults.standardUserDefaults stringForKey:@"MMP3DiscordApplicationID"]]) {
                if (MMPDirectSessionActive()) { [weakSelf refresh]; return; }
                MMPDirectDisconnect();
            }
            [NSUserDefaults.standardUserDefaults setObject:v forKey:@"MMP3DiscordApplicationID"];
        }
        else {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.4*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                UIAlertController *e=[UIAlertController alertControllerWithTitle:@"Invalid application ID" message:@"Enter a nonzero numeric Discord application ID." preferredStyle:UIAlertControllerStyleAlert];
                [e addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                [weakSelf presentViewController:e animated:YES completion:nil];
            });
        }
        [weakSelf refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)copySnapshot { [self refresh]; UIPasteboard.generalPasteboard.string=self.report.text; }
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

static NSMutableArray<NSString *> *MMPStages;
static void MMPStage(NSString *stage) {
    @autoreleasepool {
        if (!MMPStages) MMPStages = [NSMutableArray new];
        if ([MMPStages containsObject:stage]) return;
        [MMPStages addObject:stage];
        NSLog(@"[YTMusicPresence 0.5.3] %@", stage);
        NSURL *docs = [[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
        if (!docs) return;
        NSURL *path = [docs URLByAppendingPathComponent:@"YTMusicPresence-launch.txt"];
        NSString *report = [NSString stringWithFormat:@"YTMusicPresence 0.5.3\n%@\n%@\n", NSDate.date, [MMPStages componentsJoinedByString:@"\n"]];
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

// Account-menu selector observed in MaxMusic/YTMusicUltimate Settings.x.
// Native runtime interception avoids a new Theos/ElleKit linkage dependency.
@interface NSObject (MMPAccountEntry)
- (instancetype)initWithTitle:(id)title identifier:(id)identifier icon:(id)icon actionBlock:(void (^)(BOOL))action;
@end
@interface UIView (MMPAccountAncestor)
- (UIViewController *)_viewControllerForAncestor;
@end
static BOOL menuHookInstalled = NO;
static char menuEntryMarker;
typedef void (*MMPMenuSetter)(id,SEL,id,id);
static MMPMenuSetter originalMenuSetter;

static void MMPOpenSettings(UIViewController *top) {
    if (!top) top = MMPTop(MMPWindow());
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed)
        top = top.presentedViewController;
    if (!top || !top.viewIfLoaded.window || [top isKindOfClass:UIAlertController.class] ||
        ([top isKindOfClass:UINavigationController.class] &&
         [((UINavigationController *)top).topViewController isKindOfClass:MMPPreviewController.class])) return;
    MMPPreviewController *preview = [MMPPreviewController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:preview];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [top presentViewController:nav animated:YES completion:nil];
}

static void MMPAccountMenu(id self, SEL cmd, id upper, id lower) {
    if (![NSThread isMainThread] || ![lower isKindOfClass:NSArray.class]) {
        originalMenuSetter(self,cmd,upper,lower); return;
    }
    NSArray *buttons = lower;
    for (id item in buttons) {
        if (objc_getAssociatedObject(item,&menuEntryMarker)) {
            originalMenuSetter(self,cmd,upper,lower); return;
        }
    }
    id button = nil;
    @try {
        Class buttonClass=NSClassFromString(@"YTMAccountButton");
        __weak UIView *owner = self;
        UIImage *icon = [UIImage systemImageNamed:@"music.note.list"];
        button = [[buttonClass alloc] initWithTitle:@"Discord Presence" identifier:@"uk.sac.ytmusicpresence.menu"
            icon:icon actionBlock:^(BOOL finished) {
                UIView *view = owner;
                UIViewController *vc = [view respondsToSelector:@selector(_viewControllerForAncestor)] ? [view _viewControllerForAncestor] : nil;
                MMPOpenSettings(vc);
            }];
        if (button) objc_setAssociatedObject(button,&menuEntryMarker,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (NSException *exception) {
        MMPStage(@"Native account entry creation failed");
    }
    if (button) {
        MMPStage(@"Native account entry added");
        originalMenuSetter(self,cmd,upper,[buttons arrayByAddingObject:button]);
    } else {
        originalMenuSetter(self,cmd,upper,lower);
    }
}
static BOOL MMPInstallMenuHook(void) {
    if (menuHookInstalled) return YES;
    Class viewClass = NSClassFromString(@"YTMAvatarAccountView");
    Class buttonClass = NSClassFromString(@"YTMAccountButton");
    SEL setter = @selector(setAccountMenuUpperButtons:lowerButtons:);
    SEL initializer = @selector(initWithTitle:identifier:icon:actionBlock:);
    if (!viewClass || !buttonClass || ![buttonClass instancesRespondToSelector:initializer]) return NO;
    Method method = class_getInstanceMethod(viewClass,setter);
    if (!method || method_getNumberOfArguments(method)!=4) return NO;
    char returnType[8]={0}; method_getReturnType(method,returnType,sizeof(returnType));
    if (returnType[0]!='v') return NO;
    for (unsigned int i=2;i<4;i++) {
        char argumentType[8]={0}; method_getArgumentType(method,i,argumentType,sizeof(argumentType));
        if (argumentType[0]!='@') return NO;
    }
    originalMenuSetter = (MMPMenuSetter)method_getImplementation(method);
    if (!originalMenuSetter) return NO;
    // Add a local override for inherited methods; otherwise replace only this class's implementation.
    if (!class_addMethod(viewClass,setter,(IMP)MMPAccountMenu,method_getTypeEncoding(method)))
        method_setImplementation(method,(IMP)MMPAccountMenu);
    menuHookInstalled = YES;
    MMPStage(@"Native account menu hook installed");
    return YES;
}

@interface MMPDebugLauncher : NSObject
@property(nonatomic,strong) UIButton *button;
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) NSArray<NSLayoutConstraint *> *constraints;
@property(nonatomic,strong) NSTimer *timer;
- (void)attach;
- (void)open;
@end
@implementation MMPDebugLauncher
- (void)attach {
    if (!MMPTarget()) return;
    MMPStage(@"YouTube Music identity detected");
    if (MMPInstallMenuHook()) {
        [NSLayoutConstraint deactivateConstraints:self.constraints ?: @[]];
        [self.button removeFromSuperview];
        self.constraints = nil;
        self.window = nil;
        return;
    }
    // Do not show the overlay unless the native menu API remains unavailable.
    static NSTimeInterval firstAttempt = 0;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (!firstAttempt) firstAttempt = now;
    if (now-firstAttempt < 15) return;
    UIWindow *window = MMPWindow();
    if (!window) { MMPStage(@"Waiting for usable window"); return; }
    MMPStage(@"Usable window found");
    if (self.window == window && self.button.superview == window) {
        if (window.subviews.lastObject != self.button) [window bringSubviewToFront:self.button];
        return;
    }
    if (!self.button) {
        self.button = [UIButton buttonWithType:UIButtonTypeSystem];
        [self.button setTitle:@"Presence" forState:UIControlStateNormal];
        [self.button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        self.button.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        self.button.backgroundColor = [UIColor colorWithRed:0.18 green:0.25 blue:0.46 alpha:0.92];
        self.button.layer.cornerRadius = 16;
        self.button.accessibilityLabel = @"Music Presence";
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
    MMPStage(@"Account API unavailable; fallback button attached");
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
    NSLog(@"[YTMusicPresence 0.5.3] Dylib constructor ran");
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSUserDefaults.standardUserDefaults registerDefaults:@{HidePausedKey:@YES, @"MMP3DiscordApplicationID":@"1584941315244957759", @"MMP5Artwork":@YES, @"MMP5Saver":@YES}];
        launcher = [MMPDebugLauncher new];
        [launcher attach];
        launcher.timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
            [launcher attach];
            if (MMPTarget()) Tick();
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { [launcher attach]; if (MMPTarget()) Tick(); }];
    });
}


