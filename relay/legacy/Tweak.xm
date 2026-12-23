#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <Security/Security.h>
#import <math.h>

static NSString * const EndpointKey = @"MMPRelayEndpoint";
static NSString * const EnabledKey = @"MMPRelayEnabled";
static NSString * const Service = @"uk.sac.maxmusicpresence";
static BOOL inFlight = NO;
static BOOL activeSent = NO;
static NSTimer *heartbeat;

static NSMutableDictionary *KeyQuery(void) {
    return [@{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: Service,
              (__bridge id)kSecAttrAccount: @"relay-write-key"} mutableCopy];
}
static NSString *ReadKey(void) {
    NSMutableDictionary *q = KeyQuery();
    q[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef raw = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &raw) != errSecSuccess) return nil;
    return [[NSString alloc] initWithData:CFBridgingRelease(raw) encoding:NSUTF8StringEncoding];
}
static BOOL SaveKey(NSString *key) {
    NSMutableDictionary *q = KeyQuery();
    NSData *data = [key dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *change = @{(__bridge id)kSecValueData: data};
    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)q, (__bridge CFDictionaryRef)change);
    if (status == errSecItemNotFound) {
        [q addEntriesFromDictionary:change];
        q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
        status = SecItemAdd((__bridge CFDictionaryRef)q, NULL);
    }
    return status == errSecSuccess;
}
static NSURL *ValidatedEndpoint(NSString *input) {
    NSURLComponents *c = [NSURLComponents componentsWithString:input ?: @""];
    if (![c.scheme.lowercaseString isEqualToString:@"https"] || !c.host.length || c.user || c.password ||
        c.query || c.fragment || (c.path.length && ![c.path isEqualToString:@"/"])) return nil;
    c.path = @"/v1/playback";
    return c.URL;
}

@interface MMPNoRedirect : NSObject <NSURLSessionTaskDelegate>
@end
@implementation MMPNoRedirect
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
}
@end

static NSURLSession *RelaySession(void) {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 8;
        config.timeoutIntervalForResource = 12;
        config.HTTPCookieStorage = nil;
        config.URLCredentialStorage = nil;
        session = [NSURLSession sessionWithConfiguration:config delegate:[MMPNoRedirect new] delegateQueue:nil];
    });
    return session;
}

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

static NSDictionary *Snapshot(void) {
    NSDictionary *info = MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    NSString *title = TextField(info[MPMediaItemPropertyTitle]);
    NSNumber *rate = Timing(info[MPNowPlayingInfoPropertyPlaybackRate], 4);
    // Fail closed rather than guess playing when rate is absent.
    if (!title.length || !rate || rate.doubleValue <= 0) return @{@"state": @"stopped"};
    NSMutableDictionary *body = [@{@"state": @"playing", @"title": title,
        @"artist": TextField(info[MPMediaItemPropertyArtist]),
        @"album": TextField(info[MPMediaItemPropertyAlbumTitle]), @"rate": rate} mutableCopy];
    NSNumber *position = Timing(info[MPNowPlayingInfoPropertyElapsedPlaybackTime], 86400);
    NSNumber *duration = Timing(info[MPMediaItemPropertyPlaybackDuration], 86400);
    if (duration.doubleValue > 0) body[@"duration"] = duration;
    if (position && (!body[@"duration"] || position.doubleValue <= duration.doubleValue)) body[@"position"] = position;
    return body;
}

// Call exclusively on the main queue; no overlapping requests or automatic redirects.
static void Send(NSDictionary *body, NSURL *url, NSString *key) {
    if (inFlight || !url || !key.length) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
    if (!data) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:[@"Bearer " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
    req.HTTPBody = data;
    inFlight = YES;
    // A failed or lost response may still have stored metadata; arrange a later clear.
    if ([body[@"state"] isEqual:@"playing"]) activeSent = YES;
    [[RelaySession() dataTaskWithRequest:req completionHandler:^(NSData *responseData, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            inFlight = NO;
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            if (!error && status >= 200 && status < 300 && [body[@"state"] isEqual:@"stopped"]) activeSent = NO;
        });
    }] resume];
}

