#import "DirectSDK.h"
#import "DirectID.h"
#import "DirectABI.h"
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <string.h>

static NSString * const IDKey = @"MMP3DiscordApplicationID";
static NSString *status = @"Not initialized";
static NSString *sdkVersion = @"Not loaded";
static NSString *loaderStatus = @"Press Initialize to load SDK";
static NSString *swiftRuntimeStatus = @"Not checked";
static NSString *operation = @"None";
static NSString *lastResult = @"None";
static NSString *authTiming = @"Not attempted";
static NSTimeInterval authStartedAt;
static NSUInteger authStartBackgroundPumps, authAttempts;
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
        "SDK version: %@\nLoader: %@\nSwift CoreMedia runtime: %@\nOAuth callback scheme: %@\nGuest plist declares callback: %@\n"
        "Discord query scheme declared: %@\n"
        "SDK status: %@\nLast SDK operation: %@\nLast SDK result: %@\nAuthorization attempts: %lu\nAuthorization timing: %@\n"
        "SDK foreground pumps: %lu\nSDK background pumps: %lu\nLast background pump: %@\n"
        "Plist declaration does not prove iOS/LiveContainer routes callbacks. No auth codes or tokens logged.\n",
        @"Runtime SDK adapter (1.11.25943)",
        valid ? idValue : @"Not configured", sdkVersion, loaderStatus, swiftRuntimeStatus, valid ? scheme : @"Not configured",
        valid ? (SchemeDeclared(scheme) ? @"Yes" : @"No") : @"Unknown",
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"LSApplicationQueriesSchemes"] isKindOfClass:NSArray.class] &&
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"LSApplicationQueriesSchemes"] containsObject:@"discord"] ? @"Yes" : @"No",
        status, operation, lastResult, (unsigned long)authAttempts, authTiming, (unsigned long)foregroundPumps, (unsigned long)backgroundPumps, lastBackgroundPump ?: @"none"];
}
BOOL MMPDirectBlocksRelay(void) { return blocksRelay; }

