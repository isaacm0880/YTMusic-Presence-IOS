#import "DirectSDK.h"
#import "DirectID.h"
#import <UIKit/UIKit.h>
#import <stdint.h>

#ifndef MMP_WITH_SOCIAL_SDK
#define MMP_WITH_SOCIAL_SDK 0
#endif
#if MMP_WITH_SOCIAL_SDK
#define DISCORDPP_IMPLEMENTATION
#include <discord_partner_sdk/discordpp.h>
#include <memory>
#endif

static NSString * const IDKey = @"MMP3DiscordApplicationID";
static NSString *status = @"Not initialized";
static NSString *operation = @"None";
static NSUInteger foregroundPumps, backgroundPumps;
static NSDate *lastBackgroundPump;
static BOOL blocksRelay;
static NSString *AppID(void) { return [NSUserDefaults.standardUserDefaults stringForKey:IDKey] ?: @""; }
BOOL MMPDirectValidID(NSString *value) {
    return [value isKindOfClass:NSString.class] && value.length > 0 &&
        [value canBeConvertedToEncoding:NSASCIIStringEncoding] &&
        [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound &&
        MMPParseAppID(value.UTF8String, NULL);
}
static BOOL SchemeDeclared(NSString *scheme) {
    id types = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleURLTypes"];
    if (![types isKindOfClass:NSArray.class]) return NO;
    for (id item in types) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        id schemes=item[@"CFBundleURLSchemes"];
        if (![schemes isKindOfClass:NSArray.class]) continue;
        for (id s in schemes)
            if ([s isKindOfClass:NSString.class] && [s caseInsensitiveCompare:scheme]==NSOrderedSame) return YES;
    }
    return NO;
}
NSString *MMPDirectReport(void) {
    NSString *idValue=AppID();
    BOOL valid=MMPDirectValidID(idValue);
    NSString *scheme=valid ? [@"discord-" stringByAppendingString:idValue] : @"";
    return [NSString stringWithFormat:
        @"\n--- Direct Discord (experimental) ---\nSDK build: %@\nApplication ID: %@\n"
        "OAuth callback scheme: %@\nGuest plist declares callback: %@\n"
        "Discord query scheme declared: %@\n"
        "SDK status: %@\nLast SDK operation: %@\n"
        "SDK foreground pumps: %lu\nSDK background pumps: %lu\nLast background pump: %@\n"
        "Plist declaration does not prove iOS/LiveContainer routes callbacks. No auth codes or tokens logged.\n",
        MMP_WITH_SOCIAL_SDK ? @"Official framework linked" : @"Not included (preflight only)",
        valid ? idValue : @"Not configured", valid ? scheme : @"Not configured",
        valid ? (SchemeDeclared(scheme) ? @"Yes" : @"No") : @"Unknown",
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"LSApplicationQueriesSchemes"] isKindOfClass:NSArray.class] &&
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"LSApplicationQueriesSchemes"] containsObject:@"discord"] ? @"Yes" : @"No",
        status, operation, (unsigned long)foregroundPumps, (unsigned long)backgroundPumps, lastBackgroundPump ?: @"none"];
}
BOOL MMPDirectBlocksRelay(void) { return blocksRelay; }