static void Tick(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![prefs boolForKey:EnabledKey]) return;
    NSURL *url = ValidatedEndpoint([prefs stringForKey:EndpointKey]);
    NSString *key = ReadKey();
    if (!url || !key.length) return;
    NSDictionary *body = Snapshot();
    if ([body[@"state"] isEqual:@"stopped"] && !activeSent) return;
    Send(body, url, key);
}

@interface YTMAccountButton : UIButton
- (instancetype)initWithTitle:(id)title identifier:(id)identifier icon:(id)icon actionBlock:(void (^)(BOOL))action;
@end
@interface YTMAvatarAccountView : UIView
@end
@interface UIView (MMPAncestor)
- (UIViewController *)_viewControllerForAncestor;
@end

static void ShowMessage(UIViewController *vc, NSString *message) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Music presence" message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}

static void Configure(UIViewController *vc) {
    if (!vc) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Music presence"
        message:@"Experimental: sends your listening metadata to your HTTPS relay. Discord publishing is not yet implemented."
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"https://presence.example.com";
        field.text = [prefs stringForKey:EndpointKey];
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.keyboardType = UIKeyboardTypeURL;
    }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Relay write key";
        field.secureTextEntry = YES;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Disable and forget" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        Send(@{@"state": @"stopped"}, ValidatedEndpoint([prefs stringForKey:EndpointKey]), ReadKey());
        [prefs setBool:NO forKey:EnabledKey];
        [prefs removeObjectForKey:EndpointKey];
        SecItemDelete((__bridge CFDictionaryRef)KeyQuery());
        activeSent = NO; // If immediate clear was busy, server TTL handles it.
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Save and enable" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *server = a.textFields[0].text;
        NSString *key = a.textFields[1].text;
        if (!ValidatedEndpoint(server) || key.length < 32 || ![key canBeConvertedToEncoding:NSASCIIStringEncoding] ||
            [key rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound ||
            !SaveKey(key)) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                ShowMessage(vc, @"Use an HTTPS origin and a valid relay write key. Keychain access must succeed.");
            });
            return;
        }
        [prefs setObject:server forKey:EndpointKey];
        [prefs setBool:YES forKey:EnabledKey];
        Tick();
    }]];
    [vc presentViewController:a animated:YES completion:nil];
}

// Observed in MaxMusic Source/Settings.x. Append rather than replace other tweaks' buttons.
%group AccountMenu
%hook YTMAvatarAccountView
- (void)setAccountMenuUpperButtons:(id)upper lowerButtons:(id)lower {
    if (![lower isKindOfClass:NSArray.class]) { %orig; return; }
    __weak UIView *view = self;
    YTMAccountButton *button = [[%c(YTMAccountButton) alloc] initWithTitle:@"Music presence"
        identifier:@"maxmusic.presence" icon:[UIImage systemImageNamed:@"music.note"]
        actionBlock:^(BOOL finished) {
            UIView *strongView = view;
            if ([strongView respondsToSelector:@selector(_viewControllerForAncestor)]) Configure([strongView _viewControllerForAncestor]);
        }];
    if (!button) { %orig; return; }
    %orig(upper, [lower arrayByAddingObject:button]);
}
%end
%end

%ctor {
    if (NSClassFromString(@"YTMAvatarAccountView") && NSClassFromString(@"YTMAccountButton") &&
        [NSClassFromString(@"YTMAvatarAccountView") instancesRespondToSelector:@selector(setAccountMenuUpperButtons:lowerButtons:)] &&
        [NSClassFromString(@"YTMAccountButton") instancesRespondToSelector:@selector(initWithTitle:identifier:icon:actionBlock:)]) {
        %init(AccountMenu);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        heartbeat = [NSTimer timerWithTimeInterval:15 repeats:YES block:^(NSTimer *timer) { Tick(); }];
        [[NSRunLoop mainRunLoop] addTimer:heartbeat forMode:NSRunLoopCommonModes];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { Tick(); }];
    });
}