// SDK session and callbacks are driven on the main thread. No credentials persisted.
static MMPDiscordAPI api;
static void *sdkHandle;
static Discord_Client client;
static Discord_AuthorizationCodeVerifier verifier;
static bool verifierValid, initialized, ready, attempted, authPending, publishing, clearAfterPublish;
static uint64_t initializedID;
static uintptr_t generation;
static NSTimer *pump;
static bool IsSDKName(NSString *path) {
    NSString *name=path.lastPathComponent;
    return [name isEqualToString:@"discord_partner_sdk.dylib"] || [name isEqualToString:@"discord_partner_sdk"];
}
// The vendor SDK depends on @rpath/libswiftCoreMedia.dylib. Guest apps
// may omit the system Swift runpath. Load Apple's existing runtime from
// its absolute system location before trying the SDK. Keep the handle alive.
// No third-party runtime is downloaded, copied, or patched.
static void *swiftCoreMediaHandle;
static void PrepareSwiftRuntime(void) {
    if (swiftCoreMediaHandle) return;
    dlerror();
    swiftCoreMediaHandle=dlopen("/usr/lib/swift/libswiftCoreMedia.dylib",RTLD_NOW|RTLD_LOCAL);
    if (swiftCoreMediaHandle) {
        swiftRuntimeStatus=@"Loaded system libswiftCoreMedia";
    } else {
        const char *error=dlerror();
        swiftRuntimeStatus=error ? [NSString stringWithUTF8String:error] : @"System Swift runtime load failed";
    }
}
static void *OpenSDK(void) {
    PrepareSwiftRuntime();
    // First check actual loaded images, not arbitrary caller-supplied paths.
    for (uint32_t i=0;i<_dyld_image_count();++i) {
        const char *p=_dyld_get_image_name(i);
        NSString *path=p ? [NSString stringWithUTF8String:p] : nil;
        if (IsSDKName(path)) {
            void *h=dlopen(p,RTLD_LAZY|RTLD_LOCAL|RTLD_NOLOAD);
            if (h) { loaderStatus=@"SDK image already loaded"; return h; }
        }
    }
    Dl_info location={};
    NSMutableArray<NSString *> *paths=[NSMutableArray new];
    if (dladdr((const void *)&MMPDirectInitialize,&location) && location.dli_fname) {
        NSString *parent=[[NSString stringWithUTF8String:location.dli_fname] stringByDeletingLastPathComponent];
        if (parent.length) {
            [paths addObject:[parent stringByAppendingPathComponent:@"discord_partner_sdk.dylib"]];
            [paths addObject:[parent stringByAppendingPathComponent:@"discord_partner_sdk.framework/discord_partner_sdk"]];
        }
    }
    NSString *frameworks=NSBundle.mainBundle.privateFrameworksPath;
    if (frameworks.length) [paths addObject:[frameworks stringByAppendingPathComponent:@"discord_partner_sdk.framework/discord_partner_sdk"]];
    BOOL found=NO;
    for (NSString *p in paths) {
        if (![NSFileManager.defaultManager fileExistsAtPath:p]) continue;
        found=YES;
        dlerror();
        void *h=dlopen(p.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
        if (h) { loaderStatus=@"SDK image loaded"; return h; }
        const char *err=dlerror();
        loaderStatus=err ? [NSString stringWithUTF8String:err] : @"dlopen failed";
    }
    if (!found) loaderStatus=@"SDK not found; import separately beside presence tweak";
    return NULL;
}
static BOOL BindSDK(void) {
    if (sdkHandle) return YES;
    void *h=OpenSDK();
    if (!h) return NO;
    MMPDiscordAPI candidate={};
#define RESOLVE(ret,name,args) candidate.name=reinterpret_cast<decltype(candidate.name)>(dlsym(h,#name)); if (!candidate.name) { loaderStatus=[@"Missing SDK symbol: " stringByAppendingString:@#name]; dlclose(h); return NO; }
    MMP_SDK_FUNCTIONS(RESOLVE)
#undef RESOLVE
    int major=candidate.Discord_Client_GetVersionMajor(),minor=candidate.Discord_Client_GetVersionMinor(),patch=candidate.Discord_Client_GetVersionPatch();
    sdkVersion=[NSString stringWithFormat:@"%d.%d.%d",major,minor,patch];
    if (major!=1 || minor!=11 || patch!=25943) { loaderStatus=@"Unsupported SDK version; expected 1.11.25943"; dlclose(h); return NO; }
    api=candidate; sdkHandle=h;
    loaderStatus=@"All required symbols resolved";
    return YES;
}
static void DropVerifier(void) {
    if (verifierValid) { api.Discord_AuthorizationCodeVerifier_Drop(&verifier); verifier={}; verifierValid=false; }
}
// Only classify the message in memory. Never print the SDK text, response
// body, URL, token, verifier, or authorization code in diagnostics.
static NSString *ErrorCategory(Discord_String value) {
    if (!value.ptr || !value.size || value.size>16384) return @"No classified message";
    NSString *s=[[NSString alloc] initWithBytes:value.ptr length:value.size encoding:NSUTF8StringEncoding].lowercaseString;
    if ([s containsString:@"invalid_scope"] || [s containsString:@"scope"]) return @"Scope";
    if ([s containsString:@"redirect"] || [s containsString:@"callback"] || [s containsString:@"scheme"]) return @"Redirect / callback";
    if ([s containsString:@"public client"] || [s containsString:@"invalid_client"]) return @"Client configuration";
    if ([s containsString:@"presentation"] || [s containsString:@"window"]) return @"UI presentation";
    if ([s containsString:@"cancel"] || [s containsString:@"abort"]) return @"Cancelled / aborted";
    if ([s containsString:@"denied"] || [s containsString:@"forbidden"]) return @"Denied";
    if ([s containsString:@"browser"] || [s containsString:@"authentication session"]) return @"Browser authentication";
    if ([s containsString:@"network"] || [s containsString:@"timeout"]) return @"Network / timeout";
    if ([s containsString:@"not supported"] || [s containsString:@"unsupported"]) return @"Unsupported";
    return @"Other (details withheld)";
}
static bool ResultOK(Discord_ClientResult *r,NSString *stage,bool current) {
    if (!r) { if (current) lastResult=[stage stringByAppendingString:@": no SDK result"]; return false; }
    Discord_ClientResult owned=*r;
    bool ok=api.Discord_ClientResult_Successful(&owned);
    if (current) {
        int type=(int)api.Discord_ClientResult_Type(&owned);
        int code=api.Discord_ClientResult_ErrorCode(&owned);
        int http=(int)api.Discord_ClientResult_Status(&owned);
        Discord_String message={};
        if (!ok) api.Discord_ClientResult_Error(&owned,&message);
        NSString *category=ok ? @"Success" : ErrorCategory(message);
        lastResult=[NSString stringWithFormat:@"%@: %@; error type %d, code %d, HTTP %d; %@",stage,ok?@"OK":@"Failed",type,code,http,category];
        if (message.ptr) api.Discord_Free(message.ptr);
    }
    api.Discord_ClientResult_Drop(&owned);
    return ok;
}
static void ReleaseString(Discord_String s) { if (s.ptr) api.Discord_Free(s.ptr); }
static void FreeNoop(void *p) { (void)p; }
static void *Context(void) { return reinterpret_cast<void *>(generation); }
static bool IsCurrent(void *p) { return reinterpret_cast<uintptr_t>(p)==generation && blocksRelay; }
static void StatusChanged(Discord_Client_Status s,Discord_Client_Error e,int32_t detail,void *p) {
    (void)p;
    ready=blocksRelay && s==Discord_Client_Status_Ready;
    status=ready ? @"Ready (authenticated)" : [NSString stringWithFormat:@"Status %d, error %d, detail %d",(int)s,(int)e,(int)detail];
}
static void StartPump(void) {
    if (pump) return;
    pump=[NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) {
        (void)t;
        if (UIApplication.sharedApplication.applicationState==UIApplicationStateBackground) { backgroundPumps++; lastBackgroundPump=NSDate.date; }
        else foregroundPumps++;
        api.Discord_RunCallbacks();
    }];
    [NSRunLoop.mainRunLoop addTimer:pump forMode:NSRunLoopCommonModes];
}
void MMPDirectInitialize(void) {
    uint64_t appID=0;
    if (!MMPDirectValidID(AppID()) || !MMPParseAppID(AppID().UTF8String,&appID)) { operation=@"Configure a valid application ID first"; return; }
    if (initialized) { operation=appID==initializedID ? @"SDK already initialized" : @"Relaunch to change application ID"; return; }
    if (!BindSDK()) { status=@"SDK unavailable"; operation=@"Load failed; see Loader diagnostic"; return; }
    api.Discord_Client_Init(&client);
    if (!client.opaque) { status=@"SDK client initialization failed"; return; }
    initialized=true; initializedID=appID;
    api.Discord_Client_SetApplicationId(&client,appID);
    api.Discord_Client_SetStatusChangedCallback(&client,StatusChanged,FreeNoop,NULL);
    StartPump();
    status=@"Initialized (not authenticated)"; operation=@"SDK initialization completed";
}
static void TokenApplied(Discord_ClientResult *r,void *ctx) {
    bool ok=ResultOK(r,@"Token update",IsCurrent(ctx));
    if (!IsCurrent(ctx)) return;
    if (!ok) { operation=@"SDK rejected token"; blocksRelay=NO; return; }
    operation=@"Connecting to Discord";
    api.Discord_Client_Connect(&client);
}
static void TokenReceived(Discord_ClientResult *r,Discord_String access,Discord_String refresh,Discord_AuthorizationTokenType type,int32_t expires,Discord_String scopes,void *ctx) {
    (void)expires;
    bool ok=ResultOK(r,@"Token exchange",IsCurrent(ctx));
    if (IsCurrent(ctx)) {
        if (!ok || type!=Discord_AuthorizationTokenType_Bearer || !access.ptr || !access.size) {
            operation=@"OAuth exchange failed"; blocksRelay=NO;
        } else {
            operation=@"OAuth exchange succeeded; applying token";
            api.Discord_Client_UpdateToken(&client,type,access,TokenApplied,FreeNoop,ctx);
        }
    }
    ReleaseString(access); ReleaseString(refresh); ReleaseString(scopes);
}
static void AuthorizationReceived(Discord_ClientResult *r,Discord_String code,Discord_String redirect,void *ctx) {
    bool ok=ResultOK(r,@"Authorize",IsCurrent(ctx));
    if (IsCurrent(ctx)) {
        authPending=false;
        authTiming=[NSString stringWithFormat:@"Callback after %.1f s; background pumps during attempt: %lu; code present: %@; redirect present: %@",
            NSProcessInfo.processInfo.systemUptime-authStartedAt,(unsigned long)(backgroundPumps-authStartBackgroundPumps),
            code.ptr && code.size ? @"Yes" : @"No",redirect.ptr && redirect.size ? @"Yes" : @"No"];
        if (!ok || !code.ptr || !code.size || !redirect.ptr || !redirect.size || !verifierValid) {
            // No token exchange was started. Let the user retry with a new PKCE verifier
            // after dismissing any host app sign-in workaround; no automatic retry.
            operation=@"Authorization failed or cancelled; you may retry"; blocksRelay=NO;
            attempted=false;
        } else {
            Discord_String secret={};
            api.Discord_AuthorizationCodeVerifier_Verifier(&verifier,&secret);
            operation=@"Authorization callback received; exchanging code";
            api.Discord_Client_GetToken(&client,initializedID,code,secret,redirect,TokenReceived,FreeNoop,ctx);
            ReleaseString(secret);
        }
        DropVerifier();
    }
    ReleaseString(code); ReleaseString(redirect);
}
void MMPDirectAuthorize(void) {
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"MMP2RelayEnabled"]) { operation=@"Disable VPS relay first"; return; }
    if (!initialized) { operation=@"Initialize SDK first"; return; }
    if (authPending || blocksRelay || publishing) { operation=@"Authorization or connection already active"; return; }
    if (attempted) { operation=@"A token exchange or connection was attempted; relaunch to retry"; return; }
    uint64_t appID=0;
    if (!MMPDirectValidID(AppID()) || !MMPParseAppID(AppID().UTF8String,&appID) || appID!=initializedID) { operation=@"Application ID changed; relaunch"; return; }
    attempted=true; authPending=true; blocksRelay=YES; ++generation; ++authAttempts;
    authStartedAt=NSProcessInfo.processInfo.systemUptime;
    authStartBackgroundPumps=backgroundPumps;
    authTiming=@"Awaiting SDK authorization callback";
    lastResult=@"Authorization started";
    Discord_AuthorizationArgs args={}; Discord_AuthorizationCodeChallenge challenge={}; Discord_String scopes={};
    api.Discord_Client_CreateAuthorizationCodeVerifier(&client,&verifier);
    verifierValid=verifier.opaque!=NULL;
    if (!verifierValid) { authPending=false; blocksRelay=NO; attempted=false; operation=@"SDK PKCE verifier creation failed"; return; }
    api.Discord_AuthorizationCodeVerifier_Challenge(&verifier,&challenge);
    api.Discord_Client_GetDefaultPresenceScopes(&scopes);
    api.Discord_AuthorizationArgs_Init(&args);
    api.Discord_AuthorizationArgs_SetClientId(&args,appID);
    api.Discord_AuthorizationArgs_SetScopes(&args,scopes);
    api.Discord_AuthorizationArgs_SetCodeChallenge(&args,&challenge);
    operation=@"Waiting for Discord authorization callback";
    api.Discord_Client_Authorize(&client,&args,AuthorizationReceived,FreeNoop,Context());
    api.Discord_AuthorizationArgs_Drop(&args);
    api.Discord_AuthorizationCodeChallenge_Drop(&challenge);
    ReleaseString(scopes);
}
static Discord_String Borrow(const char *v) { return {(uint8_t *)v,strlen(v)}; }
static void Published(Discord_ClientResult *r,void *ctx) {
    bool ok=ResultOK(r,@"Publish test",IsCurrent(ctx));
    if (!IsCurrent(ctx)) return;
    publishing=false;
    operation=ok ? @"Test update acknowledged; verify profile" : @"Test update rejected";
    if (clearAfterPublish) { clearAfterPublish=false; MMPDirectClear(); }
}
void MMPDirectPublishTest(void) {
    if (!ready || !blocksRelay || publishing) { operation=@"Not ready or update pending"; return; }
    Discord_Activity a={};
    api.Discord_Activity_Init(&a);
    api.Discord_Activity_SetType(&a,Discord_ActivityTypes_Listening);
    Discord_String title=Borrow("Music Presence test"),detail=Borrow("iOS SDK compatibility");
    api.Discord_Activity_SetDetails(&a,&title);
    api.Discord_Activity_SetState(&a,&detail);
    publishing=true; operation=@"Publishing fixed test activity";
    api.Discord_Client_UpdateRichPresence(&client,&a,Published,FreeNoop,Context());
    api.Discord_Activity_Drop(&a);
}
void MMPDirectClear(void) {
    if (!ready) { operation=@"Not connected"; return; }
    if (publishing) { clearAfterPublish=true; operation=@"Clear queued after pending update"; return; }
    api.Discord_Client_ClearRichPresence(&client); operation=@"Clear requested (verify profile)";
}
void MMPDirectDisconnect(void) {
    if (!initialized) return;
    if (publishing) { operation=@"Wait for pending update before disconnect"; return; }
    if (ready) api.Discord_Client_ClearRichPresence(&client);
    bool abort=authPending;
    ++generation; ready=false; authPending=false; blocksRelay=NO;
    if (abort) api.Discord_Client_AbortAuthorize(&client);
    DropVerifier();
    api.Discord_Client_Disconnect(&client);
    operation=@"Disconnect requested; relaunch to authorize again";
}