#if MMP_WITH_SOCIAL_SDK
// Main queue only. Session-only tokens are handled by the official SDK; no token persistence.
static std::unique_ptr<discordpp::Client> client;
static NSTimer *pump;
static uint64_t initializedID;
static bool ready, authStarted, publishing, clearAfterPublish;
static unsigned generation;
static void StartPump(void) {
    if (pump) return;
    pump=[NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) {
        (void)t;
        if (UIApplication.sharedApplication.applicationState==UIApplicationStateBackground) {
            backgroundPumps++; lastBackgroundPump=NSDate.date;
        } else foregroundPumps++;
        discordpp::RunCallbacks();
    }];
    [NSRunLoop.mainRunLoop addTimer:pump forMode:NSRunLoopCommonModes];
}
void MMPDirectInitialize(void) {
    uint64_t appID=0;
    if (!MMPDirectValidID(AppID()) || !MMPParseAppID(AppID().UTF8String,&appID)) {
        operation=@"Configure a valid application ID first"; return;
    }
    if (client) { operation=initializedID==appID ? @"SDK already initialized" : @"Relaunch to change SDK application"; return; }
    client=std::make_unique<discordpp::Client>();
    initializedID=appID;
    client->SetApplicationId(appID);
    client->SetStatusChangedCallback([](discordpp::Client::Status s, discordpp::Client::Error e, int32_t detail) {
        ready=blocksRelay && s==discordpp::Client::Status::Ready;
        status=[NSString stringWithFormat:@"Status %d, error %d, detail %d",(int)s,(int)e,(int)detail];
        if (ready) status=@"Ready (authenticated)";
    });
    StartPump();
    status=@"Initialized (not authenticated)";
    operation=@"Local SDK initialization completed";
}
void MMPDirectAuthorize(void) {
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"MMP2RelayEnabled"]) { operation=@"Disable VPS relay first"; return; }
    if (!client) { operation=@"Initialize SDK first"; return; }
    if (authStarted) { operation=@"One authorization attempt per launch; relaunch to retry"; return; }
    uint64_t appID=0;
    if (!MMPDirectValidID(AppID()) || !MMPParseAppID(AppID().UTF8String,&appID) || appID!=initializedID) { operation=@"Application ID changed; relaunch"; return; }
    authStarted=true; blocksRelay=YES;
    const unsigned attempt=++generation;
    auto verifier=client->CreateAuthorizationCodeVerifier();
    discordpp::AuthorizationArgs args{};
    args.SetClientId(appID);
    args.SetScopes(discordpp::Client::GetDefaultPresenceScopes());
    args.SetCodeChallenge(verifier.Challenge());
    operation=@"Waiting for Discord authorization callback";
    client->Authorize(args,[verifier,appID,attempt](auto result, auto code, auto redirectUri) {
        if (attempt!=generation) return;
        if (!result.Successful()) { operation=@"Authorization failed or cancelled"; blocksRelay=NO; return; }
        operation=@"Authorization callback received; exchanging code";
        client->GetToken(appID,code,verifier.Verifier(),redirectUri,
            [attempt](discordpp::ClientResult result, std::string accessToken, std::string refreshToken,
                    discordpp::AuthorizationTokenType tokenType, int32_t expiresIn, std::string scope) {
                (void)refreshToken; (void)expiresIn; (void)scope;
                if (attempt!=generation) return;
                if (!result.Successful()) { operation=@"OAuth exchange failed"; blocksRelay=NO; return; }
                operation=@"OAuth exchange succeeded; applying token";
                client->UpdateToken(tokenType,accessToken,[attempt](discordpp::ClientResult result) {
                    if (attempt!=generation) return;
                    if (!result.Successful()) { operation=@"SDK token update failed"; blocksRelay=NO; return; }
                    operation=@"Connecting to Discord";
                    client->Connect();
                });
            });
    });
}
void MMPDirectPublishTest(void) {
    if (!ready || !blocksRelay || !client || publishing) { operation=@"Not ready or update pending"; return; }
    discordpp::Activity activity;
    activity.SetType(discordpp::ActivityTypes::Listening);
    activity.SetDetails("Music Presence test");
    activity.SetState("iOS SDK compatibility");
    publishing=true;
    const unsigned attempt=generation;
    operation=@"Publishing fixed test activity";
    client->UpdateRichPresence(activity,[attempt](discordpp::ClientResult result) {
        if (attempt!=generation) return;
        publishing=false;
        operation=result.Successful() ? @"Test update acknowledged; verify profile" : @"Test update rejected";
        if (clearAfterPublish) { clearAfterPublish=false; MMPDirectClear(); }
    });
}
void MMPDirectClear(void) {
    if (!client || !ready) { operation=@"Not connected"; return; }
    if (publishing) { clearAfterPublish=true; operation=@"Clear queued after pending update"; return; }
    client->ClearRichPresence(); operation=@"Clear requested (verify profile)";
}
void MMPDirectDisconnect(void) {
    if (!client) return;
    if (publishing) { operation=@"Wait for pending update before disconnect"; return; }
    if (ready) client->ClearRichPresence();
    ++generation; ready=false; blocksRelay=NO;
    client->Disconnect();
    operation=@"Disconnect requested; relaunch to authorize again";
}
#else
void MMPDirectInitialize(void) { status=@"Official iOS SDK not included"; operation=@"Preflight only; SDK-enabled build required"; }
void MMPDirectAuthorize(void) { MMPDirectInitialize(); }
void MMPDirectPublishTest(void) { MMPDirectInitialize(); }
void MMPDirectClear(void) { MMPDirectInitialize(); }
void MMPDirectDisconnect(void) { MMPDirectInitialize(); }
#endif
